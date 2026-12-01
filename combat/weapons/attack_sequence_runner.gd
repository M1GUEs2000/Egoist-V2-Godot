class_name AttackSequenceRunner extends Node
## Motor de cadenas de golpes de un atacante. Vive como nodo hijo de su `AttackGlue` (lo crea ella
## en `_ready`, igual que el Player crea su Mover/Floater/Pusher) y NO sabe nada del atacante
## concreto: todo lo que necesita —hitboxes, clips, ventana de dano, perfil de movimiento— se lo
## pide de vuelta a `_weapon`, que es el orquestador. Por eso Espada y Mazo siguen hablando solo con
## WeaponBase, y un enemigo habla solo con su propio glue (ver `combat/attack_glue.gd`).
##
## Corre las DOS formas de cadena del proyecto:
##
##   - `run_attack_sequence` — el motor vigente, declarado en datos (AttackSequence + AttackStep).
##   - `run_combo_chain` — el motor viejo por Callables, que todavia usa el Mazo y el combo aereo
##     generico de WeaponBase. Se borra cuando el Mazo migre a AttackSequence.
##
## Lo que NO es de este nodo: la ventana de dano (la abre el glue, que es dueno de los hitboxes),
## el movimiento del golpe (AttackMovement) y el dibujo (el AttackClip del paso).
##
## `_attacker` es el CUERPO que ataca (Player o EnemyBase), no el glue: es un Node generico porque
## las dos clases no comparten herencia. Los pocos puntos de contacto reales (avanzar hacia el
## objetivo durante el paso) se resuelven por duck-typing (`has_method` + `.call()`), igual que ya
## hace `AttackMovement._move_enemy` con el objetivo golpeado.

var _weapon: AttackGlue
var _attacker: Node

## Cuanto (s) se espero entre el fin del golpe anterior y el tap que encadeno el paso actual (0 en el
## paso 1). La coreografia de cada arma puede leerlo en `on_sequence_step` para ramificar por espera
## en CUALQUIER paso, no solo en `branch_step` (ej: el plunge de la Espada, X X espera X).
var chain_wait_before_step := 0.0

var _combo_playing := false
var _combo_window_open := false
## Hasta cuando dura el recovery post-combo (World.now): ver tuning.combo_recovery.
var _combo_recovery_until := 0.0
var _combo_queued := false
var _combo_queued_time := 0.0
var _combo_queued_slot := -1
## Cuando termina el golpe en curso (World.now): un tap a menos de `combo_input_buffer()` de este
## instante ya encola el siguiente, sin esperar a que abra la ventana.
var _step_ends_at := 0.0
var _combo_kind := &""
## Golpe de la cadena en curso (1 = el primero) y si salio por la rama "espera". Los usa el Meter
## Boost para distinguir gestos que comparten `kind`. Ver `current_variant`.
var _combo_step := 0
var _combo_wait_branch := false
## La cadena en curso es un GESTO (AttackSequence.auto_chain), no un combo: no acepta encolar.
var _combo_auto := false
## Si el ultimo paso de la AttackSequence conecto. El siguiente puede declararse condicional con
## AttackStep.requires_previous_hit; se limpia al iniciar (o saltar) cada paso para que solo lea
## su predecesor inmediato.
var _previous_sequence_step_hit := false

## Clip y duracion diferidos para AnimationTiming.AFTER_MOVER: el paso arranca el Mover sin tocar la
## animacion ni la ventana de dano, y las dispara cuando el Mover termina. Se limpian al cancelar o
## al cobrarlos, para que un paso siguiente no herede el diferido de un paso previo.
var _deferred_clip: AttackClip
var _deferred_clip_duration := 0.0
## Si true, el paso actual difirio su ventana de dano al cierre del Mover (AFTER_MOVER). El runner
## normal la saltea; el cierre del Mover la abre cuando el recorrido termina.
var _deferred_damage_window := false

func setup(weapon: AttackGlue, attacker: Node) -> void:
	_weapon = weapon
	_attacker = attacker

## Estado que `WeaponBase.begin_routine()` tiene que dejar limpio: una cadena nueva invalida a la
## anterior, asi que ninguna de sus banderas puede sobrevivirle.
func reset_for_new_routine() -> void:
	_combo_playing = false
	_combo_window_open = false
	_combo_auto = false
	_combo_kind = &""
	_combo_step = 0
	_combo_wait_branch = false
	_previous_sequence_step_hit = false
	clear_deferred_step()

## Limpia la ventana muerta de recovery post-cadena (por ejemplo al saltar, esquivar o rebotar):
## asi el jugador puede atacar en el primer frame despues de cancelar.
func clear_combo_recovery() -> void:
	_combo_recovery_until = 0.0

