class_name EcosystemWorld
extends Node3D
## El mundo que sigue vivo sin vos: cientos de enemigos como registros baratos, y unos pocos
## cuerpos reales prestados a los que tenés cerca.
##
## La verdad es el registro; el `CharacterBody3D` es una proyección temporal, igual que la malla
## de una isla es una proyección de su semilla. Lejos tuyo los enemigos se mueven, se encuentran y
## se matan — pero como datos, que es gratis, y no como cuerpos, que cuesta medio milisegundo de
## física cada uno.
##
## No es `@tool`: dentro del editor no simula ni instancia nada. Un ecosistema corriendo en el
## viewport no aporta nada que mirar (los registros son invisibles) y volvería lento el editor por
## una función que sólo existe jugando.

## Nació un cuerpo real. La UI, el audio o los VFX se enteran por acá en vez de preguntar por frame.
signal enemy_awoke(registro: SimulatedEnemy)
## Un cuerpo volvió a ser registro.
signal enemy_slept(registro: SimulatedEnemy)
## Alguien murió lejos del jugador, sin que nadie lo viera.
signal enemy_died_offscreen(registro: SimulatedEnemy)

@export var tuning: EcosystemTuning

## El cuerpo que se presta. Todos los del pool son de esta escena: la variedad de especies vive en
## el registro (hostilidad, salud), no en escenas distintas, para que un solo pool sirva a todos.
@export var enemy_scene: PackedScene

## La composición de la población, por hostilidad. El total es la suma de las tres.
##
## Van acá y no en el `.tres` a propósito: cuántos bichos de cada tipo hay es una decisión de ESTA
## escena (un campo abierto de prueba no se puebla como un castillo), mientras que cuánto aguanta
## cada perfil es feel y vive en el tuning compartido.
##
## Cada perfil se reparte por mitades exactas entre los dos mundos, no al azar: sorteándolo, una
## semilla cualquiera deja 60 de un lado y 40 del otro y "mitad y mitad" deja de ser cierto sin que
## nada avise. Es la misma razón por la que AreaScatter3D corta las islas por la mitad del array.
@export_range(0, 5000) var count_aggressive: int = 100

@export_range(0, 5000) var count_reactive: int = 50

@export_range(0, 5000) var count_passive: int = 100

## La caja del plano XZ donde nace la población, centrada en este nodo.
@export var extent := Vector2(360.0, 360.0)

## Radio despejado en el centro: el jugador arranca ahí.
@export var exclude_radius := 28.0

@export var population_seed: int = 20260916

## Apaga el sistema entero sin sacar el nodo, para medir la escena con y sin ecosistema.
@export var enabled := true

## Lado de una celda del índice espacial, en metros.
##
## Tiene que ser >= wake_radius / 2 para que mirar 3x3 celdas alrededor del jugador cubra el radio
## de despertar entero. Con 20 m, el 3x3 cubre 60 m y el radio es 35: alcanza y sobra.
const CELDA := 20.0

var _registros: Array[SimulatedEnemy] = []
var _libres: Array[Node3D] = []
var _despiertos: Array[SimulatedEnemy] = []
var _rng := RandomNumberGenerator.new()
var _acumulado := 0.0
var _tanda := 0
var _arrancado := false
## Índice espacial: celda -> registros dormidos que caen ahí.
##
## Es la razón de ser de los "chunks" en este sistema, y NO son la unidad de simulación: sirven
## para contestar barato dos preguntas que si no son O(n) o peor — "a quién despierto" y "quién
## tiene un vecino al lado". Sin esto, cada registro escanea la población entera buscando con
## quién pelear: con 250 son 62.500 comparaciones por vuelta, y eso se come el frame aunque no
## haya un solo cuerpo vivo.
var _grilla: Dictionary = {}

@onready var _pool_host := Node3D.new()


func _ready() -> void:
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	_pool_host.name = "Pool"
	add_child(_pool_host)


