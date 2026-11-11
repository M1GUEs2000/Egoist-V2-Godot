@tool
class_name AttackStep extends Resource
## UN golpe dentro de una secuencia: que animacion lo dibuja, cuanto pega, y que le hace a la
## posicion de los cuerpos. Es la unidad que reemplaza a la coreografia hardcodeada de cada arma
## (Sword._play_combo_step, Sword.play_air_step) y a las "vueltas" contadas con un int.
##
## Cada paso abre y cierra SU PROPIA ventana de dano. Ese es el cambio de fondo: hasta ahora una
## cadena de N golpes abria UNA sola ventana estirada sobre todos, asi que el enemigo cobraba una
## vez aunque vieras cuatro impactos (el tap adelante + X ya salia con dos vueltas y un solo golpe).
## Con un paso por golpe, N pasos son N impactos, N register_hit y N aplicaciones de stun.
##
## Ver data/attack_sequence.gd para como se encadenan y como ramifican por espera.

## Relleno default de `stun`: cada paso nuevo pega poise 5, stunea 0.5s (suelo y aire) y hace 5 de
## dano, en vez de heredar en silencio el default del arma. Instancia nueva por paso (no un
## recurso compartido) para que nadie pueda mutarlo y afectar a otro golpe.
static func _default_stun() -> StunSettings:
	var s := StunSettings.new()
	s.poise_damage = 5.0
	s.grounded = 0.5
	s.airborne = 0.5
	s.meter_gain_on_hit = 0.0
	s.damage = 5.0
	return s

## Relleno default de un cuerpo (Player o Enemy) dentro de `movement`: solo Floater, sin
## recorrido real (only_floater ignora direction/distance/speed/stop_on/mode/pusher), pero con
## esos campos igual poblados por si se apaga only_floater mas adelante.
static func _default_floater_mover() -> MoverSettings:
	var m := MoverSettings.new()
	m.only_floater = true
	m.direction = MoverSettings.Direction.UP
	m.pitch_degrees = 0.0
	m.distance = 5.0
	m.speed = 20.0
	m.acceleration = 10.0
	m.stop_on = MoverSettings.STOP_ON_DISTANCE | MoverSettings.STOP_ON_FLOOR \
			| MoverSettings.STOP_ON_WALL | MoverSettings.STOP_ON_HIT
	m.mode = MoverSettings.Mode.TOTAL
	return m

## Relleno default de `movement`: Player y Enemy con el mismo perfil de solo-Floater de arriba,
## cada uno su propia instancia.
static func _default_movement() -> AttackMovementProfile:
	var p := AttackMovementProfile.new()
	p.player_travel = _default_floater_mover()
	p.enemy_travel = _default_floater_mover()
	return p

## El tramo de animacion que dibuja este golpe y define cuando abre el hitbox. Ver
## data/attack_clip.gd (contrato compartido con el modulo de animacion). null = el paso no dibuja
## nada y dura lo que diga la secuencia; sirve para pasos puramente mecanicos.
@export var clip: AttackClip

## Abre el hitbox vertical propio del arma en vez de hoja/disco. El arma resuelve cual es ese
## hitbox; el runner conserva el mismo AttackClip y AttackMovementProfile, de modo que un launcher
## sigue siendo un paso declarativo de AttackSequence.
@export var uses_vertical_hitbox := false

## Si esta prendido, este paso solo sale cuando el paso inmediatamente anterior conecto contra
## al menos una Hurtbox. Apagado por defecto: los pasos siguen saliendo siempre como hasta ahora.
## Sirve para follow-ups declarativos (ej. launcher tras un dash) sin ejecutar el remate en whiff.
@export var requires_previous_hit := false

## Si esta prendido, ESTE paso corta su espera apenas registra un impacto (`mark_step_hit`) en vez
## de esperar su `duration` completa. Es independiente de `requires_previous_hit` del paso
## siguiente: uno declara que el siguiente golpe exige conexion, este declara si el golpe actual
## se deja interrumpir apenas conecta. Apagado por defecto: el paso siempre juega su animacion
## entera. Sirve para un follow-up que debe salir YA con el impacto (dash -> launcher) en vez de
## esperar el resto de un clip que ya no tiene sentido seguir viendo con los cuerpos ya movidos.
@export var advance_on_hit := false

## Segundos extra que espera al terminar este paso (o al cortarlo por `advance_on_hit`) antes del
## siguiente. Le da tiempo al golpe siguiente a alcanzar: tras alzar con el dash, el target todavia
## esta subiendo. 0 = el siguiente sale enseguida, como siempre. No corre tras el ultimo paso.
@export_range(0.0, 2.0, 0.05, "suffix:s") var hold_after := 0.0