## Un tap mientras corre una cadena del mismo tipo: encola el siguiente golpe si la ventana esta
## abierta o si el golpe en curso termina dentro del buffer (`combo_input_buffer`). Antes de eso,
## al principio del swing, se ignora: un tap temprano no compromete el golpe siguiente. Devuelve
## true si el tap fue consumido; false si no hay cadena de este tipo corriendo y hay que arrancar una.
func try_queue_combo(kind: StringName, slot: int = -1) -> bool:
	# Un gesto no encadena por input, asi que encolarle un tap se lo TRAGA: devolveria true (input
	# consumido) y despues el runner nunca lo mira. Devolver false deja que el tap arranque su combo,
	# que es lo que ya pasa hoy cuando un tap interrumpe un cargado.
	if not _combo_playing or _combo_auto or _combo_kind != kind:
		return false
	if _combo_window_open \
			or World.now_for(_attacker) >= _step_ends_at - _weapon.combo_input_buffer():
		_combo_queued = true
		_combo_queued_time = World.now_for(_attacker)
		_combo_queued_slot = slot
	return true

## Solo un GESTO ya decidido bloquea iniciar otro ataque. Un combo normal sigue
## aceptando un cargado o un tap direccional que lo reemplace; esos son precisamente
## sus cancelaciones intencionales. Los taps del combo usan `try_queue_combo` para
## conservar su ventana de encadene.
func is_gesture_locked() -> bool:
	return _combo_playing and _combo_auto

## Hay una cadena viva (combo o gesto). Lo consulta el arma para no resetear su pose en un press que
## en realidad es un tap encolado del golpe siguiente.
func is_chain_playing() -> bool:
	return _combo_playing

## El paso vigente conecto. Lo llama WeaponBase por cualquier golpe del arma, incluidos los hitboxes
## propios que no pasan por su `_on_hit` (el dash cargado de la Espada).
func mark_step_hit() -> void:
	_previous_sequence_step_hit = true

## Identidad del ataque en curso: el `kind` con el que arranco run_attack_sequence/run_combo_chain.
## Lo usa AttackGlue para saber si un push repite el MISMO ataque en su racha consecutiva.
func current_kind() -> StringName:
	return _combo_kind

## Que golpe de la cadena esta saliendo y si salio por la rama "espera". Dos golpes del MISMO `kind`
## pueden ser gestos muy distintos: el 3er paso de un combo no se parece al 1ro, y esperar antes de
## encadenar cambia la coreografia entera. El Meter Boost los cuenta como variedad separada, asi
## completar un combo construye boost y machacar el primer golpe no. Ver
## WeaponBase._register_meter_boost.
func current_variant() -> StringName:
	return StringName("%d%s" % [_combo_step, "w" if _combo_wait_branch else ""])

# ---- Motor generico de cadenas de golpes (ex PlayAerialCombo, hoy tambien terrestre) ----

## Cadena de N golpes, UN tap por golpe, con ventana de encadene entre golpes.
## begin_step(step, finisher, wait_branch) pone la coreografia del golpe; la ventana de
## dano la pone el motor (el ComboTracker lo cuenta WeaponBase._on_hit, al conectar). Tras
## branch_step, tardar al menos
## branch_threshold (dentro de la ventana) en encadenar activa la rama "espera".
## finish(wait_branch) corre al completar el finisher (si es valida). Arrancar una
## cadena invalida cualquier otra en curso (routine_id compartido).
## wait_branch_extra_steps: si la rama "espera" se activa en branch_step, el total
## de golpes de esta corrida pasa de steps a steps + wait_branch_extra_steps (0 =
## la rama solo cambia coreografia, no cantidad — comportamiento de la Espada).
func run_combo_chain(kind: StringName, steps: int, step_time: float, chain_window: float,
		branch_step: int, branch_threshold: float,
		begin_step: Callable, finish := Callable(), wait_branch_extra_steps := 0) -> void:
	# Recovery post-combo: completar un combo deja esta ventana muerta; los taps que
	# intentan arrancar otro se ignoran (los cargados no pasan por aca y siguen saliendo).
	if World.now_for(_attacker) < _combo_recovery_until:
		return
	var id := _weapon.begin_routine()
	_combo_playing = true
	_combo_kind = kind
	_weapon.note_attack_started(kind, false)
	chain_wait_before_step = 0.0
	var wait_branch := false
	var total_steps := steps

	var step := 1
	while step <= total_steps:
		_combo_queued = false
		_combo_window_open = false
		var finisher := step == total_steps
		_combo_step = step
		_combo_wait_branch = wait_branch
		_step_ends_at = World.now_for(_attacker) + step_time
		begin_step.call(step, finisher, wait_branch)
		_weapon.begin_damage_window(step_time)
		await _weapon.wait_seconds(step_time)
		if not _weapon.is_routine_current(id):
			return
		var step_end := World.now_for(_attacker)

		if finisher:
			if finish.is_valid():
				finish.call(wait_branch)
			# Combo COMPLETO: se cobra el recovery. Cortar la cadena a mitad no lo cobra.
			_combo_recovery_until = World.now_for(_attacker) + _weapon.combo_recovery()
			break

		# Ventana de encadene: esperar el siguiente tap o cortar la cadena.
		_combo_window_open = true
		var expiry := World.now_for(_attacker) + chain_window
		while World.now_for(_attacker) < expiry and not _combo_queued:
			await get_tree().process_frame
			if not _weapon.is_routine_current(id):
				return
		_combo_window_open = false
		if not _combo_queued:
			break
		chain_wait_before_step = maxf(0.0, _combo_queued_time - step_end)
		if step == branch_step:
			wait_branch = chain_wait_before_step >= branch_threshold
			if wait_branch:
				total_steps += wait_branch_extra_steps
		step += 1

	_combo_playing = false
	_combo_window_open = false