## Se puebla en el primer frame de física, no en `_ready`: el pool instancia cuerpos y el jugador
## tiene que existir para medir distancias. Un frame de espera saca de encima el orden de `_ready`
## entre hermanos.
func _physics_process(delta: float) -> void:
	if not enabled:
		return
	if not _arrancado:
		_arrancado = true
		_poblar()
		return
	_actualizar_borde()
	_tick_simulacion(delta)


func poblacion() -> int:
	return _registros.size()


func vivos() -> int:
	var n := 0
	for r in _registros:
		if not r.dead:
			n += 1
	return n


func despiertos() -> int:
	return _despiertos.size()


## Censo por perfil y por mundo: {hostilidad: {"vivos": n, "vivo": n, "muerto": n}}. Es la forma de
## ver qué le está pasando al ecosistema sin tener que ir a mirarlo.
func censo() -> Dictionary:
	var out := {}
	for r in _registros:
		if not out.has(r.hostility):
			out[r.hostility] = {"vivos": 0, "muertos": 0, "en_vivo": 0, "en_muerto": 0}
		var fila: Dictionary = out[r.hostility]
		if r.dead:
			fila["muertos"] += 1
			continue
		fila["vivos"] += 1
		if r.world == World.Kind.LIVING:
			fila["en_vivo"] += 1
		else:
			fila["en_muerto"] += 1
	return out


func _poblar() -> void:
	if tuning == null:
		push_warning("EcosystemWorld: falta tuning. Asignale res://data/ecosystem_tuning.tres.")
		return
	if enemy_scene == null:
		push_warning("EcosystemWorld: falta enemy_scene. Asignale res://enemies/grounded_enemy.tscn.")
		return

	_rng.seed = population_seed
	_sembrar_perfil(EnemyBase.Hostility.AGGRESSIVE, count_aggressive, tuning.health_aggressive)
	_sembrar_perfil(EnemyBase.Hostility.REACTIVE, count_reactive, tuning.health_reactive)
	_sembrar_perfil(EnemyBase.Hostility.PASSIVE, count_passive, tuning.health_passive)

	_llenar_pool()
	# Primer índice: sin esto la grilla está vacía hasta que termine la primera vuelta de
	# simulación, y durante ese segundo el jugador puede caminar entre enemigos que no despiertan.
	_reindexar()
	if tuning.log_events:
		print("EcosystemWorld: %d registros, pool de %d cuerpos." % [_registros.size(), _libres.size()])


## Siembra una camada de un perfil, mitad en cada mundo.
##
## El reparto va por el índice DE ESTA camada (`n % 2`) y no por el id global, para que cada perfil
## quede partido exacto por su cuenta: con un contador global, una camada impar corre el paso y el
## siguiente perfil arranca del lado equivocado, así que los pasivos podrían terminar 60/40 aunque
## el total diera 125 y 125.
func _sembrar_perfil(hostilidad: int, cuantos: int, vida: float) -> void:
	var mitad := extent * 0.5
	var puestos := 0
	for n in cuantos:
		var p := Vector2.ZERO
		# Unos pocos intentos para respetar el radio despejado; si no entra, se descarta. No hace
		# falta el rechazo fino del sembrador de cuerpos: dos registros pueden compartir metro
		# cuadrado sin expulsarse, porque no tienen cápsula.
		for _intento in 8:
			p = Vector2(_rng.randf_range(-mitad.x, mitad.x), _rng.randf_range(-mitad.y, mitad.y))
			if p.length() >= exclude_radius:
				break
		if p.length() < exclude_radius:
			continue

		var r := SimulatedEnemy.new()
		r.id = _registros.size()
		r.position = global_position + Vector3(p.x, 0.0, p.y)
		r.max_health = vida
		r.health = vida
		r.hostility = hostilidad
		r.world = World.Kind.LIVING if puestos % 2 == 0 else World.Kind.DEAD
		r.intent = EnemyAIBlackboard.IntentKind.MOVE_TO
		r.intent_point = _destino_cerca(r.position)
		_registros.append(r)
		puestos += 1