## Si esta prendido, al terminar este paso encadena solo al paso siguiente sin pedir otro tap.
## Sirve para que un unico press dentro de un combo ejecute dos golpes seguidos con distinta
## direccion de corte (ej. el doble corte de X en `X X espera Y X Y`).
@export var auto_advance := false

## Boton que pide este golpe dentro de un combo. Si el tap que lo encadena es el otro boton, la
## cadena se corta en el acto y arranca el recovery del combo: un input mal metido no sigue el combo.
## "cualquiera" = no se fija (gestos, cargados, el primer golpe que ya eligio la secuencia).
@export_enum("cualquiera", "X", "Y") var button: String = "cualquiera"

## Multiplicador de dano de ESTE paso sobre el dano base del arma. Existe porque partir una cadena
## en N impactos multiplica el dano por N sin tocar un solo numero: un flurry de tres suele querer
## 1.0 / 0.6 / 0.6 y no 3x plano. 1.0 = el dano de lista del arma.
@export_range(0.0, 4.0, 0.05) var damage_scale := 1.0

## El stun de ESTE golpe: cuanto poise come y cuanto congela si quiebra. Un paso nuevo viene con
## `_default_stun()` ya cargado (poise 5, stun 0.5s suelo/aire, dano 5); null explicito vuelve a
## usar el del arma (WeaponTuning.stun), que es lo que hacian todos los golpes hasta ahora.
##
## Existe porque "un paso = un golpe" tambien multiplico el stun: los cuatro golpes del combo
## terrestre de la Espada comen 6 de poise CADA UNO, asi que la cadena mete 24 y no hay progresion
## posible — el primer swing quiebra igual que el finisher.
##
## NO va en `movement`: ese Resource es lo que el golpe le hace a la POSICION, y un stun no mueve a
## nadie. Mismo criterio por el que el bono de dano de RT vive en el tuning del arma.
##
## Es un StunSettings entero y no un multiplicador porque el control que hace falta no es solo
## "cuanto": un golpe aereo suele querer `airborne` en 0 para que al enemigo lo sostenga el Floater
## en vez de congelarlo, y eso no se expresa escalando un numero.
##
## OJO CON APAGARLO EN GOLPES AEREOS: el Floater del Enemy tiene un gate de poise QUEBRADO (ver
## EnemyBase.request_float). `airborne` en 0 esta bien —el golpe sigue quebrando y el hang entra
## igual, solo que sin congelar—, pero `poise_damage` en 0 deja al enemigo sin quiebre, y entonces
## el Floater no lo sostiene y el juggle aereo se cae. Si un golpe aereo no tiene que stunear, se
## baja `airborne`, nunca `poise_damage`.
@export var stun: StunSettings = _default_stun()

## Que le hace este paso a la posicion de los cuerpos. Ver data/attack_movement_profile.gd. Es lo
## que permite decir "el Mover sale en el tercer golpe" desde el inspector: antes el beat de la
## cadena en el que salia un recorrido era codigo, porque un perfil por gesto no podia expresarlo.
## Un paso nuevo viene con `_default_movement()` ya cargado (solo Floater, Player y Enemy); null
## explicito = este paso no mueve a nadie.
@export var movement: AttackMovementProfile = _default_movement()

## Cuantas veces sale este paso, una detras de otra. Es una COPIA LITERAL: cada repeticion vuelve a
## reproducir el clip, abre su propia ventana de dano, cuenta su register_hit y vuelve a pedir su
## `movement` entero. No hay reglas especiales para la primera ni para la ultima.
##
## Existe para las vueltas de los taps direccionales, que hasta ahora eran un `int` del tuning
## (`tap_forward_x_spins`) traducido a UN clip estirado con UNA sola ventana de dano: tres vueltas se
## veian, pero el enemigo cobraba una vez y el combo sumaba uno.
##
## Que se repita todo, mover incluido, es a proposito: si la vuelta 1 tiene que desplazarte y las
## otras no, eso son DOS pasos —uno con `movement` y otro con la misma animacion sin el— y no un
## campo que diga "el mover solo la primera vez". Lo que se ve en el inspector es lo que pasa.
##
## 0 = este paso no sale. Combinado con `repeat_with_meter` es como se declara un golpe que SOLO
## existe pagando barra, sin necesidad de un flag aparte.
@export_range(0, 8, 1) var repeat := 1

## `repeat` cuando el gesto pago meter (RT). -1 = usa el mismo `repeat`, o sea que el RT no cambia
## cuantas veces sale.
##
## Es un numero absoluto y no un bono en % como los del AttackMovementProfile: las vueltas son una
## cuenta discreta, y "2" se lee sin hacer la cuenta que hay que hacer con "+100%". Son ademas los
## dos knobs que ya existian (`tap_forward_x_spins` / `tap_forward_x_meter_spins`).
@export_range(-1, 8, 1) var repeat_with_meter := -1