# ---- Motor de secuencias declaradas en datos (reemplaza a run_combo_chain) ----

## Corre una cadena de golpes descrita por un AttackSequence. Es el sucesor de run_combo_chain: en
## vez de recibir la forma de la cadena como seis parametros y delegar la coreografia en Callables,
## recorre los AttackStep del Resource, que traen su clip, su duracion, su dano y su movimiento.
##
## LA DIFERENCIA DE FONDO ES UNA VENTANA DE DANO POR PASO. run_combo_chain abria UNA ventana estirada
## sobre toda la cadena, asi que N golpes cobraban una sola vez — el tap adelante + X ya salia con
## dos vueltas y un solo impacto. Aca cada paso abre y cierra la suya, y como Hitbox.begin_swing()
## limpia el dedup, el mismo enemigo vuelve a ser golpeable en el paso siguiente: N golpes son N
## impactos, N register_hit y N aplicaciones de stun. El dano total se controla por paso con
## AttackStep.damage_scale, no bajando el dano base del arma (que tambien afecta a los especiales).
##
## CORRE LAS DOS FORMAS DE GOLPE, y la diferencia es un bool del Resource:
##
##   - COMBO (`auto_chain` apagado): cada paso se gana con un tap dentro de `chain_window`, y puede
##     ramificar por espera. Es lo que hacen tap X terrestre y aereo.
##   - GESTO (`auto_chain` prendido): los pasos salen solos, uno tras otro. Es lo que permite que un
##     cargado o una secuencia de RT sean N animaciones con N ventanas de dano y un Mover en el paso
##     que se quiera, en vez de un clip suelto con una ventana estirada encima.
##
## El arma sigue decidiendo lo que NO es dibujo ni dano: si el gesto cuesta barra, si requiere estar
## en el aire, a donde apunta. Eso se resuelve antes de llamar aca.
##
## Arrancar una cadena invalida cualquier otra en curso (routine_id compartido).
##
## `paid_meter` existe porque `with_meter` NO alcanza para saber si el gesto costo: en un cargado
## ese eje significa "solto en sweet spot", y el cargado paga su barra en las dos ramas. Los taps no
## lo pasan porque ahi si coinciden — `with_meter` ES el RT que ya se cobro.
##
## `max_chain_steps` (0 = sin tope) corta la cadena tras ese numero de golpes. Es del CONTEXTO en que
## se ataca, no de la secuencia: la misma AttackSequence sale entera en el aire y recortada pegado a
## la pared (ver PlayerTuning.wall_slide_attack_max_steps). Por eso no vive en el Resource.
func run_attack_sequence(kind: StringName, sequence: AttackSequence,
		with_meter := false, paid_meter := false, max_chain_steps := 0,
		begin_new_routine := true, alternate_sequence: AttackSequence = null) -> void:
	if sequence == null or sequence.steps.is_empty() or _attacker == null:
		return
	# Recovery post-cadena: completarla deja esta ventana muerta. Cortarla a mitad no la cobra.
	# Solo frena COMBOS. Un gesto (auto_chain) es un move deliberado que ademas ya pago su barra:
	# que se lo coma la cola de un combo se siente roto, y hasta hoy no pasaba porque los cargados
	# no corrian por aca. El gesto sigue dejando SU recovery al terminar, eso no cambia.
	if not sequence.auto_chain and World.now_for(_attacker) < _combo_recovery_until:
		return
	# MeleeAttack ya abre una rutina ANTES de su windup para que este sea cancelable. En ese caso la
	# secuencia hereda el mismo id: abrir otra aca invalidaria el windup, el cooldown y cualquier
	# movimiento comprometido entre ambas fases. Los demas ataques conservan el default historico.
	var id := _weapon.begin_routine() if begin_new_routine else _weapon.current_routine_id()
	# Despues de begin_routine, que lo baja a false: si no, el gesto se pintaria gratis.
	if with_meter or paid_meter:
		_weapon.mark_current_attack_paid_meter()
	_combo_playing = true
	_combo_kind = kind
	_weapon.note_attack_started(kind, with_meter)
	_combo_auto = sequence.auto_chain
	chain_wait_before_step = 0.0

	var steps := sequence.steps
	# Combos X/Y emparejados: mismo indice y mismas ramas, perfiles propios por boton.
	# Los gestos y enemigos no pasan alternativa y conservan sus ramas habituales.
	var alternate_steps: Array[AttackStep] = []
	if alternate_sequence != null:
		alternate_steps = alternate_sequence.steps
	var index := 0
	# Numero de golpe dentro de la CADENA, no dentro del array: tras ramificar el indice vuelve a
	# cero pero la numeracion sigue. Es lo que ve la coreografia del arma (on_sequence_step), no
	# lo que decide las ramas — esas cuelgan del paso.
	var chain_step := 1
	var from_auto_advance := false
	var in_wait_branch := false

	while index < steps.size():
		var step := steps[index]
		# `rt_only` pertenece al perfil del paso, pero en una AttackSequence apaga el PASO entero:
		# clip, dano, movimiento y proyectil. Asi un auto-chain puede declarar [ataque normal, premio
		# RT] y sin barra conserva el primero sin filtrar el segundo.
		var times := _sequence_step_repeat_count(step, with_meter)
		if times <= 0:
			_previous_sequence_step_hit = false
			index += 1
			continue
		if step.requires_previous_hit and not _previous_sequence_step_hit:
			_previous_sequence_step_hit = false
			index += 1
			continue
		var finisher := _is_last_sequence_step(steps, index, with_meter)
		if not from_auto_advance:
			_combo_queued = false
			_combo_queued_slot = -1
		from_auto_advance = false
		_combo_window_open = false
		var duration := _step_duration(step, sequence, with_meter)
		# `step.advance_on_hit` es del paso ACTUAL, no inferido del siguiente: un follow-up que exige
		# impacto (requires_previous_hit) es un gate independiente de si el paso que lo precede se deja
		# cortar apenas conecta. Confundir las dos hacia que CUALQUIER paso antes de un requires_previous_hit
		var advance_on_hit := step.advance_on_hit
		# Copia literal: cada vuelta reproduce el clip, abre SU ventana y vuelve a pedir su
		# movimiento. Solo la ultima cuenta como finisher — el recovery y los hooks de cierre de la
		# cadena son del gesto, no de cada vuelta.
		for pass_index in times:
			var last_pass := pass_index == times - 1
			_combo_step = chain_step
			# Fin de ESTA vuelta: con `repeat` el buffer se mide contra la ultima, no contra la primera.
			_step_ends_at = World.now_for(_attacker) + duration * (times - pass_index)
			_begin_sequence_step(step, chain_step, finisher and last_pass, duration, id, with_meter)
			await _wait_sequence_step(duration, id, advance_on_hit and last_pass)
			if not _weapon.is_routine_current(id):
				return
			if not last_pass:
				chain_step += 1
		if not finisher and step.hold_after > 0.0:
			await _wait_sequence_step(_tempo(step.hold_after), id, false)
			if not _weapon.is_routine_current(id):
				return
		var step_end := World.now_for(_attacker)

		if finisher:
			_combo_recovery_until = World.now_for(_attacker) \
					+ _tempo(sequence.recovery_seconds(_weapon.combo_recovery()))
			break

		# Tope por contexto (pegado a la pared): la cadena termina acá aunque queden pasos. El paso
		# NO se marca como finisher — la coreografia de cierre (el spike al suelo del aereo) es del
		# ultimo golpe declarado y no se hereda al golpe 2. Si cobra el recovery: la cadena se
		# completo hasta donde este contexto la deja llegar, y sin el, tapear repite 1-2 sin costo.
		if max_chain_steps > 0 and chain_step >= max_chain_steps:
			_combo_recovery_until = World.now_for(_attacker) \
					+ _tempo(sequence.recovery_seconds(_weapon.combo_recovery()))
			break

		# Un GESTO de varios tramos (un cargado, una secuencia de RT) o un paso con `auto_advance`
		# no pide input antes del siguiente tramo: ya se decidio cuando se disparo.
		if sequence.auto_chain or step.auto_advance:
			from_auto_advance = step.auto_advance and not sequence.auto_chain
			index += 1
			chain_step += 1
			continue

		# Ventana de encadene: esperar el siguiente tap o cortar la cadena.
		_combo_window_open = true
		var expiry := World.now_for(_attacker) + _tempo(sequence.chain_window)
		while World.now_for(_attacker) < expiry and not _combo_queued:
			await get_tree().process_frame
			if not _weapon.is_routine_current(id):
				return
		_combo_window_open = false
		if not _combo_queued:
			break

		chain_wait_before_step = maxf(0.0, _combo_queued_time - step_end)
		var pressed_y := _combo_queued_slot == World.Slot.Y
		var tapped_slot := _combo_queued_slot
		_weapon.on_combo_tap_consumed(_combo_queued_slot)
		var tapped := "Y" if pressed_y else ("X" if tapped_slot == World.Slot.X else "")
		# Las colas se alinean por PRESS, no por indice: un doble corte (`auto_advance`) son dos
		# pasos de un solo press, y uno de los botones puede tenerlo donde el otro no.
		if not alternate_steps.is_empty() and tapped != "" and tapped != step.button:
			var twin := _same_press_index(steps, alternate_steps, index)
			# Rama extendida de X + Y: si la rama de Y no tiene un press siguiente (X X X espera X Y
			# contra Y Y Y espera Y), sale el ultimo golpe de esa rama de Y y el combo termina ahi.
			# Solo X -> Y; X en la rama de Y sigue alineando por press (Tutupa, 2026-11-12).
			if in_wait_branch and tapped == "Y" \
					and (twin < 0 or not _has_next_sequence_step(alternate_steps, twin, with_meter)):
				steps = alternate_steps
				sequence = alternate_sequence
				alternate_steps = []
				alternate_sequence = null
				index = _last_press_start(steps)
				chain_step += 1
				continue
			if twin >= 0:
				var previous_steps := steps
				steps = alternate_steps
				alternate_steps = previous_steps
				var previous_sequence := sequence
				sequence = alternate_sequence
				alternate_sequence = previous_sequence
				index = twin
				step = steps[index]
		# El boton que pide el siguiente golpe elige tambien su umbral de espera.
		var waited := step.wait_threshold > 0.0 and chain_wait_before_step >= step.wait_threshold
		# Al entrar en una rama se conservan ambas colas alineadas. Cambiar de boton
		# despues de una espera sigue en esa rama, sin volver a la cadena principal.
		if not alternate_steps.is_empty() and waited and not step.wait_steps.is_empty():
			var twin_step := _same_press_index(steps, alternate_steps, index)
			if twin_step >= 0:
				alternate_steps = alternate_steps[twin_step].wait_steps
			else:
				alternate_steps = []
		# Ramificar es LOCAL al paso que acaba de salir: por espera + boton Y (`wait_y_steps`),
		# por espera (`wait_steps`) o por boton Y sin espera (`y_steps`).
		var entered_wait_branch := false
		if waited and pressed_y and not step.wait_y_steps.is_empty():
			steps = step.wait_y_steps
			index = -1
			entered_wait_branch = true
		elif waited and not step.wait_steps.is_empty():
			steps = step.wait_steps
			index = -1
			entered_wait_branch = true
		elif pressed_y and not step.y_steps.is_empty():
			steps = step.y_steps
			index = -1
		elif not _has_next_sequence_step(steps, index, with_meter):
			break
		# Boton equivocado (AttackStep.button): el combo no sigue y se cobra el recovery, como al
		# completarlo. Un tap sin boton (slot -1) no se juzga.
		var next_step: AttackStep = steps[index + 1] if index + 1 < steps.size() else null
		if next_step != null and tapped != "" and next_step.button != "cualquiera" \
				and next_step.button != "" and next_step.button != tapped:
			_combo_recovery_until = World.now_for(_attacker) \
					+ _tempo(sequence.recovery_seconds(_weapon.combo_recovery()))
			break
		if entered_wait_branch:
			in_wait_branch = true
			_weapon.on_combo_wait_branch_started(tapped_slot)
		index += 1
		chain_step += 1

	_combo_playing = false
	_combo_window_open = false
	_combo_auto = false