## El pool se llena UNA vez y los cuerpos se reciclan para siempre.
##
## Instanciar es lo caro de verdad: cada cuerpo declara 29 nodos y trae dos veces el mismo glb de
## animaciones de 7.7 MB. Si el despertar instanciara la escena, cruzar el borde costaría más que
## tener el enemigo vivo. Acá el registro cambia de dueño; el nodo no se recrea nunca.
func _llenar_pool() -> void:
	for i in tuning.max_awake:
		var cuerpo := enemy_scene.instantiate() as Node3D
		cuerpo.name = "Cuerpo%d" % i
		_pool_host.add_child(cuerpo)
		_guardar(cuerpo)
		_libres.append(cuerpo)


## Un cuerpo en el pool no debe pensar, moverse ni chocar con nadie.
func _guardar(cuerpo: Node3D) -> void:
	cuerpo.process_mode = Node.PROCESS_MODE_DISABLED
	cuerpo.visible = false
	cuerpo.global_position = Vector3(0.0, -10000.0, 0.0)
	# Fuera del grupo mientras espera: el lock-on del jugador y el targeting de los otros enemigos
	# buscan por grupo, y un cuerpo guardado sigue siendo un `enemy` perfectamente válido para
	# ellos. Sin esto se puede lockear a algo invisible a diez mil metros bajo el suelo.
	cuerpo.remove_from_group("enemy")
	# Acá sí se apagan las capas a mano, que es lo contrario de lo que hace `_revivir`: un cuerpo en
	# el pool no está en ningún mundo, así que no hay membresía que consultar. Si el mundo cambia
	# mientras duerme, EnemyBase le va a reponer sus capas desde la señal — inofensivo, porque
	# quedó a diez mil metros bajo el suelo, y al despertar se recalcula igual.
	if cuerpo is CollisionObject3D:
		(cuerpo as CollisionObject3D).collision_layer = 0
		(cuerpo as CollisionObject3D).collision_mask = 0


## Saca un cuerpo del pool y lo pone en juego.
##
## NO toca las capas de colisión a propósito, y es lo que arregla que un enemigo del otro mundo
## siguiera siendo sólido contra el jugador. De eso ya se ocupa `EnemyBase._on_membership_changed`,
## que apaga `collision_layer` y deja el mask sólo en LAYER_WORLD para que el de afuera siga
## chocando contra el piso mientras el jugador lo atraviesa. Acá se escribían las capas de "activo"
## fijas, así que el cálculo correcto de la membresía vivía un instante y después lo pisábamos.
##
## La regla que queda: este nodo administra la PRESENCIA (si el cuerpo existe y procesa); quién es
## sólido contra quién lo sigue decidiendo el mundo, como en cualquier otra escena.
func _revivir(cuerpo: Node3D) -> void:
	cuerpo.visible = true
	cuerpo.process_mode = Node.PROCESS_MODE_INHERIT
	if not cuerpo.is_in_group("enemy"):
		cuerpo.add_to_group("enemy")


## Dos radios, no uno. Con un solo umbral, un enemigo parado en esa línea nace y muere cada pocos
## frames; como cada nacimiento mueve dos esqueletos, el parpadeo se siente. Despierta a
## `wake_radius` y no se duerme hasta `sleep_radius`.
func _actualizar_borde() -> void:
	var jugador := _jugador()
	if jugador == null:
		return
	var centro := jugador.global_position

	# Primero dormir, después despertar: liberar cuerpos antes de pedirlos hace que un enemigo que
	# se va le ceda el cuerpo en el mismo frame al que llega.
	for i in range(_despiertos.size() - 1, -1, -1):
		var r: SimulatedEnemy = _despiertos[i]
		# El cuerpo puede haberse ido sin avisar: EnemyBase._die() hace queue_free() de sí mismo
		# tras death_destroy_delay, así que un enemigo que matás se lleva el nodo del pool. La
		# señal de abajo lo cubre, pero este guard queda igual — cualquier otro sistema que libere
		# un cuerpo nuestro no puede tumbar el borde entero.
		if not is_instance_valid(r.body):
			_perder_cuerpo(r)
			continue
		if r.dead or centro.distance_to(r.body.global_position) > tuning.sleep_radius:
			_dormir(r)

	if _libres.is_empty():
		return
	# Sólo las 9 celdas alrededor del jugador, no los 250 registros. Esta es la consulta que se
	# hace TODOS los frames, así que es la que más importa que no escale con la población.
	var base := _celda_de(centro)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var celda: Array = _grilla.get(base + Vector2i(dx, dz), [])
			for r in celda:
				if _libres.is_empty():
					return
				if r.dead or r.is_awake():
					continue
				if centro.distance_to(r.position) <= tuning.wake_radius:
					_despertar(r)