## El Player avanza hacia el objetivo lockeado mientras dura el paso (Player.attack_step). Es el
## paso corto que acompana a casi todos los golpes de combo; los especiales que traen su propio
## Mover lo dejan apagado para no pelear con el.
@export var advances := true

## El empujon se declara en `movement.enemy_push` desde el 2026-07-30. Antes era un bool aca que
## apuntaba al PushSettings unico del arma, asi que todos los golpes que empujaban empujaban igual y
## no se veia el arco sin abrir el tuning. Ver AttackMovementProfile.enemy_push.

## Este paso dispara el proyectil del arma. Se mudo aca desde AttackMovementProfile.rt_fires_
## projectile: el disparo dejo de estar atado a que cierre un recorrido y pasa a ser un beat de la
## secuencia, que es lo que permite decir "sale en el segundo golpe de los tres que agrega RT".
@export var fires_projectile := false

## En que fraccion del paso sale el proyectil, 0-1 sobre su duracion. Normalizado igual que
## `AttackClip.hitbox_open` y `AttackMovementProfile.enemy_push_at`, y por el mismo motivo: cambiar
## cuanto dura el golpe no tiene que reubicar el disparo.
##
## 0 = con el primer frame del paso, que es como salia hasta ahora y por eso es el default. Una onda
## que se desprende de la hoja quiere la mitad del swing: con 0 aparece antes de que la hoja se haya
## movido y se lee como un objeto escupido, no como el corte que viaja.
@export_range(0.0, 1.0, 0.05) var projectile_at := 0.0

## Slam: el golpe deja al enemigo ACOSTADO y tiene que levantarse, igual que cuando cae stuneado
## desde el aire. En el piso se acuesta en el lugar; en el aire lo baja de una a `slam_down_speed` y
## queda acostado al tocar el piso. Solo si el golpe lo stunea (poise y armadura mandan). Lo ejecuta
## el verbo `knock_down` del golpeado (ver Hurtbox).
@export var slam := false

## Velocidad (m/s) con la que el slam baja al enemigo que estaba en el aire. Constante, sin gravedad.
@export_range(0.0, 100.0, 1.0) var slam_down_speed := 30.0

## Segundos que el slam lo deja tirado en el piso (stuneado) antes de que empiece a levantarse.
@export_range(0.0, 3.0, 0.05) var slam_floor_time := 0.3

## FAMILIA del golpe: la etiqueta con la que el arma reconoce mecanicas suyas que no tienen sentido
## como campo generico. No dibuja nada — el dibujo es `clip`. Hoy la Espada la usa para dos cosas:
## los pasos terrestres sostienen al Player en el aire mientras dura el combo, y el finisher aereo
## estira sus hitboxes en V (ver Sword.on_sequence_step).
##
## Nacio como nombre de un tween de mano en el swing procedural; al morir ese swing quedo solo la
## parte mecanica. Es un escape hatch: si algo se puede expresar como campo del paso, va como campo.
@export var choreography: StringName = &""

@export_group("VFX")
## Arco de slash autorado (VfxSlashArc) SOLO para este golpe. null = el que el arma le asigna a su
## animacion (WeaponTuning.slash_by_clip), o la estela de siempre si el clip no tiene. Ver
## data/slash_placement.gd.
@export var slash: SlashPlacement

## DIRECCION DEL CORTE de este golpe, dicha en palabras: de donde arranca y a donde termina, visto
## desde atras del atacante. La slash card sale orientada sola (y la hoja del Player la recorre, ver
## CardBlade), sin tocar `rotation_degrees` ni `mirror` a mano. En el .tres es una linea:
##
##     cut = "diagonal_izquierda_abajo_a_derecha_arriba"
##
## "tabla" (el default) = como antes: la orientacion de `slash`, o la de `slash_by_clip`.
## Con una direccion, `slash` (si hay) solo aporta escena, `offset`, `scale` y `sweep_scale`: el giro
## lo pone el corte. La diagonal va a DIAGONAL_DEGREES, la del Regular_A aprobada jugando.
@export_enum("tabla",
		"horizontal_izquierda_a_derecha", "horizontal_derecha_a_izquierda",
		"vertical_arriba_a_abajo", "vertical_abajo_a_arriba",
		"diagonal_izquierda_abajo_a_derecha_arriba", "diagonal_izquierda_arriba_a_derecha_abajo",
		"diagonal_derecha_abajo_a_izquierda_arriba", "diagonal_derecha_arriba_a_izquierda_abajo") \
		var cut: String = "tabla"