## Repeticiones efectivas del paso. Cero significa que el paso completo no existe en esta variante;
## no solo que su Mover este apagado. Fuera del secuenciador, `run_attack_movement` conserva el gate
## propio porque los ataques legacy pueden consumir el perfil directamente.
func _sequence_step_repeat_count(step: AttackStep, with_meter: bool) -> int:
	if step.movement != null and step.movement.rt_only and not with_meter:
		return 0
	return step.repeat_with_meter if with_meter and step.repeat_with_meter >= 0 else step.repeat

## El finisher es el ultimo paso que realmente saldra en esta variante. Un paso posterior con
## `repeat = 0` o `rt_only` sin RT no puede quitarle recovery ni hooks de cierre al anterior.
## Tampoco es finisher un paso que aun puede ramificar por espera o por boton Y.
func _is_last_sequence_step(steps: Array[AttackStep], index: int, with_meter: bool) -> bool:
	var step := steps[index]
	if not step.y_steps.is_empty() or not step.wait_steps.is_empty() or not step.wait_y_steps.is_empty():
		return false
	return not _has_next_sequence_step(steps, index, with_meter)

func _has_next_sequence_step(steps: Array[AttackStep], index: int, with_meter: bool) -> bool:
	for next_index in range(index + 1, steps.size()):
		if _sequence_step_repeat_count(steps[next_index], with_meter) > 0:
			return true
	return false