func _despertar(r: SimulatedEnemy) -> void:
	r.body = _libres.pop_back()
	# El orden manda: primero se repone la presencia, y recién después `apply_to_body()`, que
	# termina llamando al `refresh()` de la membresía. Así la última palabra sobre las capas de
	# colisión la tiene el mundo y no este nodo.
	_revivir(r.body)
	r.apply_to_body()
	_despiertos.append(r)
	# Enterarse de la muerte por señal y no por polling. Hay que saberlo igual aunque el jugador
	# nunca se aleje: un cuerpo muerto se destruye solo y el registro tiene que quedar marcado, o
	# el enemigo "revive" la próxima vez que pasás por ahí.
	var h: Node = r.body.get_node_or_null("Health")
	if h != null:
		h.connect(&"died", _on_cuerpo_murio.bind(r), CONNECT_ONE_SHOT)
	if tuning.log_events:
		print("  despierta #%d (vida %.0f)" % [r.id, r.health])
	enemy_awoke.emit(r)


func _dormir(r: SimulatedEnemy) -> void:
	# El orden importa: primero se absorbe lo que pasó, después se guarda el cuerpo. Al revés, se
	# guardaría un cuerpo ya reseteado y el registro se llevaría datos de la nada.
	r.absorb_from_body()
	_desconectar_muerte(r)
	_guardar(r.body)
	_libres.append(r.body)
	r.body = null
	_despiertos.erase(r)
	if tuning.log_events:
		print("  duerme #%d (vida %.0f)" % [r.id, r.health])
	enemy_slept.emit(r)


## Lo mataste a la vista. El cuerpo NO vuelve al pool: `EnemyBase._die()` hace `queue_free()` de sí
## mismo y no hay forma de quedárselo sin tocar core y sin perder la coreografía de muerte, que es
## justo lo que el jugador tiene que ver.
##
## Así que el pool se repone con un cuerpo nuevo. Cuesta una instanciación por muerte, y se paga
## con gusto: las muertes a la vista son raras al lado de los cruces del borde, que es lo que el
## pool existe para abaratar. Sin esto el pool se vacía de a poco y un buen día nadie despierta —
## un fallo mudo y mucho peor que el crash.
func _on_cuerpo_murio(r: SimulatedEnemy) -> void:
	if is_instance_valid(r.body):
		r.position = r.body.global_position
	r.health = 0.0
	r.dead = true
	r.body = null
	_despiertos.erase(r)
	_reponer_pool()
	if tuning.log_events:
		print("  #%d murió a la vista" % r.id)
	enemy_slept.emit(r)


## El cuerpo desapareció sin que nos enteráramos por la señal. Mismo tratamiento, sin suponer nada
## sobre por qué se fue.
func _perder_cuerpo(r: SimulatedEnemy) -> void:
	r.dead = true
	r.body = null
	_despiertos.erase(r)
	_reponer_pool()


func _desconectar_muerte(r: SimulatedEnemy) -> void:
	if not is_instance_valid(r.body):
		return
	var h: Node = r.body.get_node_or_null("Health")
	if h == null:
		return
	# Un cuerpo reciclado no puede arrastrar la conexión del inquilino anterior, o la muerte del
	# próximo marcaría muerto a un registro que ya no lo ocupa.
	for c in h.get_signal_connection_list(&"died"):
		if c["callable"].get_method() == "_on_cuerpo_murio":
			h.disconnect(&"died", c["callable"])


func _reponer_pool() -> void:
	if _libres.size() + _despiertos.size() >= tuning.max_awake:
		return
	var cuerpo := enemy_scene.instantiate() as Node3D
	cuerpo.name = "Cuerpo_repuesto_%d" % Time.get_ticks_msec()
	_pool_host.add_child(cuerpo)
	_guardar(cuerpo)
	_libres.append(cuerpo)