@export_group("Rama por espera")
## Segundos que hay que tardar en encadenar DESPUES de este golpe para desviar la cadena. Se mide
## entre el fin de este paso y el tap que pide el siguiente, siempre dentro de `chain_window`:
## pasarse de la ventana no ramifica, corta la cadena. 0 = este golpe no ramifica.
@export var wait_threshold := 0.0

## Los pasos que reemplazan a TODO lo que venia despues de este golpe si se cumplio la espera. No se
## agregan: sustituyen, asi que una rama puede alargar o acortar la cadena.
##
## La rama cuelga del PASO y no de la secuencia, y por eso cada uno de estos pasos puede a su vez
## declarar la suya: `X X espera X espera X X X` es un paso con rama cuyo primer paso tiene otra
## rama. Antes las ramas vivian en la secuencia con un `after_step` absoluto, y eso obligaba a
## ramificar UNA sola vez por corrida — con dos puntos de espera los numeros colisionaban y la rama
## tardia secuestraba a la temprana. Colgando del paso no hay numeracion que colisione.
##
## Es autorreferencia (un AttackStep que contiene AttackSteps), no un ciclo entre dos clases: el
## grafo es un arbol y Godot lo serializa anidando sub-recursos.
@export var wait_steps: Array[AttackStep] = []

@export_group("Rama por boton Y")
## Pasos que reemplazan lo que seguia de la cadena si el siguiente tap tras este golpe es Y (sin
## esperar `wait_threshold`). Permite combos mixtos como `X X X Y`.
@export var y_steps: Array[AttackStep] = []

## Pasos que reemplazan lo que seguia de la cadena si tras este golpe se cumplio `wait_threshold` y
## el tap fue Y (ej. `X X espera Y X Y`).
@export var wait_y_steps: Array[AttackStep] = []

## Alabeo de los cortes diagonales, en grados (el del Sword_Regular_A).
const DIAGONAL_DEGREES := 30.0

## Cada `cut` como alabeo (Z, en grados) + mirror sobre la carta sin girar, que esta acostada y barre
## de DERECHA a IZQUIERDA por el frente (ver VfxSlashArc). Alabeo negativo baja el lado derecho:
## con -90 la punta derecha (donde arranca) queda abajo y el corte sube.
const CUTS := {
	"horizontal_derecha_a_izquierda": [0.0, false],
	"horizontal_izquierda_a_derecha": [0.0, true],
	"vertical_abajo_a_arriba": [-90.0, false],
	"vertical_arriba_a_abajo": [-90.0, true],
	"diagonal_derecha_abajo_a_izquierda_arriba": [-DIAGONAL_DEGREES, false],
	"diagonal_izquierda_arriba_a_derecha_abajo": [-DIAGONAL_DEGREES, true],
	"diagonal_derecha_arriba_a_izquierda_abajo": [DIAGONAL_DEGREES, false],
	"diagonal_izquierda_abajo_a_derecha_arriba": [DIAGONAL_DEGREES, true],
}

## La carta propia de este golpe ya orientada por `cut`; null = que decida la tabla del arma. Es lo
## que leen las armas en vez de `slash` a secas.
##
## El clip al reves (`play_backwards`) espeja la carta mas adelante; con una direccion dicha en
## palabras eso la daria vuelta, asi que aca se descuenta para que salga exactamente la pedida.
func resolved_slash() -> SlashPlacement:
	if not CUTS.has(cut):
		# Un .tres escrito a mano con una direccion mal tipeada no rompe nada: cae a la tabla. Avisa
		# para que no pase como "el corte salio para cualquier lado".
		if cut != "tabla":
			push_warning("AttackStep.cut desconocido '%s' en %s: usa la tabla" % [cut, resource_path])
		return slash
	var placement := slash.duplicate() as SlashPlacement if slash != null else SlashPlacement.new()
	var spec: Array = CUTS[cut]
	placement.rotation_degrees = Vector3(0.0, 0.0, spec[0])
	placement.mirror = (spec[1] as bool) != (clip != null and clip.play_backwards)
	return placement

## Vaciar `stun` o `movement` en el inspector tiene que PERSISTIR. Godot omite del .tres toda
## propiedad Object que quede en null, asi que el default del @export volvia a llenarla al cargar y
## el campo vaciado revivia solo — con `movement` eso resucita un Mover que le cancela el dash al X
## cargado. STORE_IF_NULL fuerza a escribir el `= null` y el vaciado queda.
func _validate_property(property: Dictionary) -> void:
	if property.name == &"stun" or property.name == &"movement":
		property.usage |= PROPERTY_USAGE_STORE_IF_NULL