## Espera el tiempo normal del paso, salvo que su follow-up condicional haya quedado habilitado.
## Al terminar naturalmente, un paso cuyo siguiente tramo requiere impacto espera UN tick de fisica
## antes de decidir. El runner vive en process pero `Hitbox.area_entered` llega en physics: sin este
## cierre, un contacto que cae exactamente en el ultimo frame del paso podia registrar despues de
## que el runner ya habia saltado al siguiente, haciendo intermitente 0 -> 1 -> 2.
## Indice en `to` del paso que ocupa el mismo PRESS que `from[index]`. Un paso con `auto_advance` no
## es un press propio: sale pegado al siguiente, que es el que cierra el press (y lleva la espera).
## -1 = la otra cola no llega a ese press.
func _same_press_index(from: Array[AttackStep], to: Array[AttackStep], index: int) -> int:
	var press := -1
	for i: int in mini(index + 1, from.size()):
		if not from[i].auto_advance:
			press += 1
	if press < 0:
		return -1
	var seen := -1
	for i: int in to.size():
		if not to[i].auto_advance:
			seen += 1
			if seen == press:
				return i
	return -1

## Primer paso del ULTIMO press de la cola: con un doble corte (`auto_advance`) arranca en su primer
## tramo, para que salga entero.
func _last_press_start(steps: Array[AttackStep]) -> int:
	var start := steps.size() - 1
	while start > 0 and steps[start - 1].auto_advance:
		start -= 1
	return maxi(start, 0)