## El mundo lejano piensa en tandas: cada frame le toca a una franja de la población, así que
## nadie paga el pico de procesarlos a todos junto.
func _tick_simulacion(delta: float) -> void:
	if _registros.is_empty():
		return
	_acumulado += delta
	var paso := 1.0 / maxf(tuning.sim_hz, 0.01) / float(tuning.sim_batches)
	if _acumulado < paso:
		return
	_acumulado = 0.0

	var tandas: int = maxi(tuning.sim_batches, 1)
	_tanda = (_tanda + 1) % tandas
	# La grilla se rehace una vez por vuelta completa, no por tanda: a 1.4 m/s un registro tarda 14
	# segundos en cruzar una celda de 20 m, así que un índice de un segundo de antigüedad es exacto
	# para lo que se le pregunta.
	if _tanda == 0:
		_reindexar()
	# El delta que ve un registro es el de SU tanda, no el del frame: piensa una vez por vuelta
	# completa, así que avanza lo que le corresponde a esa vuelta entera.
	var dt := 1.0 / maxf(tuning.sim_hz, 0.01)

	var i := _tanda
	while i < _registros.size():
		var r: SimulatedEnemy = _registros[i]
		i += tandas
		if r.dead or r.is_awake():
			continue
		_pensar(r, dt)


## La vida de un enemigo que nadie mira: camina hacia donde quiso ir, y si se cruza con alguien
## de otro mundo, pelea.
##
## Corre los mismos verbos que `GroundLocomotion` traduce cuando el enemigo es un cuerpo — por eso
## al despertar la intención pasa tal cual al blackboard y LimboAI sigue desde ahí.
func _pensar(r: SimulatedEnemy, dt: float) -> void:
	match r.intent:
		EnemyAIBlackboard.IntentKind.MOVE_TO, EnemyAIBlackboard.IntentKind.SEARCH_AT:
			_caminar(r, r.intent_point, dt)
		EnemyAIBlackboard.IntentKind.FLEE_FROM:
			_caminar(r, r.position + (r.position - r.intent_point).normalized() * 10.0, dt)
		_:
			r.intent = EnemyAIBlackboard.IntentKind.MOVE_TO
			r.intent_point = _elegir_destino(r)
	_resolver_encuentro(r)


func _caminar(r: SimulatedEnemy, destino: Vector3, dt: float) -> void:
	var plano := Vector3(destino.x - r.position.x, 0.0, destino.z - r.position.z)
	var d := plano.length()
	if d < 1.0:
		# Llegó: elige otra cosa que hacer. Es lo que hace que el mundo no se quede quieto.
		r.intent = EnemyAIBlackboard.IntentKind.MOVE_TO
		r.intent_point = _elegir_destino(r)
		return
	r.position += plano / d * minf(tuning.sim_speed * dt, d)


## Una pelea sin hitboxes: si hay alguien del otro mundo al lado, los dos se comen daño. No busca
## ser justo — busca que el mundo se consuma a sí mismo mientras no mirás, que es la fantasía.
##
## Sólo mira hacia adelante en el array para no resolver el mismo par dos veces por vuelta.
func _resolver_encuentro(r: SimulatedEnemy) -> void:
	# Sólo los que buscan pelea la empiezan. Un reactivo cruzarse con otro no pasa nada: los dos
	# siguen de largo, que es lo que los hace distintos de un agresivo.
	if not _busca_pelea(r.hostility):
		return
	# Sólo su propia celda. El alcance de pelea (2.5 m) es mucho menor que la celda (20 m), así que
	# mirar las vecinas sólo agregaría trabajo para encontrar casi siempre lo mismo; lo que se
	# pierde es una pelea en el borde exacto de dos celdas, que al segundo siguiente igual pasa
	# porque los dos se siguen moviendo.
	var celda: Array = _grilla.get(_celda_de(r.position), [])
	for otro in celda:
		if otro == r or otro.dead or otro.is_awake():
			continue
		# Cada par se resuelve una sola vez por vuelta: lo toma el de id más bajo.
		if otro.id <= r.id:
			continue
		if otro.world == r.world:
			continue
		if r.position.distance_to(otro.position) > tuning.sim_fight_range:
			continue
		_golpear(r, otro)
		# El pasivo NO devuelve: es presa, y esa asimetría es lo que hace que la población baje
		# sola. Si todos pegaran igual, los números se cancelarían y el mundo quedaría en empate.
		if _devuelve_golpe(otro.hostility):
			_golpear(otro, r)
		return