func _wait_sequence_step(duration: float, routine_id: int, advance_on_hit: bool) -> void:
	var until := World.now_for(_attacker) + maxf(0.0, duration)
	while World.now_for(_attacker) < until:
		if advance_on_hit and _previous_sequence_step_hit:
			return
		await get_tree().process_frame
		if not _weapon.is_routine_current(routine_id):
			return
	if advance_on_hit:
		await get_tree().physics_frame
		if not _weapon.is_routine_current(routine_id):
			return

## Duracion real de un gesto automatico lineal: respeta pasos rt_only, repeticiones y los bonus de
## velocidad del clip/RT exactamente igual que el runner. No suma recovery porque el ataque visual
## ya termino cuando empieza esa espera.
func automatic_sequence_duration(sequence: AttackSequence, with_meter: bool) -> float:
	if sequence == null:
		return 0.0
	var total := 0.0
	for step in sequence.steps:
		var times := _sequence_step_repeat_count(step, with_meter)
		if times > 0:
			total += _step_duration(step, sequence, with_meter) * times
	return total

## Segundos de un paso: la base la pone la cadena (`step_time`) o, si no la declara, el `swing_time`
## del arma; encima el clip aplica su `speed_bonus` y, solo con RT, el adicional del paso. La misma
## duracion resuelta viaja al animador y a la ventana de dano.
##
## Cuando el paso usa AnimationTiming distinto de DURING, la duracion se extiende para cubrir la
## fase diferida: BEFORE_MOVER y AFTER_MOVER ejecutan la animacion Y el mover en serie, asi que el
## runner tiene que esperar ambos y no solo la animacion. Sin esto el runner avanza al paso
## siguiente mientras la fase diferida sigue corriendo, y la animacion se corta.
func _step_duration(step: AttackStep, sequence: AttackSequence, with_meter: bool) -> float:
	var base := _tempo(sequence.step_time if sequence.step_time > 0.0 else _weapon.swing_time())
	var clip_duration := base
	if step.clip != null:
		var bonus := step.clip.speed_bonus
		if with_meter and step.movement != null:
			bonus += step.movement.rt_animation_speed_bonus
		clip_duration = base / maxf(0.1, 1.0 + bonus / 100.0)
	if step.movement != null and step.movement.player_travel != null:
		match step.movement.player_travel.animation_timing:
			MoverSettings.AnimationTiming.BEFORE_MOVER:
				return clip_duration + _estimate_mover_duration(step.movement.player_travel)
			MoverSettings.AnimationTiming.AFTER_MOVER:
				return clip_duration + _estimate_mover_duration(step.movement.player_travel)
	return clip_duration

## `seconds` a la velocidad de ataque del arma (`AttackGlue.attack_speed`; 1 para el Player).
func _tempo(seconds: float) -> float:
	return seconds / maxf(0.05, _weapon.attack_speed())

## Estimacion de cuanto tarda un Mover en recorrer su distancia. Se usa para extender la duracion
## del paso cuando la animacion y el mover corren en serie (BEFORE_MOVER / AFTER_MOVER). No es
## exacta — ignora stop_on por contacto — pero es un piso razonable: si el mover termina antes por
## contacto, el runner espera un poco de mas y el siguiente paso arranca con un frame de delay.
func _estimate_mover_duration(settings: MoverSettings) -> float:
	if settings == null or settings.distance <= 0.0:
		return 0.0
	if settings.acceleration > 0.0 and settings.speed > 0.0:
		return (-settings.speed + sqrt(settings.speed * settings.speed
				+ 2.0 * settings.acceleration * settings.distance)) / settings.acceleration
	if settings.speed > 0.0:
		return settings.distance / settings.speed
	return 0.0

## Arranca un paso: dano, clip, coreografia del arma, avance, empuje, movimiento y ventana. Es
## fire-and-forget igual que el resto de la coreografia; quien mide el tiempo es el runner.
func _begin_sequence_step(step: AttackStep, chain_step: int, finisher: bool, duration: float,
		id: int, with_meter := false) -> void:
	_previous_sequence_step_hit = false
	# El perfil de dano se rearma en CADA paso en vez de multiplicarse encima del anterior: si no,
	# una cadena de cuatro con damage_scale 0.6 terminaria en 0.13 del dano base por acumulacion.
	_weapon.apply_step_hit_profile(step)
	_weapon.on_sequence_step(step, chain_step, finisher, duration)
	if step.advances:
		if _attacker.has_method("attack_step"):
			_attacker.call("attack_step", duration)
		_weapon.note_step_advance(duration)
	# Se llama SIEMPRE, tambien con movement en null: asi el perfil del paso anterior no sobrevive al
	# siguiente. Sin esto un paso sin movimiento heredaria el perfil del previo —misma rutina, mismo
	# id, o sea "vigente"— y el cierre de su ventana cobraria hooks que no le pertenecen.
	#
	# Le pasa la duracion del paso porque el empujon del perfil se arma a una fraccion de ella
	# (`enemy_push_at`), igual que antes lo hacia `tuning.push_at` sobre el bool `step.pushes`.
	var movement := _weapon.sequence_step_movement_profile(step)
	# `with_meter` viaja hasta aca porque los bonos RT del perfil (distancia, velocidad, hang del
	# Player y del Enemy) se aplican en el consumidor: sin esto un gesto pagado hace las vueltas de
	# RT pero cobra el movimiento como si fuera gratis, y un perfil `rt_only` no sale nunca.
	var vertical_hitbox := _weapon.sequence_step_vertical_hitbox(step)
	if vertical_hitbox != null:
		# Un launcher sigue siendo un paso de secuencia: su clip decide cuando abre y cuanto dura,
		# pero el Mover del Player sale al abrir su hitbox vertical, no al empezar el swing.
		_weapon.play_attack_clip(step.clip, duration)
		_weapon.run_vertical_window_from_profile(vertical_hitbox, movement, id,
				step.clip.open_seconds(duration), step.clip.open_delay(duration), with_meter,
				step.resolved_slash())
	else:
		var timing := MoverSettings.AnimationTiming.DURING
		if movement != null and movement.player_travel != null:
			timing = movement.player_travel.animation_timing
		# Se llama SIEMPRE, tambien con movement en null: asi el perfil del paso anterior no
		# sobrevive al siguiente. Sin esto un paso sin movimiento heredaria el perfil del previo
		# —misma rutina, mismo id, o sea "vigente"— y el cierre de su ventana cobraria hooks que
		# no le pertenecen. `start_player_now` en false para BEFORE_MOVER: el perfil se arma para
		# que los hooks del Enemy funcionen, pero el Mover del Player se difiere al cierre de la
		# ventana de dano (ver AttackMovement.run_window_end_travel).
		var started_mover := _weapon.run_attack_movement(movement, id, with_meter,
				timing != MoverSettings.AnimationTiming.BEFORE_MOVER, duration)
		if started_mover:
			_weapon.on_attack_movement_started(id)
		# AnimationTiming: cada valor decide que corre primero y que se difiere.
		# El timing vive en MoverSettings (player_travel), no en el perfil: cada cuerpo tiene el suyo.
		match timing:
			MoverSettings.AnimationTiming.AFTER_MOVER:
				# El mover ya arranco arriba. Se difieren el clip y la ventana de dano al cierre
				# del Mover (ver run_deferred_step).
				if started_mover and _weapon.attack_movement_is_current():
					_deferred_clip = step.clip
					_deferred_clip_duration = duration
					_deferred_damage_window = true
				else:
					# El mover no arranco (rt_only sin barra, facing degenerado): fallback a DURING.
					_weapon.play_attack_clip(step.clip, duration)
					_weapon.begin_sequence_step_damage_window(step, duration,
							finisher or movement != null, step.clip)
			MoverSettings.AnimationTiming.BEFORE_MOVER:
				# Clip + ventana de dano arrancan ahora. El mover del Player se difiere al cierre
				# de la ventana (ver AttackMovement.run_window_end_travel).
				_weapon.play_attack_clip(step.clip, duration)
				_weapon.begin_sequence_step_damage_window(step, duration,
						finisher or movement != null, step.clip)
				_weapon.defer_attack_movement_travel()
			_:  # DURING (default)
				_weapon.play_attack_clip(step.clip, duration)
				# Los hooks de cierre (EnemyTravelAt.WINDOW_END, player_travel_at_window_end) se
				# cobran al cerrar el ultimo paso Y al cerrar cualquier paso que traiga perfil
				# propio. Lo segundo es lo que hace que "el Mover sale en el tercer golpe" funcione
				# de verdad: si solo los cobrara el finisher, un paso intermedio con recorrido
				# diferido lo declararia y no pasaria nada. Un paso sin perfil no cobra nada aunque
				# se lo pidas — run_window_end_travel no hace nada si no hay nada declarado.
				_weapon.begin_sequence_step_damage_window(step, duration,
						finisher or movement != null, step.clip)
	if step.fires_projectile:
		_fire_step_projectile(step, duration)