## Quién sale a cazar. Es la misma lectura de `Hostility` que usa el enemigo real: el agresivo
## busca, el reactivo espera, el pasivo huye de nada.
func _busca_pelea(hostilidad: int) -> bool:
	return hostilidad == EnemyBase.Hostility.AGGRESSIVE or hostilidad == EnemyBase.Hostility.ULTRA_AGGRESSIVE


## Quién contesta cuando le pegan. Todos menos el pasivo.
func _devuelve_golpe(hostilidad: int) -> bool:
	return hostilidad != EnemyBase.Hostility.PASSIVE


func _celda_de(p: Vector3) -> Vector2i:
	return Vector2i(int(floorf(p.x / CELDA)), int(floorf(p.z / CELDA)))


## Reconstruye el índice con los registros dormidos. Los despiertos quedan afuera a propósito:
## un cuerpo real ya lo maneja la física y LimboAI, y no debe pelear dos veces.
func _reindexar() -> void:
	_grilla.clear()
	for r in _registros:
		if r.dead or r.is_awake():
			continue
		var c := _celda_de(r.position)
		if not _grilla.has(c):
			_grilla[c] = []
		_grilla[c].append(r)


func _golpear(atacante: SimulatedEnemy, victima: SimulatedEnemy) -> void:
	if victima.dead:
		return
	victima.health -= tuning.sim_fight_damage
	if victima.health > 0.0:
		return
	victima.dead = true
	if tuning.log_events:
		print("  #%d mató a #%d lejos del jugador" % [atacante.id, victima.id])
	enemy_died_offscreen.emit(victima)


## A dónde va ahora. Un agresivo BUSCA; el resto vagabundea.
##
## Vagar al azar no alcanza para que el mundo mute, y está medido: con 250 registros repartidos en
## 360x360 hay unos 22 m entre vecinos, y dos que eligen destinos al azar a 18 m casi nunca caen
## dentro de los 2.5 m del alcance de pelea. Al dejarlos correr no murió NADIE. Un ecosistema que
## sólo se mueve no es un ecosistema — que se busquen es lo que lo vuelve un mundo que se consume
## a sí mismo.
##
## Busca en las 9 celdas de su vecindario, y no en una sola: con la densidad real de este campo
## (250 en 360x360) una celda de 20 m tiene 0.77 enemigos de media, así que mirando sólo la propia
## casi nunca hay rival y todos terminan vagabundeando — medido, no murió nadie. El 3x3 cubre
## 3600 m², donde caen unos 7, la mitad del otro mundo. Sigue sin depender de la población: lo que
## se recorre es la densidad local, no los 250.
func _elegir_destino(r: SimulatedEnemy) -> Vector3:
	if not _busca_pelea(r.hostility):
		return _destino_cerca(r.position)
	var base := _celda_de(r.position)
	var mejor: SimulatedEnemy = null
	var mejor_d := INF
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for otro in _grilla.get(base + Vector2i(dx, dz), []) as Array:
				if otro == r or otro.dead or otro.is_awake() or otro.world == r.world:
					continue
				var d: float = r.position.distance_to(otro.position)
				if d < mejor_d:
					mejor_d = d
					mejor = otro
	if mejor != null:
		return mejor.position
	return _destino_cerca(r.position)


func _destino_cerca(desde: Vector3) -> Vector3:
	var ang := _rng.randf_range(0.0, TAU)
	var d := _rng.randf_range(tuning.sim_roam_radius * 0.3, tuning.sim_roam_radius)
	return desde + Vector3(cos(ang), 0.0, sin(ang)) * d


func _jugador() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D