## Dispara el proyectil del paso en su `projectile_at`, no con el primer frame. Fire-and-forget como
## el resto de la coreografia: se llama sin await y valida la rutina al despertar, porque el gesto se
## puede cancelar (stun, muerte, otro ataque) durante la espera.
##
## El launcher y el push balistico que el proyectil aplica al impactar siguen viniendo del perfil
## del paso: son los unicos Mover/Push del perfil que no le pertenecen a ninguno de los dos cuerpos
## del swing, porque el proyectil golpea a un TERCERO (el cuerpo impactado).
func _fire_step_projectile(step: AttackStep, duration: float) -> void:
	var id := _weapon.current_routine_id()
	var delay := clampf(step.projectile_at, 0.0, 1.0) * duration
	if delay > 0.0:
		await _weapon.wait_seconds(delay)
		if not _weapon.is_routine_current(id):
			return
	var launcher: MoverSettings = null
	var pusher: PushSettings = null
	if step.movement != null:
		launcher = step.movement.rt_projectile_enemy_mover
		pusher = step.movement.rt_projectile_enemy_pusher
	_weapon.fire_attack_projectile(launcher, pusher)

# ---- Paso diferido a AnimationTiming.AFTER_MOVER ----

## El recorrido del Player cerro y el paso habia diferido su dibujo y su ventana de dano: salen
## ahora. Devuelve true si de verdad habia algo diferido, para que el orquestador sepa que este
## cierre ya se consumio.
func run_deferred_step() -> bool:
	if not _deferred_damage_window:
		return false
	var clip := _deferred_clip
	var clip_duration := _deferred_clip_duration
	clear_deferred_step()
	_weapon.play_attack_clip(clip, clip_duration)
	_weapon.begin_damage_window(clip_duration, true, clip)
	# Despues de abrir la ventana: abrirla limpia el push armado.
	_weapon.arm_deferred_attack_push()
	return true

## Quema el diferido sin cobrarlo (recorrido abortado por stun, muerte o Mover nuevo).
func clear_deferred_step() -> void:
	_deferred_clip = null
	_deferred_clip_duration = 0.0
	_deferred_damage_window = false
