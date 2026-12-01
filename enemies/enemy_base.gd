class_name EnemyBase extends CharacterBody3D
## Identidad comun de enemigo (ex EnemyBase.cs, sin contratos C#):
## compone Health + WorldMembership + Hurtbox y expone verbos de combate por duck typing.

enum Hostility { PASSIVE, REACTIVE, AGGRESSIVE, ULTRA_AGGRESSIVE }
enum CombatState { NORMAL, STUNNED, ARMORED }
enum AirState { GROUNDED, AIRBORNE }
enum ApexArmResponse { NONE, PULL_ENEMY, PULL_PLAYER }

signal stun_started(is_airborne: bool)
signal push_started
## El arco del push dejo de mandar en el cuerpo. Sale por las tres vias que lo apagan: el arco se
## agoto solo, un golpe nuevo lo corto, o el cuerpo toco el piso antes de gastarlo. Existe para que
## un efecto que arranca con `push_started` tenga siempre un cierre y no quede colgado.
signal push_ended
signal ragdoll_recovered

## Overlay del fogonazo blanco tramado de cada golpe (ver _play_hit_dither_flash).
const HIT_DITHER_SHADER: Shader = preload("res://visual/hit_flash_dither.gdshader")

## La identidad de hostilidad define las alianzas de dano. No se usa la alerta temporal:
## un pasivo provocado sigue siendo pasivo para que los agresivos no pasen a ser aliados suyos.
static func can_damage_enemy(attacker: EnemyBase, target: EnemyBase) -> bool:
	if attacker == null or target == null or attacker == target:
		return false
	# Entre criaturas del ecosistema mandan el nivel y la cordura, no la tabla de alianzas.
	if attacker.creature != null and target.creature != null:
		return Creature.can_attack(attacker.creature, target.creature)
	match attacker.hostility:
		Hostility.PASSIVE, Hostility.REACTIVE:
			return target.hostility in [Hostility.AGGRESSIVE, Hostility.ULTRA_AGGRESSIVE]
		Hostility.AGGRESSIVE:
			return target.hostility != Hostility.AGGRESSIVE
		Hostility.ULTRA_AGGRESSIVE:
			return true
	return false

@export_category("Identidad y defensa")

## Respuesta al Brazo acertado en la ventana fucsia del push: atraer enemigo o atraer jugador.
@export var apex_arm_response := ApexArmResponse.NONE

@export_group("Alianza")
## Con quien pelea y quien puede danarlo (ver `can_damage_enemy`). Es identidad, no humor: un
## pasivo provocado sigue contando como pasivo para las alianzas de los demas.
@export var hostility := Hostility.AGGRESSIVE
## Radio (m) en el que este enemigo contagia su alerta a los vecinos al ser atacado.
@export var alert_radius := 8.0
## Estado de combate con el que nace. ARMORED arranca con la armadura puesta.
@export var initial_combat_state := CombatState.NORMAL

@export_group("Armadura")
## Armadura de nacimiento: mientras le queden puntos ningun golpe lo stunea (salvo los que stunean
## igual, `StunSettings.breaks_madness_armor`), recibe menos dano (`armor_damage_reduction`) y suma
## `armor_poise_bonus` de reserva. Cada golpe le quita los puntos de quien pega (`armor_break_points`).
## Rota, no vuelve. Tutupa (2026-11-04).
@export var armored := false
## Probabilidad de nacer con la armadura puesta, si `armored` esta prendido. 1.0 = siempre; 0.5 =
## moneda al nacer (la intermedia). Si pierde la moneda nace sin armadura y `armored` queda apagado.
@export_range(0.0, 1.0, 0.01) var armor_spawn_chance := 1.0
## Puntos minimos de armadura al nacer. Con `armor_roll_weights` se le suma 0, 1, 2...
@export var armor_hits_to_break := 3
## Peso de cada resultado del dado, desde el minimo: [0.6, 0.3, 0.1] = 60 % el minimo, 30 % +1, 10 %
## +2. Vacio = siempre el minimo. Si sale 0 puntos nace sin armadura.
@export var armor_roll_weights: PackedFloat32Array = PackedFloat32Array()
## Fraccion del dano que saca mientras la armadura este entera. Se multiplica con las demas.
@export_range(0.0, 1.0, 0.01) var armor_damage_reduction := 0.0
## Puntos de armadura que le quita cada golpe suyo a otro. Tutupa (2026-11-04): veloz 0.75,
## intermedia 1, fuerte 1.25.
@export_range(0.0, 5.0, 0.05) var armor_break_points := 1.0

# El stun no entra golpe a golpe: cada ataque come poise y el stun llega cuando el acumulado
# supera la reserva. Ver combat/poise.gd. La armadura SUMA reserva (no es un umbral aparte):
# al romperse, el bonus se pierde solo.
@export_group("Poise (gate del stun)")
## Reserva de poise a romper para stunear a este enemigo.
@export var poise_max := 6.0
## Poise extra mientras esta armado. Se pierde al romperse la armadura.
@export var armor_poise_bonus := 6.0
## Drenaje del poise acumulado, en puntos por segundo. Alto = hay que encadenar golpes rapido.
@export var poise_decay_per_second := 1.5
## Segundos sin recibir poise antes de que el acumulado empiece a decaer.
@export var poise_decay_delay := 0.5
## Escalera de degradacion: multiplicador de la reserva tras cada quiebre. Cada stun lo deja mas
## fragil; en el ultimo escalon (0.0) cualquier golpe lo stunea. Se reinicia solo (ver abajo).
@export var poise_break_levels: Array[float] = [1.0, 0.8, 0.6, 0.4, 0.2, 0.0]
## Segundos sin recibir golpes tras los que su reserva vuelve al 100%. Silencioso: no se muestra.
@export var poise_recovery_time := 20.0

# Resultado de un parry correcto (rompe reserva -> vulnerable cian + stun). Compartido por todos
# los enemigos: si queda null en _ready se resuelve al .tres comun. Se sobreescribe por enemigo.
@export_group("Parry")
## Perfil del parry de este enemigo. Vacio = usa el .tres comun a todos.
@export var parry_tuning: ParryTuning

@export_category("Cuerpo")

@export_group("Vuelo y caida")
## Gravedad (m/s2) mientras esta en el aire por un launcher, un push o un stun aereo.
@export var airborne_gravity := -20.0
## Tope de distancia del Mover de spike (slam). El spike termina de verdad al tocar el piso
## (STOP_ON_FLOOR); esto es solo la red de seguridad para que nunca baje infinito si no hay suelo.
@export var airborne_max_fall_distance := 100.0

@export_group("Avance de ataque")
## Distancia (m) que el enemigo avanza durante `attack_step`, ver AttackStep.advances.
@export var attack_step_distance := 0.3

@export_group("Rebote del player", "bounce_hitbox_")
## Radio de la esfera de rebote (BounceHitbox). Si es 0, se deriva del shape corporal + margen.
## Editable desde la escena para manipular el alcance del rebote sin tocar la colision fisica.
@export var bounce_hitbox_radius := 0.0
## Dibuja el wireframe de la BounceHitbox mientras se juega: cian = esfera viva, verde = el jugador
## esta adentro y el rebote es pedible. Se ve a traves del enemigo. Es ayuda de tuning; prenderlo
## o apagarlo no cambia ninguna colision ni ningun contacto.
@export var bounce_hitbox_debug := true

# Un enemigo empujado (push) o stuneado EN EL AIRE cae ACOSTADO (pose horizontal), siguiendo su
# trayectoria scripteada normal (arco del push o hang del stun). El rigid body NO existe en el
# aire: solo al tocar el piso. Una esfera de proximidad (GroundSense) detecta el suelo justo
# antes del contacto real y ahi arranca el ragdoll (RigidBody capsula) para que se vea natural.
# Tras rodar `ragdoll_getup_delay` segundos el cuerpo se para. Greybox: ragdoll de cuerpo unico
# (la capsula rueda), no por huesos: el ragdoll por PhysicalBone es upgrade de H3.
#
# APAGADO (2026-07-19): con `use_ragdoll` en false el cuerpo aterriza de pie y se endereza, sin
# fase fisica. La pose acostada del VUELO no se toca: solo desaparece el rodar en el piso.
@export_group("Ragdoll al aterrizar")
## Fase fisica al aterrizar acostado. Apagada: se sentia clanky (el getup dura 1.53 s pero el
## control vuelve a la IA en ragdoll_getup_delay = 0.5, el maniqui del RigidBody rueda congelado en
## una pose, y hay swap de modelo). Prendela para volver al ragdoll sin tocar nada mas.
@export var use_ragdoll := false
## Angulo de la pose acostada durante el vuelo, en grados. 90 = horizontal pleno.
@export var lie_angle := 90.0
## La capsula de colision del cuerpo y el Hurtbox giran junto con el Visual, sobre el mismo pivote
## (pose acostada e inclinacion del stun): maniqui, colision y blanco son un solo bloque. Apagada,
## quedan siempre verticales aunque el maniqui este acostado.
@export var body_collision_follows_pose := true
## Segundos que el cuerpo rueda como RigidBody en el piso antes de pararse. Es el "se para en X".
@export var ragdoll_getup_delay := 0.5
## Segundos del tween de pararse (de acostado a vertical) al terminar el ragdoll.
@export var ragdoll_stand_time := 0.25
## Escala de gravedad del RigidBody del ragdoll. La gravedad global de fisica es mas suave que la
## del juego; subir esto acerca el peso de la caida al feel del resto.
@export var ragdoll_gravity_scale := 3.0
## Giro inicial del ragdoll al aterrizar, en rad/s: da el volteo del cuerpo al rodar.
@export var ragdoll_spin := 6.0

@export_group("Muerte")
## Segundos entre morir y desaparecer de la escena.
@export var death_destroy_delay := 0.4

@export_category("Presentacion")

@export_group("Colores del cuerpo")
## Color del enemigo activo en el mundo actual.
@export var normal_color := Color(0.9, 0.2, 0.2, 1.0)
## Color mientras esta fuera de mundo: no golpea ni lo golpean (ver WorldMembership).
@export var inactive_color := Color(0.55, 0.55, 0.55, 1.0)

@export_group("Fogonazo de impacto", "hit_flash_")
## Color del fogonazo de todo golpe que conecta.
@export var hit_flash_color := Color(1.0, 0.05, 0.02, 1.0)
## Energia HDR del fogonazo de impacto.
@export var hit_flash_energy := 3.0
## Duracion del fogonazo de impacto, en segundos.
@export var hit_flash_time := 0.15

# Fogonazo BLANCO TRAMADO de cada golpe del Player (on_hurtbox_hit): pinta encima de la malla con
# trama Bayer y se disuelve en pixeles. Reemplaza al rojo en ese camino; el rojo sigue para el
# hazard y el golpe entre enemigos.
@export_group("Fogonazo blanco tramado", "hit_dither_")
## Color del fogonazo tramado.
@export var hit_dither_color := Color(1.0, 1.0, 1.0, 1.0)
## Brillo HDR: por encima de 1 dispara el bloom.
@export_range(0.0, 8.0, 0.05) var hit_dither_brightness := 1.0
## Fraccion de pixeles encendidos al arrancar (1 = blanco solido, 0.5 = medio damero).
@export_range(0.0, 1.0, 0.05) var hit_dither_start := 0.8
## Segundos que tarda la trama en disolverse por completo. 0 apaga el fogonazo.
@export_range(0.0, 1.0, 0.01, "suffix:s") var hit_dither_time := 0.12
## Tamaño de la celda de la trama, en pixeles de pantalla.
@export_range(1.0, 8.0, 1.0, "suffix:px") var hit_dither_pixel_size := 2.0

# Fogonazo BLANCO del golpe que come poise sin quebrarlo: "te di, pero aguanto". Es el tercer
# color del lenguaje de impacto: amarillo = stuneado, rojo = hazard (SpikeWall), blanco = absorbido.
# Solo emision, sin tocar el albedo: el enemigo no cambia de color, se enciende un instante.
@export_group("Fogonazo de poise absorbido", "poise_chip_")
## Color del fogonazo del golpe absorbido.
@export var poise_chip_color := Color(1.0, 1.0, 1.0, 1.0)
## Emision del fogonazo absorbido. Requiere el glow del WorldEnvironment para el bloom.
@export var poise_chip_energy := 2.0
## Segundos que tarda en apagarse el fogonazo. Corto: es un destello, no un estado.
@export var poise_chip_time := 0.12

@export_group("Stun")
## Segundos de paralisis tras salir del stun, antes de poder atacar de nuevo. Evita que se
## levante y ataque de inmediato; solo bloquea el ataque, no el movimiento/persecucion.
@export var post_stun_recovery_time := 0.5
@export_subgroup("Reaccion fisica", "stun_")
## Velocidad horizontal inicial del retroceso al entrar en stun, en m/s.
@export var stun_knockback_speed := 4.0
## Frenado del retroceso durante stun, en m/s2. Mas alto = se detiene antes.
@export var stun_knockback_decay := 20.0
## Angulo maximo de inclinacion visual durante stun, en grados.
@export var stun_tilt_angle := 12.0
## Tiempo del tween de inclinacion al entrar/salir de stun, en segundos. Subirlo hace visible
## el recorrido hacia el angulo; bajarlo lo vuelve un salto instantaneo.
@export var stun_tilt_time := 0.15
## Escala a la que se encoge el enemigo en el golpe (1.0 = sin squash).
@export var stun_squash_scale := 0.8
# El rebote ocupa solo el arranque del stun; el resto el enemigo se queda grande. Los tiempos
# son absolutos, no fracciones: retunear la duracion del stun no deforma el gesto del impacto.
# Si el stun es mas corto que estos tiempos, el rebote se recorta para caber.
@export_subgroup("Squash y luz", "stun_")
## Segundos desde el golpe en los que termina de encogerse.
@export var stun_squash_in_time := 0.05
## Segundos desde el golpe en los que ya recupero su tamano normal. Mayor que in_time.
@export var stun_squash_out_time := 0.09
## Energia de emision del material durante stun. Sin bloom, solo enciende la superficie.
@export var stun_emission_energy := 1.0
## Energia de la luz amarilla durante stun.
@export var stun_light_energy := 1.6
## Alcance de la luz amarilla durante stun, en metros.
@export var stun_light_range := 3.0

@export_group("Particulas")
@export_subgroup("Chispas de impacto", "hit_sparks_")
## Altura sobre los pies a la que nacen las chispas de impacto, en metros.
@export var hit_sparks_height := 1.0
## Cuanto se adelantan las chispas desde el eje del enemigo hacia su atacante, en metros.
## El maniqui UAL sobresale de la capsula de colision: 0.70 las deja fuera del mesh visible,
## en vez de enterrarlas en el torso al cambiar de modelo.
@export var hit_sparks_offset := 0.7
@export_subgroup("Salida del golpe", "hit_exit_")
## Altura sobre los pies a la que nacen las particulas que salen por la ESPALDA, en metros.
@export var hit_exit_height := 1.0
## Cuanto se corren desde el eje del enemigo hacia el lado OPUESTO al atacante, en metros. El look
## (cantidad, velocidad, abanico, color) vive en el emisor HitExitParticles de la escena.
@export var hit_exit_offset := 0.3
@export_subgroup("Polvo al correr", "run_dust_")
## Velocidad horizontal minima (m/s) a partir de la cual el enemigo levanta polvo al moverse.
## Solo en el suelo, activo y sin stun. El look del polvo vive en el emisor RunDust de la escena.
@export var run_dust_min_speed := 1.0
@export_subgroup("Humo del push", "push_smoke_")
## Color del humo del push. Blanco a proposito: NO usa color de mundo. Un humo tenido con el color
## del mundo opuesto hablaria el mismo idioma que un bloque de world switch, que usa ese color
## justamente para decir "te mando al otro lado" (ver [[Colores de mundo]]).
## Blanco no significa plano: el shader lo sombrea en bandas, asi que el gris sale de la sombra y
## no del color base (ver [[Humo del Push]]).
@export var push_smoke_color := Color(1, 1, 1)
## Brillo del humo del push. En 1 la banda mas clara queda blanco puro; subirlo mete la estela en
## el bloom del glow, que esta reservado a la emision de impactos y telegraphs.
@export_range(0.0, 2.0) var push_smoke_brightness := 1.0

# Un enemigo con un WorldSwitchTrigger hijo (when = ON_DEATH) voltea el mundo de todos al morir.
# Se lee distinto del resto: en vez del rojo normal lleva el color del mundo OPUESTO (el mundo al
# que te va a mandar, igual criterio que los bloques de world switch) y su cuerpo LATE: la
# emision pulsa sola. Del bloque comparte solo el color; el gesto es propio.
@export_group("Enemigo de world switch", "world_switch_")
## Emision minima del latido (el valle del pulso).
@export var world_switch_pulse_min_energy := 0.3
## Emision maxima del latido (la cresta del pulso).
@export var world_switch_pulse_max_energy := 2.0
## Velocidad del latido, en pulsos por segundo.
@export var world_switch_pulse_speed := 1.2
## Emision del fogonazo al morir (el golpe de luz que acompana al cambio de mundo).
@export var world_switch_death_flash_energy := 6.0
## Segundos que tarda el fogonazo de muerte en apagarse.
@export var world_switch_death_flash_time := 0.3

var air_state := AirState.GROUNDED
var combat_state := CombatState.NORMAL
## Ficha del ecosistema de niveles (nivel, cordura, personalidad). Null = enemigo de siempre: pelea
## por la tabla de hostilidad. La pone EcosystemPopulation.spawn antes de entrar al arbol.
var creature: Creature
## Velocidad de sus ataques (1 = la de sus datos; 0.5 = la mitad de rapido). Divide los tiempos de
## cada gesto: windup, pasos, espera tras el paso, recovery, cooldown y lunge. Es relativa a la
## escena: una veloz a 0.5 sigue siendo mas rapida que una fuerte a 0.5. La pone
## EcosystemPopulation.spawn segun la capsula y el nivel (`EcologyTuning.capsule_levels`).
var attack_speed := 1.0
## Velocidad de sus cargas (windups). 0 = la de `attack_speed`. La locura mueve las cargas con su
## propia tabla (`CapsuleLevelStats.madness_charge`), no con el bono del resto de los tiempos.
var charge_speed := 0.0
## Multiplicador del dano de todos sus golpes (espada, proyectil, slam, agarre): lo aplica Hurtbox
## con `outgoing_damage_multiplier`. Y fraccion del dano recibido que se saca de encima (0-1). Los pone
## EcosystemPopulation.spawn segun la sinergia de combinacion (`Creature.synergy_*`). No es la
## armadura de golpes (`armored`), que corta el stun.
var damage_scale := 1.0
## Tope del multiplicador: cada golpe sale al azar entre `damage_scale` y este valor.
var damage_scale_max := 0.0
var damage_reduction := 0.0
## SUPER ARMOR: armadura y poise infinitos mientras dure. Ningun golpe lo stunea ni lo mueve, no gasta
## armadura ni poise, y saca la reduccion de `armor_damage_reduction` aunque la armadura este rota.
## Lo prende quien lo necesita mientras dura su gesto (`RangedAttack.grab_super_armor`).
var super_armor := false
var poise := Poise.new()

## No tira el dado de armadura al nacer. Lo pone EcosystemPopulation antes de entrar al arbol.
var skip_armor_roll := false
var _armor_points := 0.0
var _armor_rolled_points := 0.0
## Puntos que le quita el golpe que esta entrando (solo dura la llamada al stun).
var _incoming_armor_points := 1.0
## El stun que esta entrando stunea con armadura (solo dura la llamada a `receive_stun`).
var _armor_piercing_hit := false
## Frame en que se rompio: ese golpe la aguanto, asi que todavia cuenta su reduccion de dano.
var _armor_broke_frame := -1
var _dead := false
var _is_active := true
var _last_hit_direction := Vector3.FORWARD
## Direccion forzada para el proximo golpe (ver override_next_hit_direction). Vector3.ZERO = sin
## override, o sea el calculo normal desde el atacante.
var _hit_direction_override := Vector3.ZERO
var _stunned_until := -999.0
var _recovery_until := -999.0  # ventana post-stun sin poder atacar (post_stun_recovery_time)
var _stun_feedback_color := Color(1.0, 0.9, 0.15, 1.0)
var _parry_vulnerable_until := -999.0  # ventana cian de daño multiplicado tras un parry
var _parry_damage_multiplier := 1.0
var _parry_window_open := false  # telegraph verde: la ventana de parry mid-swing esta abierta
var _last_parry_weapon_point := Vector3.ZERO
var _has_parry_weapon_point := false
var _airborne_until := -999.0
var _preserve_vertical_on_next_hit := false
var _airborne_ground_y := 0.0
var _slam_bounce := false
var _bounce_ballistic := false
var _bounce_target_y := Callable()
var _bounce_hang_time := 0.0
var _bouncing := false
var _bounce_dir := Vector3.ZERO
var _bounce_up_speed := 0.0
var _bounce_forward_speed := 0.0
var _bounce_gravity := -30.0
var _launch_id := 0
var _push_settings: PushSettings
var _push_active := false     # hay un arco de push vivo (aun le queda presupuesto de caida)
var _push_floor_bounces := 0      # botes de piso ya consumidos en este push
var _push_wall_bounces := 0       # rebotes de pared ya consumidos en este push
## Camara lenta de la cuspide (`PushSettings.apex_slowmo_seconds`): ya se uso en este push, hasta
## cuando dura, y la velocidad REAL del cuerpo (la que se mueve escalada por el time scale).
var _push_apex_done := true
var _apex_arm_consumed := false
## La estrella conserva su ventana aunque el arco termine antes por contacto o por otro golpe.
var _brazo_link_until := -999.0
var _brazo_link_settings: PushSettings
var _brazo_link_stars: Array[Node] = []
var _push_apex_until := -999.0
var _push_apex_horizontal := Vector3.ZERO
var _push_apex_fall := 0.0
## Velocidad de caida (m/s) del ragdoll a partir de la cual el slide del push da por perdido el piso.
const PUSH_SLIDE_FALL_SPEED := 2.0
var _push_floor_slide_active := false
var _push_floor_slide_direction := Vector3.ZERO
## Sujecion de la pausa del rebote del jugador (ver `hold_in_place`).
var _held_until := -999.0
## GRABBED por la cuerda del Brazo mientras el jugador llega (ver `grab`).
var _grabbed_until := -999.0
var _grab_fall_scale := 0.0
## El Mover en curso lleva el humo del push detras (ver `request_mover(..., with_smoke)`).
var _travel_smoke := false
var _push_floor_slide_speed := 0.0
var _push_floor_slide_deceleration := 0.0
## Corrección lateral temporal al quedar apilado sobre otro CharacterBody.
var _unstack_velocity := Vector3.ZERO
var _air_gravity := 0.0  # gravedad del vuelo actual; el push la override con su propio arco
var _stun_tween: Tween
var _squash_tween: Tween
var _lying := false          # cae acostado (push o stun aereo); la pose horizontal esta activa
var _floor_lie_time := 0.0   # segundos tirado en el piso antes de levantarse (slam); 0 = se para ya
var _floor_lie_id := 0       # invalida la espera en el piso si aterriza acostado de nuevo
var _ragdolling := false     # el RigidBody tomo la posta en el piso; el CharacterBody espera
var _left_ground_once := false  # dejo el rango de GroundSense una vez: recien ahi vale re-tocar
var _ragdoll_until := -999.0
var _world_switch: WorldSwitchTrigger  # null = enemigo normal; presente = voltea el mundo al morir
var _death_flash_tween: Tween
var _chip_tween: Tween
var _hit_flash_tween: Tween
var _hit_flash_active := false
## Overlay del fogonazo tramado, propio de esta instancia (se crea al primer golpe).
var _hit_dither_material: ShaderMaterial
var _hit_dither_tween: Tween
var _announced_color := Color.WHITE  # ultimo color de mundo que mostro; lo hereda el fogonazo
# Los materiales de la escena son SubResources: Godot los comparte entre instancias, asi que
# pintarlos directo tine a TODOS los enemigos. Cada instancia se queda con su copia propia.
var _own_materials: Dictionary[MeshInstance3D, StandardMaterial3D] = {}

@onready var health: Health = get_node_or_null("Health") as Health
@onready var membership: WorldMembership = get_node_or_null("WorldMembership") as WorldMembership
@onready var hurtbox: Hurtbox = get_node_or_null("Hurtbox") as Hurtbox
@onready var visual: Node3D = get_node_or_null("Visual") as Node3D
@onready var stun_light: OmniLight3D = get_node_or_null("StunLight") as OmniLight3D
@onready var hit_sparks: GPUParticles3D = get_node_or_null("HitSparks") as GPUParticles3D
## Particulas que salen por la espalda al recibir un golpe. Opcional, igual que HitSparks.
@onready var hit_exit: GPUParticles3D = get_node_or_null("HitExitParticles") as GPUParticles3D
@onready var run_dust: GPUParticles3D = get_node_or_null("RunDust") as GPUParticles3D
## Estela de humo del push. Opcional: un enemigo sin el nodo simplemente no humea.
@onready var push_smoke: GPUParticles3D = get_node_or_null("PushSmoke") as GPUParticles3D
@onready var ground_sense: Area3D = get_node_or_null("GroundSense") as Area3D
@onready var ragdoll_body: RigidBody3D = get_node_or_null("Ragdoll") as RigidBody3D
@onready var _body_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
var _bounce_hitbox: EnemyBounceHitbox
## Floater (primitiva vertical): politica de caida temporal. Se instancia por codigo en _ready, no
## es nodo de escena (asi no hay que tocar cada escena de enemigo). Ver combat/floater.gd.
var floater: Floater
## Mover (primitiva vertical): recorrido por trayectoria; hoy lleva la subida del launch (ex
## _launch_routine). Se instancia por codigo en _ready. Ver combat/mover.gd.
var mover: Mover
## Transform de escena de la capsula del cuerpo: la base sobre la que gira con el Visual.
var _body_shape_rest := Transform3D.IDENTITY
## Transform de escena del Hurtbox, idem.
var _hurtbox_rest := Transform3D.IDENTITY

func _ready() -> void:
	add_to_group("enemy")
	EnemyRespawn.register(self)
	if _body_shape != null:
		_body_shape_rest = _body_shape.transform
	if hurtbox != null:
		_hurtbox_rest = hurtbox.transform
	collision_layer = World.LAYER_ENEMY
	collision_mask = World.LAYER_WORLD | World.LAYER_PLAYER | World.LAYER_ENEMY
	_setup_bounce_hitbox()
	_air_gravity = airborne_gravity
	floater = Floater.new()
	floater.name = "Floater"
	add_child(floater)
	floater.setup(self)
	mover = Mover.new()
	mover.name = "Mover"
	add_child(mover)
	mover.setup(self, floater)
	mover.mover_finished.connect(_on_travel_smoke_mover_ended)
	mover.mover_cancelled.connect(_on_travel_smoke_mover_ended)
	poise.poise_max = poise_max
	poise.armor_bonus = armor_poise_bonus
	poise.decay_per_second = poise_decay_per_second
	poise.decay_delay = poise_decay_delay
	poise.break_levels = poise_break_levels
	poise.recovery_time = poise_recovery_time
	poise.reset()
	if parry_tuning == null:
		parry_tuning = load("res://data/parry_tuning.tres") as ParryTuning
	if parry_tuning == null:
		parry_tuning = ParryTuning.new()  # fallback defensivo si falta el .tres

	if health != null and not health.died.is_connected(_die):
		health.died.connect(_die)
	if hurtbox != null:
		hurtbox.triggers_air_hit_stall = true
	if stun_light != null:
		stun_light.visible = false
		stun_light.light_energy = stun_light_energy
		stun_light.omni_range = stun_light_range
	if ground_sense != null:
		# Solo siente el suelo/paredes; capas por codigo (regla del proyecto, ver World.LAYER_*).
		ground_sense.collision_layer = 0
		ground_sense.collision_mask = World.LAYER_WORLD
		ground_sense.monitoring = true
		ground_sense.monitorable = false
	if ragdoll_body != null:
		# El ragdoll vive en el mundo (top_level), rueda contra el suelo y nadie lo detecta a el.
		ragdoll_body.top_level = true
		ragdoll_body.collision_layer = 0
		ragdoll_body.collision_mask = World.LAYER_WORLD
		ragdoll_body.gravity_scale = ragdoll_gravity_scale
		ragdoll_body.freeze = true
		ragdoll_body.visible = false
	if membership != null:
		membership.hide_when_inactive = false
		if not membership.changed.is_connected(_on_membership_changed):
			membership.changed.connect(_on_membership_changed)
		_on_membership_changed(membership.is_active)

	for child in get_children():
		if child is WorldSwitchTrigger:
			_world_switch = child as WorldSwitchTrigger
			break
	if is_world_switch():
		# Su color es el del mundo OPUESTO: al voltear el mundo, el color que anuncia cambia.
		WorldManager.world_changed.connect(_on_world_switched)

	if armored and (skip_armor_roll or randf() >= armor_spawn_chance):
		armored = false
	if armored:
		_armor_rolled_points = _roll_armor_points()
		_armor_points = _armor_rolled_points
		armored = _armor_points > 0.0
	combat_state = CombatState.ARMORED if armored else initial_combat_state
	_refresh_visual_state()

## Este enemigo voltea el mundo de todos al morir (lleva un WorldSwitchTrigger hijo).
func is_world_switch() -> bool:
	return _world_switch != null

func _on_world_switched(_world: World.Kind) -> void:
	_refresh_visual_state()

## Color que este enemigo anuncia: el del mundo al que manda al jugador (el opuesto al actual),
## el mismo criterio que los bloques de world switch. Es lo unico que comparte con ellos.
func _world_switch_color() -> Color:
	return World.world_color(World.opposite_world(WorldManager.current))

## El latido: la emision del cuerpo sube y baja sola mientras el enemigo esta vivo y entero.
## Se corta durante el stun (ahi manda el amarillo) y al morir (ahi manda el fogonazo).
func _process(_delta: float) -> void:
	if not is_world_switch() or _dead or not _is_active or is_stunned() or _is_hit_flashing():
		return
	var wave := 0.5 + 0.5 * sin(World.now() * world_switch_pulse_speed * TAU)
	var energy := lerpf(world_switch_pulse_min_energy, world_switch_pulse_max_energy, wave)
	for material in _own_materials.values():
		material.emission_energy_multiplier = energy

## Fogonazo de muerte: el cuerpo se enciende de golpe con el color que el enemigo venia
## anunciando y se apaga. Es el acuse de recibo del cambio de mundo.
##
## Usa el color GUARDADO, no `_world_switch_color()`: el WorldSwitchTrigger es hijo, asi que su
## _ready conecta a `Health.died` antes que el nuestro y para cuando corre `_die` el mundo YA
## cambio — recalcular daria el color del mundo viejo, justo el que no queremos.
func _play_death_flash() -> void:
	var color := _announced_color
	if _chip_tween != null and _chip_tween.is_valid():
		_chip_tween.kill()
	if _death_flash_tween != null and _death_flash_tween.is_valid():
		_death_flash_tween.kill()
	_death_flash_tween = create_tween().set_parallel(true)
	for material in _own_materials.values():
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = world_switch_death_flash_energy
		_death_flash_tween.tween_property(material, "emission_energy_multiplier", 0.0,
				world_switch_death_flash_time)

## Fogonazo blanco del golpe que comio poise sin quebrarlo. Solo enciende la emision y la apaga:
## el albedo no se toca, asi que no compite con el amarillo del stun ni con el color del enemigo.
## Si el golpe SI quiebra, nunca se llama — manda el stun.
func _play_poise_chip_flash() -> void:
	# Con el tramado en curso, la emision blanca solida rellenaria los huecos de la trama y el
	# flash dejaria de leerse tramado: el del golpe del Player ya dice "te di".
	if _dead or not _is_active or is_stunned() or _own_materials.is_empty() \
			or _is_hit_dither_flashing():
		return
	if _chip_tween != null and _chip_tween.is_valid():
		_chip_tween.kill()
	_chip_tween = create_tween().set_parallel(true)
	for material in _own_materials.values():
		material.emission_enabled = true
		material.emission = poise_chip_color
		material.emission_energy_multiplier = poise_chip_energy
		_chip_tween.tween_property(material, "emission_energy_multiplier", 0.0, poise_chip_time)
	# Devuelve el material al estado que corresponda (apaga la emision, o la deja si el de world
	# switch esta latiendo). Sin esto el enemigo queda con emission_enabled y energia 0.
	_chip_tween.chain().tween_callback(_refresh_visual_state)

func is_dead() -> bool:
	return _dead

func is_active_in_current_world() -> bool:
	return _is_active

func is_airborne() -> bool:
	return air_state == AirState.AIRBORNE

## Hacia donde encara el enemigo. Lo pide `AttackMovement`/`AttackSequenceRunner` (ver
## `combat/attack_glue.gd`) para resolver direcciones de `MoverSettings` y el lunge de
## `attack_step`, igual que `Player.forward()` del lado del jugador.
func forward() -> Vector3:
	return -global_transform.basis.z

func is_stunned() -> bool:
	return combat_state == CombatState.STUNNED

## Por puntos y no por `combat_state`: un stun que entra con armadura pisa el estado, no la armadura.
func is_armored() -> bool:
	return armored and _armor_points > 0.0

func is_ragdolling() -> bool:
	return _ragdolling

## Ventana post_stun_recovery_time tras salir del stun: el enemigo ya se mueve/persigue pero
## todavia no puede atacar (ver can_attack).
func is_recovering_from_stun() -> bool:
	return World.now() < _recovery_until

## GATE UNIVERSAL DE DESPLAZAMIENTO: mientras al enemigo le quede poise NO se lo mueve de ninguna
## forma (launch, push, slam, bounce). Solo entra si la reserva ya esta quebrada (STUNNED) o si el
## golpe que trae el desplazamiento la va a quebrar ahora mismo.
##
## La armadura NO es un caso aparte: es reserva extra (ver Poise.effective_max), asi que un armado
## aguanta mas golpes, pero uno que le quiebre la reserva (el sweet spot del Mazo) lo mueve igual.
## Resistencia, nunca inmunidad.
##
## `stun` solo se pasa desde los desplazamientos que corren ANTES de que el golpe cobre el poise
## (el launcher, en about_to_hit): ahi la reserva se CONSULTA (would_break, no consume) porque el
## golpe la va a cobrar despues en on_hurtbox_hit. Los que corren DESPUES del golpe (push, slam,
## slam_arc, en landed) no lo pasan: para entonces el stun ya entro y alcanza con is_stunned().
func _breaks_poise(stun: StunSettings = null) -> bool:
	if super_armor:
		return false
	if is_stunned() or _ragdolling or is_airborne():
		# Reserva ya quebrada (stun), cuerpo caido (ragdoll) o EN EL AIRE: el juggle entra directo.
		# Sin pies en el piso no hay postura que defender, asi que un enemigo aereo no tiene poise
		# que oponer: todo desplazamiento entra por completo mientras siga sin tocar el suelo.
		return true
	if stun == null or poise == null:
		return false
	if is_armored() and not stun.breaks_madness_armor:
		return false
	return poise.would_break(stun.poise_damage, is_armored())

## Gate de autoridad vertical. Un ataque puede iniciar un Mover antes de cobrar el golpe si su stun
## quebraria el poise; despues del golpe alcanza con que el enemigo ya este stuneado o en ragdoll.
func can_accept_vertical_control(stun: StunSettings = null) -> bool:
	return can_receive_hit() and _breaks_poise(stun)

## Un enemigo en 0 con la muerte retenida por un Finisher (ver PlayerFinisher) sigue siendo
## golpeable, pero ya esta muerto a efectos de pelear: no ataca.
func can_attack() -> bool:
	return (_is_active and not _dead and not is_stunned() and not is_airborne() and not _ragdolling
			and not is_recovering_from_stun() and not (health != null and health.is_death_pending()))

## `seconds` de un gesto a su `attack_speed`: lo que tarda de verdad.
func attack_time(seconds: float) -> float:
	return seconds / maxf(0.05, attack_speed)

## `seconds` de una carga a su `charge_speed`: lo que tarda de verdad.
func charge_time(seconds: float) -> float:
	return seconds / maxf(0.05, charge_speed if charge_speed > 0.0 else attack_speed)

func can_receive_hit() -> bool:
	return _is_active and not _dead

## El gate de `push`, consultable antes de empujar: lo usa el Player para arrancar el hitstop del
## push unos frames antes de que salga (ver WeaponBase._on_push_lead_started).
func can_be_pushed() -> bool:
	return can_receive_hit() and _breaks_poise() and not _ragdolling

var _attack_step_id := 0

## Lunge corto en la direccion que el enemigo ya esta encarando durante `duration` segundos. Mismo
## espiritu que `Player.attack_step` (`player_locomotion.gd`), pero sin lock-on: el combate melee ya
## gira al enemigo hacia su target entre swing y swing (ver GroundedEnemy.combo_turn_speed), asi que
## `forward()` ya apunta ahi. Lo llama `AttackSequenceRunner._begin_sequence_step` por duck-typing
## cuando `AttackStep.advances` esta prendido — solo corre en tierra, que es donde sucede todo
## melee (`can_attack()` ya excluye `is_airborne()`).
func attack_step(duration: float) -> void:
	_attack_step_id += 1
	var id := _attack_step_id
	var dir := forward()
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return
	dir = dir.normalized()
	var speed := attack_step_distance / maxf(0.01, duration)
	var elapsed := 0.0
	while elapsed < duration:
		if id != _attack_step_id or not can_receive_hit() or is_stunned() or is_airborne():
			return
		var delta := get_physics_process_delta_time()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		velocity.y = -1.0
		move_and_slide()
		elapsed += delta
		await get_tree().physics_frame

var _hit_recoil_id := 0
## Player con el que se puso la excepcion de colision por estar alguno en el aire (ver
## `_sync_player_air_pass`).
var _air_pass_player: Player
var _air_pass_on := false

## Liberado en el aire: sin esto la excepcion queda en el Player con un RID muerto.
func _exit_tree() -> void:
	if _air_pass_on and is_instance_valid(_air_pass_player):
		_air_pass_player.remove_collision_exception_with(self)
		_air_pass_on = false

## El Player y el enemigo no chocan fisicamente mientras alguno de los dos este en el aire: se
## atraviesan hasta que ambos esten en el piso. La excepcion va en los DOS cuerpos (el move_and_slide
## de cada uno solo mira las suyas). Se repone cada frame si otro la saco (el pass-through del
## SlamAttack) y se quita solo al aterrizar ambos. El rebote sobre enemigos no depende de esto: su
## snap la levanta un instante (`PlayerWallSlide.assist_snap`).
func _sync_player_air_pass() -> void:
	if not is_instance_valid(_air_pass_player):
		_air_pass_player = get_tree().get_first_node_in_group("player") as Player
		_air_pass_on = false
		if _air_pass_player == null:
			return
	if is_airborne() or _air_pass_player.is_airborne():
		if not get_collision_exceptions().has(_air_pass_player):
			add_collision_exception_with(_air_pass_player)
			_air_pass_player.add_collision_exception_with(self)
		_air_pass_on = true
	elif _air_pass_on:
		remove_collision_exception_with(_air_pass_player)
		_air_pass_player.remove_collision_exception_with(self)
		_air_pass_on = false

## Retroceso por golpe con lunge (`AttackStep.advances`, ver `AttackGlue._recoil_target`): recorre
## `distance` metros en `direction` durante `duration` segundos. No pasa por el gate de poise: es el
## espacio que el golpe abre para que el atacante no termine encima, no un desplazamiento de
## combate. Corre aparte de `velocity` (la guarda y la devuelve). Tambien en el aire (el golpe aereo
## que avanza lo aleja igual), solo en el plano: la altura sigue siendo de su Floater o su gravedad.
## Caido o empujado manda lo que ya lo este moviendo.
## Anula el knockback horizontal del stun de este mismo golpe (2026-11-10): sumado al recoil, el
## enemigo retrocedia mas de lo que el atacante avanzaba y en el combo aereo la hoja dejaba de
## llegarle. Asi el retroceso es exactamente `distance` (la fraccion del avance del lunge).
func hit_recoil(direction: Vector3, distance: float, duration: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_hit_recoil_id += 1
	var id := _hit_recoil_id
	var speed := distance / maxf(0.01, duration)
	var elapsed := 0.0
	while elapsed < duration:
		if id != _hit_recoil_id or not can_receive_hit() or _ragdolling \
				or is_grabbed() or World.now() < _held_until or _push_active \
				or _push_floor_slide_active:
			return
		var delta := get_physics_process_delta_time()
		var kept := velocity
		velocity = Vector3(direction.x * speed, 0.0 if is_airborne() else -1.0, direction.z * speed)
		move_and_slide()
		velocity = kept
		elapsed += delta
		await get_tree().physics_frame

func tick_base(delta: float) -> bool:
	if _dead:
		return false
	_sync_player_air_pass()
	if _ragdolling:
		_update_combat_state()
		_set_run_dust(false)
		_update_ragdoll(delta)
		return false
	# Sujetado por la pausa del rebote del jugador: ni gravedad, ni knockback, ni IA. El cuerpo no
	# llama move_and_slide, asi que queda exactamente donde lo agarro el rebote.
	if World.now() < _held_until:
		_update_combat_state()
		_set_run_dust(false)
		velocity = Vector3.ZERO
		return false
	# GRABBED por el Brazo: flota hasta que el jugador llega, sin IA ni knockback.
	if is_grabbed():
		_update_combat_state()
		_set_run_dust(false)
		_tick_grabbed(delta)
		return false
	# El slide de piso es la secuela del push: tiene prioridad sobre el vencimiento del stun y sobre
	# la IA, o el enemigo se levantaria en el frame siguiente al aterrizaje sin recorrer nada.
	if _push_floor_slide_active:
		_set_run_dust(false)
		_tick_push_floor_slide_character_body(delta)
		return false
	_update_combat_state()
	if is_airborne():
		_set_run_dust(false)
		_update_airborne(delta)
		return false
	if is_stunned():
		_set_run_dust(false)
		_tick_stun_knockback(delta)
		# El stun no debe dejar al enemigo clavado sobre la cabeza del jugador (ni al revés): se
		# despega igual mientras esté apilado.
		_apply_character_unstack()
		move_and_slide()
		return false
	_unstack_velocity = Vector3.ZERO
	# Polvo al correr: activo en el mundo, en el suelo y por encima del umbral. La velocidad es
	# la del move_and_slide del frame anterior (la locomocion corre despues de tick_base).
	_set_run_dust(_is_active and World.on_solid_floor(self)
			and Vector2(velocity.x, velocity.z).length() >= run_dust_min_speed)
	# Fuera de mundo el cuerpo sigue vivo (roam/patrulla): _is_active solo gatea
	# colision/hurtbox/visual (ver WorldMembership), no la simulacion.
	return true

func take_hit_from_enemy(hits: float = 1.0, hit_direction: Vector3 = Vector3.ZERO,
		stun: StunSettings = null, attacker: EnemyBase = null) -> bool:
	if not can_receive_hit() or health == null:
		return false
	if has_method("is_invulnerable") and call("is_invulnerable"):
		return false
	if attacker != null and not can_damage_enemy(attacker, self):
		return false
	if _preserve_vertical_on_next_hit:
		_preserve_vertical_on_next_hit = false
	else:
		cancel_vertical_control()
	_remember_hit_direction(attacker, hit_direction)
	_play_hit_sparks()
	_play_hit_flash()
	var died := health.take_damage(hits * incoming_damage_multiplier())
	if not died:
		_incoming_armor_points = _armor_points_from(attacker)
		_apply_stun_from_settings(stun)
		_incoming_armor_points = 1.0
	return died

func apply_stun(duration: float, feedback_color := Color.TRANSPARENT) -> void:
	# El ragdoll conserva la representacion fisica, pero el stun sigue siendo la autoridad de
	# combate: un impacto al cuerpo caido lo puede congelar y extender su recuperacion.
	if duration <= 0.0 or _dead:
		return
	# Un golpe anterior pudo dejar el fogonazo blanco a medio apagar: si sigue corriendo, le
	# pelearia la emision al amarillo del stun. Manda el stun.
	if _chip_tween != null and _chip_tween.is_valid():
		_chip_tween.kill()
	_stun_feedback_color = feedback_color if feedback_color.a > 0.0 else Color(1.0, 0.9, 0.15, 1.0)
	combat_state = CombatState.STUNNED
	_stunned_until = maxf(_stunned_until, World.now() + duration)
	if _ragdolling:
		_freeze_ragdoll_for_stun()
		_refresh_visual_state()
		return
	stun_started.emit(is_airborne())
	# Un golpe nuevo solo reemplaza el arco si este perfil eligio Stop On Hit. Sin ese flag el
	# impacto extiende el stun, pero conserva la trayectoria que el ataque anterior ya impuso.
	var stops_push_on_hit := _push_active and _push_settings != null \
		and _push_settings.stops_on(PushSettings.STOP_ON_HIT)
	if not _push_active or stops_push_on_hit:
		_end_push()
		_apply_stun_knockback()
	if is_airborne():
		# El stun cambia el estado de combate, no el plan vertical. El hang solo lo inicia el perfil
		# del ataque mediante Mover/Floater; asi extender un stun no alarga ni crea una suspension.
		# Golpeado en el aire = queda acostado, sin alterar el movimiento ya pedido por el ataque.
		_lying = true
	_refresh_visual_state()

## Lo agarra otro enemigo: stun directo, sin pasar por poise ni armadura. Solo `super_armor` lo resiste.
func seize(duration: float) -> bool:
	if not can_receive_hit() or super_armor:
		return false
	apply_stun(duration)
	return true

## Un tramo del tiron del agarre hacia `point`, frenando a `stop_distance`. false = ya llego.
func pull_step(point: Vector3, distance: float, stop_distance: float) -> bool:
	var to := point - global_position
	to.y = 0.0
	var left := to.length() - stop_distance
	if left <= 0.0:
		return false
	velocity = Vector3.ZERO
	move_and_collide(to.normalized() * minf(distance, left))
	return true

func apply_armor(duration: float) -> void:
	if not armored or duration <= 0.0:
		return
	combat_state = CombatState.ARMORED
	_armor_points = _armor_rolled_points
	_stunned_until = -999.0
	_reset_stun_reaction()
	_refresh_visual_state()
	await get_tree().create_timer(duration).timeout
	if not _dead and combat_state == CombatState.ARMORED:
		combat_state = CombatState.NORMAL
		_armor_points = 0.0
		_refresh_visual_state()

func set_armored(enabled: bool) -> void:
	if enabled and not armored:
		return
	combat_state = CombatState.ARMORED if enabled else CombatState.NORMAL
	_armor_points = _armor_rolled_points if enabled else 0.0
	_stunned_until = -999.0
	_reset_stun_reaction()
	_refresh_visual_state()

## Lanza al aire. Corre en about_to_hit (ANTES del daño) para que el stun del golpe lo vea ya
## airborne y le de la duracion aerea, asi que recibe el `stun` del golpe para consultar el poise:
## solo lanza si esa reserva se quiebra. Ver _breaks_poise.
## API ejecutora: el perfil viene completo desde el ataque. Este cuerpo solo valida poise/stun y
## prepara su fisica; `stun` permite consultar un quiebre que el golpe cobrara enseguida.
##
## `with_smoke` prende el humo del push (`PushSmoke`) mientras dure ESTE recorrido: lo usa el sweet
## spot del X cargado de suelo de la Espada, que dispara a cada enemigo hacia arriba con la estela.
## Se corta sola al terminar o cancelarse el Mover (las nubes ya emitidas se disuelven solas).
func request_mover(settings: MoverSettings, stun: StunSettings = null,
		starts_lying := false, preserve_next_hit := false, with_smoke := false) -> bool:
	if settings == null or not can_accept_vertical_control(stun):
		return false
	# Un cuerpo en ragdoll ya esta quebrado: el golpe lo re-levanta (juggle). Se interrumpe el
	# ragdoll, el CharacterBody vuelve a mandar donde quedo, y sigue acostado para el nuevo vuelo.
	if _ragdolling:
		_interrupt_ragdoll()
		starts_lying = true
	_begin_airborne()
	if starts_lying:
		_set_lying(true)
	_air_gravity = airborne_gravity  # el launcher cae con la gravedad propia del enemigo
	velocity = Vector3.ZERO
	# Mover ascendente (ex _launch_routine): sube `height` a velocidad constante en LAUNCH_RISE_TIME y
	# al terminar detona el Floater del hang (hold total `hang_time`). `_airborne_until = now` apaga el
	# hold viejo (ahora sostiene el Floater). La duración del perfil manda hasta que toque piso.
	_airborne_until = World.now()
	_cancel_air_hold()  # el perfil nuevo manda: no hereda el hang del juggle anterior
	mover.start_mover(settings)
	_preserve_vertical_on_next_hit = preserve_next_hit
	# DESPUES de start_mover: si habia un recorrido con humo, su cancelacion (SUPERSEDED) lo apaga
	# primero, y recien entonces este lo vuelve a prender.
	if with_smoke and mover.is_moving():
		_travel_smoke = true
		_start_push_smoke()
	return true

func _on_travel_smoke_mover_ended(_reason: int) -> void:
	if not _travel_smoke:
		return
	_travel_smoke = false
	_stop_push_smoke()

## Un nuevo golpe corta la trayectoria y el Float del golpe anterior. El único caso preservado es
## el Mover que el mismo golpe armó en about_to_hit antes de cobrar su daño.
func cancel_vertical_control(reason := Mover.CancelReason.ATTACK_RULE) -> void:
	_preserve_vertical_on_next_hit = false
	if mover != null:
		mover.cancel_mover(reason)
	_cancel_air_hold()
	_airborne_until = World.now()

## Deja al enemigo clavado donde esta durante `duration`: lo pide la pausa del rebote del jugador
## (PlayerEnemyBounce), que tambien congela al jugador, asi quedan pegados hasta que salen los dos
## impulsos. Corta el Mover/Float vigente (el descenso del plunge a la par del jugador) y el
## knockback del stun. Un cuerpo en ragdoll no se sujeta: lo manda el RigidBody.
func hold_in_place(duration: float) -> void:
	if _dead or _ragdolling or duration <= 0.0:
		return
	cancel_vertical_control()
	velocity = Vector3.ZERO
	_held_until = World.now() + duration

## Suelta la sujecion antes de tiempo: el rebote la suelta justo antes de empujar, o al cancelarse.
func release_hold() -> void:
	_held_until = -999.0

## GRABBED: la cuerda del Brazo lo agarra mientras el jugador viaja hacia el (PlayerArm). Queda
## quieto en planta y sin IA; en el aire flota con `fall_scale` de su gravedad, arrancando sin
## velocidad vertical (deja de subir). Corta el Mover/Float vigente. Lo suelta `release_grab` al
## terminar el tiron, o `max_duration` como tope. Muerto o en ragdoll no se agarra.
func grab(fall_scale: float, max_duration: float) -> bool:
	if _dead or _ragdolling or max_duration <= 0.0:
		return false
	cancel_vertical_control()
	velocity = Vector3.ZERO
	_grab_fall_scale = clampf(fall_scale, 0.0, 1.0)
	_grabbed_until = World.now() + max_duration
	return true

func release_grab() -> void:
	_grabbed_until = -999.0

func is_grabbed() -> bool:
	return World.now() < _grabbed_until

func _tick_grabbed(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if is_airborne():
		velocity.y += _air_gravity * _grab_fall_scale * delta
	else:
		velocity.y = -1.0
	move_and_slide()
	if is_on_floor():
		velocity.y = 0.0

## Pide un hang sobre un enemigo ya quebrado y en el aire. Un Float no puede romper poise ni crear
## vuelo por si mismo: el ataque debe haber aplicado stun/quiebre o iniciado un Mover aceptado.
func request_float(duration: float, fall_scale: float) -> bool:
	if duration <= 0.0 or not is_airborne() or not can_accept_vertical_control():
		return false
	floater.start_float(duration, fall_scale)
	return true

## Adaptador temporal para consumidores legacy. Arma el perfil antiguo y lo entrega a la API nueva;
## las armas migradas pasan MoverSettings completos por request_mover().
func launch(height: float, hang_time: float, stun: StunSettings = null,
		starts_lying := false) -> bool:
	var settings := MoverSettings.new()
	settings.direction = MoverSettings.Direction.UP
	settings.distance = height
	settings.speed = height / maxf(0.01, World.LAUNCH_RISE_TIME)
	settings.acceleration = 0.0
	settings.stop_on = MoverSettings.STOP_ON_DISTANCE
	settings.float_duration = hang_time
	settings.float_fall_scale = 0.0
	return request_mover(settings, stun, starts_lying)

func _launch_routine(id: int, height: float, hang_time: float) -> void:
	var rise_time := World.LAUNCH_RISE_TIME
	var rise_speed := height / rise_time
	var rise_left := rise_time
	while rise_left > 0.0 and not _dead and id == _launch_id:
		var delta := get_physics_process_delta_time()
		global_position.y += rise_speed * delta
		rise_left -= delta
		await get_tree().physics_frame
	if id != _launch_id:
		return
	_airborne_until = World.now() + hang_time

## Spike al piso: Mover DOWN que termina al tocar suelo. Antes era `velocity.y = -down_speed` mas la
## gravedad acumulando (la bajada aceleraba); el Mover baja a velocidad CONSTANTE, igual que el
## plunge del jugador con el que este spike va a la par. Sin Floater al final: al tocar el piso
## manda el aterrizaje (o el rebote, si `_slam_bounce` quedo armado).
func slam(down_speed: float) -> void:
	if not can_receive_hit() or not is_stunned() or not is_airborne() or _ragdolling:
		return
	_airborne_until = World.now()
	_cancel_air_hold()
	var s := MoverSettings.new()
	s.direction = MoverSettings.Direction.DOWN
	s.distance = airborne_max_fall_distance
	s.speed = absf(down_speed)
	s.acceleration = 0.0
	s.stop_on = MoverSettings.STOP_ON_DISTANCE | MoverSettings.STOP_ON_FLOOR
	s.float_duration = 0.0
	mover.start_mover(s)

## Slam de un paso (AttackStep.slam): lo deja ACOSTADO y tiene que levantarse, el mismo final que
## caer stuneado desde el aire. En el aire (o flotando por el Mover ON_HIT del golpe) baja con `slam`
## y al tocar el piso aterriza acostado; en el piso se acuesta en el lugar. Solo si el golpe lo
## stuneo: la armadura y el poise lo frenan igual que al resto del golpe. `floor_time` son los
## segundos que queda tirado en el piso antes de levantarse.
func knock_down(down_speed: float, floor_time := 0.0) -> void:
	if _dead or not can_receive_hit() or not is_stunned() or _ragdolling:
		return
	_floor_lie_time = maxf(0.0, floor_time)
	_set_lying(true)
	if is_airborne():
		slam(down_speed)
	else:
		_start_ragdoll()

## Rebote VERTICAL: baja y, al tocar el piso, sube a una altura objetivo con hang. Lo usa el Y
## cargado aereo de la Espada (spike + rebote hasta tu altura).
func slam_bounce(down_speed: float, target_world_y: Callable, hang_time: float) -> void:
	if not can_receive_hit() or not is_stunned() or _ragdolling:
		return
	_bounce_target_y = target_world_y
	_bounce_hang_time = hang_time
	_bounce_ballistic = false
	_slam_bounce = true
	if not is_airborne():
		_do_bounce()
	else:
		slam(down_speed)

## Pique BALISTICO: baja y, al tocar el piso, pica en un arco propio (up + forward + su gravedad) en
## bounce_dir, sin atarse a una altura. Lo usa el Y cargado aereo del Mazo (rebote genuino).
func slam_arc(down_speed: float, bounce_dir: Vector3, bounce_up_speed: float,
		bounce_forward_speed: float, bounce_gravity: float) -> void:
	if not can_receive_hit() or not is_stunned() or _ragdolling:
		return
	_bounce_dir = Vector3(bounce_dir.x, 0.0, bounce_dir.z)
	if _bounce_dir.length_squared() > 0.0001:
		_bounce_dir = _bounce_dir.normalized()
	_bounce_up_speed = absf(bounce_up_speed)
	_bounce_forward_speed = maxf(0.0, bounce_forward_speed)
	_bounce_gravity = -absf(bounce_gravity)
	_bounce_ballistic = true
	_slam_bounce = true
	if not is_airborne():
		_do_bounce()
	else:
		slam(down_speed)

## Empujon en arco. El arco (velocidad + altura + cierre) lo define quien ataca via
## PushSettings, no el enemigo: asi cada arma/ataque empuja distinto (inyectable).
##
## Todos los pushes corren DESPUES de que el golpe cobro el poise (en landed, o tras el
## try_apply_stun de apply_spike_hit), asi que alcanza con is_stunned(): si el enemigo aguanto la
## reserva, no se mueve. El rebote del jugador (PlayerEnemyBounce) no trae poise propio, asi que
## solo empuja a un enemigo ya stuneado.
##
## `aim_at` (opcional) apunta el arco a un PUNTO en vez de solo a un rumbo: la rapidez horizontal y
## la aceleracion siguen siendo las de `settings`, pero la vertical inicial se calcula para que el
## arco pase por la altura de ese punto al llegar a el. Es el tiron del Brazo: si el jugador esta
## arriba, el enemigo sube hasta el; si esta abajo, baja. Sin `aim_at`, la vertical sale del
## `angle_degrees` como siempre.
func push(direction: Vector3, settings: PushSettings, aim_at := Vector3.INF) -> void:
	# Pasa por el gate universal, no por is_stunned() a mano: asi el enemigo aereo (que no tiene
	# poise que oponer) recibe el push completo aunque nunca haya entrado en STUNNED.
	if not can_be_pushed():
		return
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	if settings == null:
		settings = PushSettings.new()  # defaults seguros si el arma no configuro su push
	# El push impone un arco balistico PROPIO, no un Mover. Si el enemigo venia en un
	# Mover (ej. el air_plunge_enemy_mover que baja a la par del plunge del jugador), hay que cancelarlo:
	# _update_airborne prioriza el Mover (mover.tick + return) y pisaria el arco antes de que corra.
	if mover != null:
		mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
	_begin_airborne()
	# Sin hang: el push es un arco balistico que sale al angulo pedido y termina por contacto.
	_air_gravity = settings.acceleration
	_airborne_until = World.now()
	_cancel_air_hold()
	_push_settings = settings
	_push_floor_bounces = 0
	_push_wall_bounces = 0
	_push_floor_slide_active = false
	_start_push_arc(direction.normalized())
	var horizontal_entry := settings.apex_allow_horizontal and is_zero_approx(velocity.y)
	_push_apex_done = settings.apex_slowmo_seconds <= 0.0 \
			or (velocity.y <= 0.0 and not horizontal_entry)
	_push_apex_until = -999.0
	_apex_arm_consumed = false
	_clear_brazo_link_stars()
	_brazo_link_until = -999.0
	_brazo_link_settings = null
	if aim_at.is_finite():
		var aimed := settings.aimed_vertical_speed(global_position, aim_at, velocity)
		if not is_nan(aimed):
			velocity.y = aimed
	# Empujado = cae acostado. Un push sobre un enemigo en el piso tambien lo acuesta: entra igual
	# a AIRBORNE (arco bajo), sigue su trayectoria y el ragdoll arranca al tocar el suelo.
	_set_lying(true)
	_start_push_smoke()
	push_started.emit()

## Unico lugar donde el arco del push se apaga. Centraliza el flag y la senal porque el push muere
## por tres caminos distintos (se agota, lo corta un golpe, aterriza antes de gastarlo) y un efecto
## enganchado al push tiene que cerrarse en los tres, no solo en el final feliz.
func _end_push() -> void:
	if not _push_active:
		return
	_push_active = false
	# El arco termino al tocar el piso, pero el humo pertenece tambien al slide que viene despues.
	if not _push_floor_slide_active:
		_stop_push_smoke()
	push_ended.emit()

## Arranca un arco con impulso y aceleracion declarados en PushSettings.
func _start_push_arc(direction: Vector3, speed_scale := 1.0) -> void:
	var speeds := _push_settings.initial_velocity() * maxf(0.0, speed_scale)
	velocity = direction * speeds.x
	velocity.y = speeds.y
	_push_active = true

## Choque contra pared: rebota como contra el piso mientras queden `wall_bounce_times` (el arco
## reinicia espejado contra la pared); agotados, `Stop On Wall` decide si el arco termina.
## `arrival_velocity` es la de antes del move_and_slide, que ya le recorto el tramo contra la pared.
func _tick_push_wall_bounce(arrival_velocity: Vector3) -> void:
	if not _push_active or _push_settings == null:
		return
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if absf(normal.y) > 0.7:
			continue  # piso/techo: no es pared, lo resuelve el aterrizaje
		if _push_wall_bounces < _push_settings.wall_bounce_times:
			var bounce_dir := PushSettings.wall_bounce_direction(arrival_velocity, normal)
			if bounce_dir != Vector3.ZERO:
				var bounce_scale := _push_settings.wall_bounce_scale(_push_wall_bounces)
				_push_wall_bounces += 1
				_start_push_arc(bounce_dir, bounce_scale)
				return
		if not _push_settings.stops_on(PushSettings.STOP_ON_WALL):
			return
		_end_push()
		velocity.x = 0.0
		velocity.z = 0.0
		return

## Rebote contra piso: conserva la direccion horizontal y reinicia el arco hacia arriba. Tiene su
## propio contador, asi que un push puede rebotar una vez contra pared y varias veces contra piso.
## Con `floor_bounce_times` prendido el arco no corta en el aire; cada bote solo reduce su impulso
## inicial segun el decay declarado por PushSettings.
func _try_push_floor_bounce() -> bool:
	if not _push_active or _push_settings == null:
		return false
	if _push_floor_bounces >= _push_settings.floor_bounce_times:
		return false
	var direction := Vector3(velocity.x, 0.0, velocity.z)
	# Un push vertical puro (por ejemplo -90°) no trae componente planar que conservar,
	# pero igual debe poder rebotar. La direccion es irrelevante en ese caso porque su
	# velocidad horizontal inicial tambien es cero.
	if direction.length_squared() < 0.0001:
		direction = Vector3.FORWARD
	var bounce_scale := _push_settings.floor_bounce_scale(_push_floor_bounces)
	_push_floor_bounces += 1
	_start_push_arc(direction.normalized(), bounce_scale)
	# Un arco que llegaba con angulo negativo igual rebota HACIA arriba.
	velocity.y = absf(velocity.y)
	return true

## Guarda el slide que va a tomar el ragdoll al aterrizar. El arco sigue siendo dueño del aire;
## esto se arma solo una vez que el push de verdad toca el suelo y no va a rebotar otra vez.
func _arm_push_floor_slide() -> void:
	if not _push_active or _push_settings == null \
			or _push_settings.floor_slide_deceleration <= 0.0:
		return
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	if planar.length_squared() < 0.0001:
		return
	_push_floor_slide_active = true
	_push_floor_slide_direction = planar.normalized()
	_push_floor_slide_speed = planar.length()
	_push_floor_slide_deceleration = maxf(0.0, _push_settings.floor_slide_deceleration)

## Base: un enemigo sin ataques no se puede parriar. GroundedEnemy lo sobreescribe consultando
## sus MeleeAttack (la ventana mid-swing) y, si alguno estaba en ventana, llama resolve_parry.
func try_parry(_player: Player, _hit_direction: Vector3 = Vector3.ZERO) -> bool:
	return false

## El jugador parrio defensivamente un ataque de este enemigo durante su ventana RT: aplica la
## misma perdida de poise y estado vulnerable que un parry ofensivo.
func on_defensive_parried(player_ref: Node, hit_direction := Vector3.ZERO) -> void:
	resolve_parry(player_ref, hit_direction)

## Resultado de un parry en ventana (lo llama GroundedEnemy tras confirmar la ventana). El golpe del
## player NO hace HP: mete SOLO poise, cuyo monto sale del arma+ataque del player (current_parry_poise).
## - Si ese poise quiebra la reserva (o ya estaba stuneado) → estado VULNERABLE cian + stun 1.5s.
## - Si NO alcanza (armado/reserva alta) → fogonazo blanco, sin cian ni stun. Ver ParryTuning.
func resolve_parry(player: Node, hit_direction := Vector3.ZERO) -> void:
	if _dead or not _is_active:
		return
	_remember_hit_direction(player, hit_direction)  # el retroceso/inclinacion del stun se alejan del player
	_play_hit_sparks()
	var poise_damage := 1.0
	if player != null and player.has_method("current_parry_poise"):
		poise_damage = float(player.call("current_parry_poise"))
	var broke := is_stunned() or poise.take_poise_damage(poise_damage, is_armored())
	if broke:
		_enter_parry_vulnerable()
	else:
		_play_poise_chip_flash()  # aguanto la reserva: solo comio poise, no entra al estado cian

## Entra al estado VULNERABLE: rompe la reserva (queda stuneado, asi el juggle entra directo),
## pinta cian en vez de amarillo y abre la ventana de daño multiplicado.
func _enter_parry_vulnerable() -> void:
	_parry_vulnerable_until = World.now() + parry_tuning.vulnerable_duration
	_parry_damage_multiplier = parry_tuning.damage_multiplier
	apply_stun(parry_tuning.stun_duration, parry_tuning.cyan_color)

## Multiplicador del daño entrante: >1 mientras dure la ventana cian del parry (lo lee Hurtbox).
func incoming_damage_multiplier() -> float:
	var multiplier := _parry_damage_multiplier if _is_parry_vulnerable() else 1.0
	if super_armor or is_armored() or _armor_broke_frame == Engine.get_physics_frames():
		multiplier *= 1.0 - armor_damage_reduction
	return multiplier * (1.0 - clampf(damage_reduction, 0.0, 1.0))

## Cuanto pega de mas o de menos cualquier golpe suyo (ver `damage_scale`). Lo lee Hurtbox.
func outgoing_damage_multiplier() -> float:
	return randf_range(damage_scale, maxf(damage_scale, damage_scale_max))

func _is_parry_vulnerable() -> bool:
	return World.now() < _parry_vulnerable_until

## Telegraph de la ventana de parry mid-swing: lo llama el MeleeAttack propio (ver
## MeleeAttack.parry_window_changed) cada vez que la ventana se abre o se cierra.
func set_parry_telegraph(open: bool) -> void:
	if _parry_window_open == open:
		return
	_parry_window_open = open
	_refresh_visual_state()

## Punto de contacto real de las dos armas en el parry mas reciente (mundo). Lo llena
## GroundedEnemy.try_parry ANTES de resolve_parry, leyendo MeleeAttack.parry_contact_point().
## WeaponBase lo usa para ubicar el VFX del parry en el choque real, no clampeado contra la mesh
## del cuerpo como el impacto normal (ver WeaponBase._parry_vfx_point). Sin dato: centro del cuerpo.
func parry_weapon_point() -> Vector3:
	return _last_parry_weapon_point if _has_parry_weapon_point else global_position

func receive_stun(stun: StunSettings, feedback_color := Color.TRANSPARENT) -> bool:
	if stun == null:
		return false
	_armor_piercing_hit = stun.breaks_madness_armor
	var stunned := try_apply_stun(stun.duration_for(is_airborne()), stun.poise_damage, feedback_color)
	_armor_piercing_hit = false
	return stunned

## Gate del stun: el golpe come poise y solo stunea si quiebra la reserva. Ya stuneado (o caido en
## ragdoll, que tambien es un estado quebrado) no hay poise que romper: el golpe entra directo y
## extiende — eso sostiene el juggle y encadenar sobre un cuerpo en el piso.
func try_apply_stun(duration: float, poise_damage: float,
		feedback_color := Color.TRANSPARENT) -> bool:
	if super_armor:
		_play_poise_chip_flash()
		return false
	if _armor_absorbs(poise_damage):
		_play_poise_chip_flash()  # la armadura aguanto: fogonazo blanco, sin stun
		return false
	if not is_stunned() and not _ragdolling and not poise.take_poise_damage(poise_damage, is_armored()):
		_play_poise_chip_flash()  # aguanto: fogonazo blanco, sin stun
		return false
	apply_stun(duration, feedback_color)
	return true

## Impacto de hazard: daÃ±o, stun por poise y empuje en una sola reacciÃ³n.
func apply_spike_hit(damage: float, push_direction: Vector3, stun: StunSettings,
		push_settings: PushSettings, feedback_color: Color) -> bool:
	if not can_receive_hit() or health == null:
		return false
	push_direction.y = 0.0
	if push_direction.length_squared() > 0.0001:
		_last_hit_direction = push_direction.normalized()
	_play_hit_sparks()
	_play_hit_flash()
	var died := health.take_damage(damage * incoming_damage_multiplier())
	if died:
		return true
	# El stun corre ANTES del push a proposito: push() solo empuja si la reserva quedo quebrada
	# (ver su gate). Un enemigo que aguanta el hazard come el daño y el fogonazo blanco, y no se mueve.
	if stun != null:
		try_apply_stun(stun.duration_for(is_airborne()), stun.poise_damage, feedback_color)
	if push_settings != null:
		push(push_direction, push_settings)
	return false

func _on_membership_changed(active_now: bool) -> void:
	_is_active = active_now
	collision_layer = World.LAYER_ENEMY if _is_active else 0
	if _bounce_hitbox != null:
		_bounce_hitbox.set_active(_is_active)
	# La colision fisica es un OR bidireccional (A.layer & B.mask != 0 o B.layer & A.mask != 0):
	# vaciar solo collision_layer no basta, porque el mask del enemigo seguia incluyendo al jugador
	# y esa direccion sola ya bastaba para que siguiera siendo solido en el otro mundo. Inactivo solo
	# necesita seguir chocando contra el piso/paredes (sigue roameando, ver tick_base).
	collision_mask = (World.LAYER_WORLD | World.LAYER_PLAYER | World.LAYER_ENEMY) \
			if _is_active else World.LAYER_WORLD
	if hurtbox != null:
		# El switch puede venir desde un golpe/pickup (callback de area_entered), o sea
		# durante el flush de queries de fisica, donde el motor BLOQUEA set_monitorable.
		# set_deferred lo aplica al terminar el flush; si no, la hurtbox se desincroniza y
		# el enemigo queda activo pero intocable (no lo detecta ningun hitbox).
		hurtbox.set_deferred("monitorable", _is_active)
	_refresh_visual_state()
	on_world_changed()

func on_world_changed() -> void:
	pass

func _setup_bounce_hitbox() -> void:
	if _body_shape == null or _body_shape.shape == null:
		return
	var radius := bounce_hitbox_radius
	if radius <= 0.0:
		radius = _derive_bounce_radius(_body_shape.shape)
	_bounce_hitbox = EnemyBounceHitbox.new()
	add_child(_bounce_hitbox)
	_bounce_hitbox.setup(self, radius, bounce_hitbox_debug)
	_center_bounce_hitbox()

## La esfera de rebote va centrada en la capsula del cuerpo, no en el origen del enemigo (los pies):
## en el origen quedaba medio enterrada y a la altura de la cabeza no se alcanzaba. Se re-centra
## cada vez que la pose mueve la capsula (acostado), asi la esfera sigue al cuerpo fisico.
func _center_bounce_hitbox() -> void:
	if _bounce_hitbox != null and _body_shape != null:
		_bounce_hitbox.position = _body_shape.position

## Radio del volumen de rebote derivado del shape corporal. Cubre el volumen del cuerpo entero
## mas un margen generoso para que el rebote sea pedible desde fuera de la colision solida.
func _derive_bounce_radius(body_shape: Shape3D) -> float:
	if body_shape is CapsuleShape3D:
		var capsule := body_shape as CapsuleShape3D
		return maxf(capsule.radius, capsule.height * 0.5) + 0.45
	elif body_shape is SphereShape3D:
		return (body_shape as SphereShape3D).radius + 0.45
	elif body_shape is BoxShape3D:
		return (body_shape as BoxShape3D).size.length() * 0.5 + 0.45
	elif body_shape is CylinderShape3D:
		var cylinder := body_shape as CylinderShape3D
		return maxf(cylinder.radius, cylinder.height * 0.5) + 0.45
	return 1.0

func on_hurtbox_hit(from: Node, _damage: float, hit_direction: Vector3, stun: StunSettings) -> void:
	if not can_receive_hit():
		return
	_remember_hit_direction(from, hit_direction)
	_play_hit_sparks()
	_play_hit_exit()
	_play_hit_dither_flash()
	if hostility == Hostility.PASSIVE:
		_on_passive_attacked(from)
	elif from is EnemyBase:
		react_to_enemy_attack(from)
	_incoming_armor_points = _armor_points_from(from)
	_apply_stun_from_settings(stun)
	_incoming_armor_points = 1.0

func _on_passive_attacked(from: Node) -> void:
	_provoke_nearby(from)

## Gancho de IA: GroundedEnemy fija al atacante como objetivo temporal. La base conserva
## la identidad de hostilidad y permite que otros tipos de enemigo ignoren esta reaccion.
func react_to_enemy_attack(_attacker: Node) -> void:
	pass

func _apply_stun_from_settings(stun: StunSettings) -> void:
	if stun == null:
		try_apply_stun(1.0, 1.0)
	else:
		receive_stun(stun)

## Puntos que le saca cada golpe suyo a una armadura. Lo pregunta el que recibe.
func armor_hit_points() -> float:
	return armor_break_points

func _armor_points_from(from: Node) -> float:
	if is_instance_valid(from) and from.has_method("armor_hit_points"):
		return float(from.call("armor_hit_points"))
	return 1.0

## El dado de nacimiento: `armor_hits_to_break` mas lo que salga en `armor_roll_weights`.
func _roll_armor_points() -> float:
	var total := 0.0
	for weight in armor_roll_weights:
		total += weight
	var roll := randf() * total
	for i in armor_roll_weights.size():
		roll -= armor_roll_weights[i]
		if roll < 0.0:
			return float(armor_hits_to_break + i)
	return float(armor_hits_to_break)

## La armadura se come el stun de este golpe. Ya stuneado o caido no cobra puntos: por eso todo el
## combo de un golpe que stunea con armadura cuenta una sola vez.
func _armor_absorbs(poise_damage: float) -> bool:
	if poise_damage <= 0.0 or is_stunned() or _ragdolling or not is_armored():
		return false
	_damage_armor(_incoming_armor_points)
	return not _armor_piercing_hit

func _damage_armor(points: float) -> void:
	_armor_points -= points
	if _armor_points > 0.0:
		return
	_armor_points = 0.0
	_armor_broke_frame = Engine.get_physics_frames()
	if combat_state == CombatState.ARMORED:
		combat_state = CombatState.NORMAL
	_refresh_visual_state()

func _provoke_nearby(attacker: Node) -> void:
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as EnemyBase
		if enemy == null or enemy == self or enemy.is_dead():
			continue
		if enemy.hostility != Hostility.PASSIVE:
			continue
		if global_position.distance_to(enemy.global_position) <= alert_radius:
			enemy.react_to_enemy_attack(attacker)

func _update_combat_state() -> void:
	# EN EL AIRE EL STUN NO VENCE: un cuerpo desplazado (launch/push/spike) sigue stuneado hasta
	# TOCAR EL PISO, aunque su reloj ya haya expirado. Sin esto el stun moria a media caida y con el
	# se caian push/slam/slam_bounce/slam_arc, que exigen is_stunned(): el juggle se cortaba solo
	# mientras el enemigo seguia visiblemente por el aire. `_airborne_until` es fijo, asi que la
	# caída arranca igual cuando termina el Floater o cuando toca piso.
	# Generaliza lo que _do_bounce_arc ya hacia a mano para el pique del Mazo. *(2026-07-19)*
	# El slide posterior a un push prolonga el stun de forma semantica: mientras el cuerpo siga
	# deslizandose, no puede levantarse ni devolverle el control a la IA aunque su reloj venciera.
	if combat_state == CombatState.STUNNED and World.now() >= _stunned_until and not is_airborne() \
			and not _push_floor_slide_active:
		combat_state = CombatState.NORMAL
		_recovery_until = World.now() + post_stun_recovery_time
		_reset_stun_reaction()
		_refresh_visual_state()
	# En el aire, stuneado (stun normal o vulnerable por parry) o caido en ragdoll el reloj de
	# poise queda congelado: no decae el acumulado ni corre el recovery_time. Ver combat/poise.gd.
	poise.set_paused(is_airborne() or is_stunned() or _ragdolling)

## Apaga el Float vertical en curso. Va junto a cada `_airborne_until = World.now()`: los moves que
## se adueñan de la vertical (slam, push, pique) no deben heredar el Float de un ataque anterior.
func _cancel_air_hold() -> void:
	if floater != null:
		floater.cancel_float()

func _begin_airborne() -> void:
	if air_state == AirState.AIRBORNE:
		return
	air_state = AirState.AIRBORNE
	_airborne_ground_y = global_position.y
	_left_ground_once = false  # hasta que salga del rango de GroundSense no cuenta como "toco"

func _update_airborne(delta: float) -> void:
	# Durante el pique el arco es dueño del horizontal: el decay del stun lo frenaria y mataria el
	# rebote genuino. Por eso _bouncing lo saltea (sigue stuneado, pero sin comerse la velocidad).
	# El push tampoco se come el decay, por la misma razon que el pique: su arco garantiza una
	# DISTANCIA, y frenar el horizontal a media trayectoria lo haria caer corto siempre.
	if is_stunned() and not _bouncing and not _push_active:
		_tick_stun_knockback(delta)
	if mover != null and mover.is_moving():
		# Mover (nuevo): durante la subida del launch el Mover es dueno del movimiento (ex
		# _launch_routine). Corre antes que todo: sin gravedad, sin hold, sin deteccion de aterrizaje.
		mover.tick(delta)
		return
	if _tick_push_apex_slowmo(delta):
		pass  # la camara lenta de la cuspide ya puso la velocidad de este frame
	elif floater != null and floater.is_floating():
		# Floater: politica de caida pedida por el ataque. Prioridad sobre el timer legacy
		# `_airborne_until`; mientras esta activo sostiene la vertical y el resto de
		# _update_airborne (aterrizaje, push arc) sigue corriendo.
		velocity.y = floater.apply_fall(velocity.y, _air_gravity, delta)
	elif World.now() < _airborne_until and velocity.y <= 0.0:
		velocity.y = 0.0
	else:
		velocity.y += _air_gravity * delta
	_apply_character_unstack()
	var arrival_velocity := velocity
	move_and_slide()
	_tick_push_wall_bounce(arrival_velocity)
	# La esfera GroundSense siente el piso un pelo antes que los pies: el ragdoll de un cuerpo
	# acostado arranca justo antes del contacto real y se ve mas natural (anticipacion). Solo
	# cuenta despues de haber salido del rango una vez (si no, un push desde el piso dispararia
	# en el frame 0). Los pushes bajos que nunca salen del rango caen por is_on_floor().
	# Sin ragdoll la anticipacion no aplica: no hay swap fisico que adelantar, y aterrizar antes de
	# tiempo solo dejaria al cuerpo enderezandose flotando. Manda is_on_floor().
	var sensed := ground_sense != null and ground_sense.has_overlapping_bodies()
	if not sensed:
		_left_ground_once = true
	var early_ground := use_ragdoll and _lying and _left_ground_once and sensed
	if World.on_solid_floor(self) or early_ground:
		if _try_push_floor_bounce():
			return
		_arm_push_floor_slide()
		if _push_active and _push_settings != null \
				and _push_settings.stops_on(PushSettings.STOP_ON_FLOOR):
			_end_push()
		if _slam_bounce:
			_do_bounce()
		elif _lying:
			_start_ragdoll()
		else:
			_land()

## Camara lenta en la cuspide del push (`PushSettings.apex_slowmo_seconds`). Arranca cuando la vertical
## del arco deja de subir; mientras dura, el MISMO arco sigue corriendo (avance y curva del push) pero
## en tiempo lento: el cuerpo se mueve a `apex_slowmo_time_scale` de su velocidad real y la aceleracion
## del push tambien corre a esa escala. Recorre un poco, no se clava. Al vencer, el push se corta y
## cae a velocidad normal con su `airborne_gravity`, acelerando, con `apex_fall_forward_percent` del
## avance: la caida sale curva.
## Devuelve true si este frame la velocidad es suya.
func _tick_push_apex_slowmo(delta: float) -> bool:
	if _push_apex_done or not _push_active or _push_settings == null:
		return false
	var settings := _push_settings
	var now := World.now()
	if _push_apex_until < 0.0:
		if velocity.y + _air_gravity * delta > 0.0:
			return false  # todavia sube: el arco normal sigue
		_push_apex_until = now + settings.apex_slowmo_seconds
		_brazo_link_until = _push_apex_until
		_brazo_link_settings = settings
		_push_apex_horizontal = Vector3(velocity.x, 0.0, velocity.z)
		_push_apex_fall = maxf(velocity.y, 0.0)
		_spawn_push_apex_vfx(settings)
		if settings.apex_aberration_amount > 0.0:
			GameManager.punch_pulse(settings.apex_slowmo_seconds, 0.0, 1.0, 0.0, 1.0,
					2.0, 0.0, settings.apex_aberration_amount)
	var slow := settings.apex_slowmo_time_scale
	if now >= _push_apex_until:
		# Fin de la camara lenta: se corta el push y cae a velocidad normal (sin escalar), con el
		# `apex_fall_forward_percent` del avance que traia: la gravedad lo curva hacia abajo.
		_push_apex_done = true
		_end_push()
		_air_gravity = airborne_gravity
		velocity = _push_apex_horizontal * (settings.apex_fall_forward_percent * 0.01)
		velocity.y = _push_apex_fall
		return false
	_push_apex_fall += _air_gravity * delta * slow  # el arco sigue curvando, en tiempo lento
	var real := _push_apex_horizontal
	real.y = _push_apex_fall
	velocity = real * slow
	return true

## El aviso pertenece al push: solo sale al entrar realmente en el tramo lento, una vez.
func _spawn_push_apex_vfx(settings: PushSettings) -> void:
	if settings.apex_vfx_scene == null:
		return
	_spawn_push_apex_star(self, settings, settings.apex_vfx_target_scale_multiplier)
	if settings.apex_vfx_source != null:
		var source := settings.apex_vfx_source.get_ref() as Node3D
		if is_instance_valid(source) and source != self:
			_spawn_push_apex_star(source, settings)

func _spawn_push_apex_star(body: Node3D, settings: PushSettings, size_multiplier := 1.0) -> void:
	var at := body.global_position + settings.apex_vfx_fallback_offset
	for node: Node in body.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		var bone := skeleton.find_bone(settings.apex_vfx_bone)
		if bone >= 0:
			at = (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin
			break
	var star := VfxInjector.spawn_impact_recolored(settings.apex_vfx_scene, body, at,
			settings.apex_vfx_scale * size_multiplier, settings.apex_vfx_color, settings.apex_vfx_color,
			settings.apex_vfx_brightness, Vector3.ZERO, settings.apex_slowmo_seconds)
	if star != null:
		_brazo_link_stars.append(star)

func _clear_brazo_link_stars() -> void:
	for star: Node in _brazo_link_stars:
		if is_instance_valid(star):
			star.queue_free()
	_brazo_link_stars.clear()

## Brazo-link: se consulta al PULSAR el Brazo durante la estrella, sin exigir impacto.
## Solo el atacante que genero esta ventana puede consumirla, una vez y antes de que venza.
func consume_brazo_link(source: Node3D) -> PushSettings:
	if not can_receive_hit() or apex_arm_response == ApexArmResponse.NONE \
			or _apex_arm_consumed or _brazo_link_settings == null \
			or _brazo_link_settings.apex_arm_mover == null or World.now() >= _brazo_link_until:
		return null
	if _brazo_link_settings.apex_vfx_source == null \
			or _brazo_link_settings.apex_vfx_source.get_ref() != source:
		return null
	_apex_arm_consumed = true
	_clear_brazo_link_stars()
	var settings := _brazo_link_settings
	_brazo_link_settings = null
	_end_push()
	# El slide se procesa antes que el Mover en tick_base. Si queda activo, el enlace acepta el
	# recorrido pero el cuerpo sigue obedeciendo al slide y no viaja hacia el Player.
	_push_floor_slide_active = false
	_push_floor_slide_speed = 0.0
	_stop_push_smoke()
	if _ragdolling:
		_interrupt_ragdoll()
	# La estrella ya autoriza el enlace aunque el arco haya aterrizado hace un instante.
	_begin_airborne()
	velocity = Vector3.ZERO
	request_float(settings.apex_arm_mover.float_duration, settings.apex_arm_mover.float_fall_scale)
	return settings

## Reemplaza el corrector del frame previo antes de aplicar el actual. Sumarlos cada frame
## convertía una separación de 6 m/s en aceleración ilimitada cuando dos cuerpos se apilaban.
func _apply_character_unstack() -> void:
	velocity.x -= _unstack_velocity.x
	velocity.z -= _unstack_velocity.z
	_unstack_velocity = World.character_unstack_velocity(self, World.CHARACTER_UNSTACK_SPEED)
	velocity.x += _unstack_velocity.x
	velocity.z += _unstack_velocity.z

func _do_bounce() -> void:
	_slam_bounce = false
	if _bounce_ballistic:
		_do_bounce_arc()
	else:
		_do_bounce_vertical()

## Rebote vertical (Espada): sube a la altura objetivo con el launcher lineal.
func _do_bounce_vertical() -> void:
	var target_y := global_position.y
	if _bounce_target_y.is_valid():
		target_y = _bounce_target_y.call()
	var height := target_y - global_position.y
	if height <= 0.1:
		_land()
		return
	launch(height, _bounce_hang_time)

## Pique balistico (Mazo): arco propio (velocity + gravedad del pique), stuneado todo el arco. No se
## ata a una altura: la da la fisica. Al aterrizar, el cuerpo acostado (_set_lying) arranca el ragdoll,
## que hereda esta velocidad y rueda.
func _do_bounce_arc() -> void:
	if _bounce_up_speed <= 0.0 and _bounce_forward_speed <= 0.0:
		_land()
		return
	_begin_airborne()
	_left_ground_once = false  # recien toco el piso; que no dispare el ragdoll hasta despegar del pique
	_bouncing = true
	_air_gravity = _bounce_gravity  # el arco cae con la gravedad del pique
	_airborne_until = World.now()   # sin hang: arco balistico puro
	_cancel_air_hold()
	velocity = _bounce_dir * _bounce_forward_speed
	velocity.y = _bounce_up_speed
	_set_lying(true)
	# Stuneado todo el vuelo del pique (~2*up/gravedad): extiende el stun para cubrirlo.
	var airtime := 2.0 * _bounce_up_speed / maxf(0.1, absf(_bounce_gravity))
	combat_state = CombatState.STUNNED
	_stunned_until = maxf(_stunned_until, World.now() + airtime)

func _land() -> void:
	air_state = AirState.GROUNDED
	velocity = Vector3.ZERO
	_unstack_velocity = Vector3.ZERO
	_cancel_air_hold()  # tocar el piso corta el hang, igual que en el Player
	_bouncing = false
	_end_push()
	_push_floor_bounces = 0
	_push_wall_bounces = 0
	_push_floor_slide_active = false
	_stop_push_smoke()
	_air_gravity = airborne_gravity  # limpia el override del push para el proximo vuelo

## Acuesta al enemigo: la pose horizontal del vuelo (push o stun aereo). Reusa el mismo eje que
## la inclinacion del stun, pero al angulo pleno `lie_angle`. Solo cambia el gesto; la trayectoria
## (arco del push / hang del stun) no se toca. Ignora si ya esta el ragdoll fisico en el piso.
func _set_lying(on: bool) -> void:
	_lying = on
	if visual == null or _ragdolling:
		return
	var target := _tilt_quaternion(lie_angle) if on else Quaternion.IDENTITY
	var pivot := _lie_pivot() if on else Vector3.ZERO
	_rotate_visual_to(target, pivot, stun_tilt_time)

## Pivote de la pose acostada: la MITAD del modelo (centro de la capsula), no los pies. El cuerpo
## stuneado se tumba girando sobre su centro. En el piso (ragdoll) el pivote ya no importa: manda
## la fisica. La inclinacion corta del stun en tierra sigue pivotando desde los pies (pivot cero).
func _lie_pivot() -> Vector3:
	return Vector3.UP * _body_center_height()

## Rota el Visual alrededor de `pivot` (espacio local del enemigo), no de su origen (los pies):
## origin = pivot - R*pivot. Setea rotacion y posicion por separado para NO pisar la escala del
## squash, que corre en su propio tween en paralelo.
func _apply_visual_rotation(q: Quaternion, pivot: Vector3) -> void:
	var pose := Transform3D(Basis(q), pivot - Basis(q) * pivot + Vector3.DOWN * _lie_drop(q, pivot))
	visual.quaternion = q
	visual.position = pose.origin
	# La capsula del cuerpo gira igual, sobre el mismo pivote: acostado, el cuerpo fisico tambien.
	if body_collision_follows_pose:
		if _body_shape != null:
			_body_shape.transform = pose * _body_shape_rest
			_center_bounce_hitbox()
		if hurtbox != null:
			hurtbox.transform = pose * _hurtbox_rest

## Cuanto baja el cuerpo al acostarse para quedar APOYADO sobre los pies del CharacterBody, no
## flotando a la altura del centro. Girar la capsula sobre su centro (0.9 m) dejaba su costado a
## 0.5 m del origen: al aterrizar acostado los pies quedaban medio metro bajo el piso y al pararse el
## enemigo quedaba hundido. Crece con la inclinacion (1 - cos): la del stun en tierra, que pivota en
## los pies, no baja nada.
func _lie_drop(q: Quaternion, pivot: Vector3) -> float:
	if pivot == Vector3.ZERO:
		return 0.0
	var capsule := _body_shape.shape as CapsuleShape3D if _body_shape != null else null
	var radius := capsule.radius if capsule != null else 0.4
	return maxf(0.0, _body_center_height() - radius) * (1.0 - cos(q.get_angle()))

func _tween_visual_rotation(t: float, from_q: Quaternion, to_q: Quaternion, pivot: Vector3) -> void:
	_apply_visual_rotation(from_q.slerp(to_q, t), pivot)

func _rotate_visual_to(target: Quaternion, pivot: Vector3, duration: float) -> void:
	if _stun_tween != null:
		_stun_tween.kill()
	var from_q := visual.quaternion
	_stun_tween = create_tween()
	_stun_tween.tween_method(
			_tween_visual_rotation.bind(from_q, target, pivot), 0.0, 1.0, maxf(0.01, duration))

## Aterrizaje de un cuerpo acostado: el CharacterBody se apaga y un RigidBody capsula (el ragdoll)
## toma la posta con la velocidad y un giro para rodar. El rigid body SOLO existe aca, en el piso.
func _start_ragdoll() -> void:
	_bouncing = false
	if not use_ragdoll or ragdoll_body == null:
		# Ragdoll apagado, o escena sin nodo Ragdoll (fallback defensivo, como el resto de modulos
		# opcionales por get_node_or_null): aterriza de pie. _set_lying (no `_lying = false` a secas)
		# porque hay que DESHACER la pose acostada del vuelo; sin eso el cuerpo camina horizontal.
		if _push_floor_slide_active:
			air_state = AirState.GROUNDED
			velocity.y = 0.0
			_end_push()
			return
		_land_lying()
		return
	_ragdolling = true
	air_state = AirState.GROUNDED
	_airborne_until = -999.0
	_ragdoll_until = maxf(World.now() + ragdoll_getup_delay, _stunned_until)
	if _stun_tween != null:
		_stun_tween.kill()
	if _squash_tween != null:
		_squash_tween.kill()
	# El cuerpo deja de colisionar y de verse; el ragdoll es lo visible mientras rueda.
	if _body_shape != null:
		_body_shape.set_deferred("disabled", true)
	if visual != null:
		visual.visible = false
	_play_ragdoll_visual_pose()
	# Arranca donde estaba el cuerpo (capsula centrada), ya acostado, heredando su velocidad.
	var center := global_position + Vector3.UP * _body_center_height()
	ragdoll_body.global_transform = Transform3D(Basis(_tilt_quaternion_world(lie_angle)), center)
	ragdoll_body.freeze = false
	ragdoll_body.visible = true
	ragdoll_body.linear_velocity = velocity
	ragdoll_body.angular_velocity = _ragdoll_spin_axis() * ragdoll_spin
	velocity = Vector3.ZERO
	_refresh_visual_state()

func _update_ragdoll(delta: float) -> void:
	if ragdoll_body != null:
		_tick_push_floor_slide(delta)
		# El cuerpo (Hurtbox, luz, chispas) sigue al ragdoll en el plano mientras rueda.
		global_position.x = ragdoll_body.global_position.x
		global_position.z = ragdoll_body.global_position.z
	if World.now() >= _ragdoll_until:
		_end_ragdoll()

## Controla el movimiento horizontal del ragdoll despues de que un push aterriza. La fisica sigue
## resolviendo el contacto vertical y el giro; solo imponemos el plano para tener un knob de feel
## estable en vez de depender de la friccion del RigidBody.
func _tick_push_floor_slide(delta: float) -> void:
	if not _push_floor_slide_active or ragdoll_body == null:
		return
	# Se acabo el piso: el ragdoll ya cae con su gravedad. El slide termina y deja de imponerle la
	# horizontal, asi no sigue deslizando derecho sobre el vacio.
	if ragdoll_body.linear_velocity.y < -PUSH_SLIDE_FALL_SPEED:
		_push_floor_slide_active = false
		_stop_push_smoke()
		return
	_push_floor_slide_speed = move_toward(_push_floor_slide_speed, 0.0,
			_push_floor_slide_deceleration * delta)
	if _push_floor_slide_speed <= 0.0:
		_push_floor_slide_active = false
		_stop_push_smoke()
		var deceleration_stopped_velocity := ragdoll_body.linear_velocity
		deceleration_stopped_velocity.x = 0.0
		deceleration_stopped_velocity.z = 0.0
		ragdoll_body.linear_velocity = deceleration_stopped_velocity
		return
	var planar_velocity := _push_floor_slide_direction * _push_floor_slide_speed
	var ragdoll_velocity := ragdoll_body.linear_velocity
	ragdoll_velocity.x = planar_velocity.x
	ragdoll_velocity.z = planar_velocity.z
	ragdoll_body.linear_velocity = ragdoll_velocity

## Variante sin ragdoll: conserva la pose acostada del CharacterBody y aplica los mismos knobs
## de frenada. Asi el feel del push no depende de que el prefab active fisica de ragdoll.
func _tick_push_floor_slide_character_body(delta: float) -> void:
	_push_floor_slide_speed = move_toward(_push_floor_slide_speed, 0.0,
			_push_floor_slide_deceleration * delta)
	if _push_floor_slide_speed <= 0.0:
		_finish_push_floor_slide_character_body()
		return
	velocity = _push_floor_slide_direction * _push_floor_slide_speed
	velocity.y = -1.0  # pegado al piso: con vertical 0 el slide seguia derecho sobre el vacio
	move_and_slide()
	if not World.on_solid_floor(self):
		_drop_off_push_floor_slide()

## Se acabo el piso a mitad del slide: el slide termina y el cuerpo cae acostado con su gravedad
## normal, conservando la horizontal que traia. Al tocar piso aterriza como cualquier caida acostada.
func _drop_off_push_floor_slide() -> void:
	_push_floor_slide_active = false
	_stop_push_smoke()
	_begin_airborne()
	_air_gravity = airborne_gravity
	_airborne_until = World.now()
	velocity.y = 0.0

func _finish_push_floor_slide_character_body() -> void:
	_push_floor_slide_active = false
	_stop_push_smoke()
	_land_lying()

## Aterrizaje acostado sin ragdoll: se apoya en el piso y se levanta con la animacion, igual que
## al salir del ragdoll (ragdoll_recovered). El Visual vuelve neutro de golpe porque el clip de
## levantarse ya arranca tirado en el piso: sumarle la inclinacion procedural lo doblaria.
##
## Un slam con `floor_time` (`knock_down`) lo deja antes ese tiempo tirado y stuneado, con la pose
## acostada procedural; recien despues se endereza y arranca el clip de levantarse.
func _land_lying() -> void:
	_land()
	_floor_lie_id += 1
	var wait := _floor_lie_time
	_floor_lie_time = 0.0
	if wait > 0.0:
		_lie_on_floor(wait, _floor_lie_id)
		return
	_stand_up_from_lying()

## Espera tirado en el piso. Si en el medio lo relanzan o aterriza acostado otra vez, el id cambia
## (o ya no esta en el piso) y esta espera no lo levanta: lo resuelve el aterrizaje nuevo.
func _lie_on_floor(seconds: float, id: int) -> void:
	hold_stun_for_getup(seconds)
	await get_tree().create_timer(seconds, false, true).timeout
	if id != _floor_lie_id or _dead or _ragdolling or is_airborne():
		return
	_stand_up_from_lying()

func _stand_up_from_lying() -> void:
	_lying = false
	if _stun_tween != null:
		_stun_tween.kill()
	if visual != null:
		_apply_visual_rotation(Quaternion.IDENTITY, Vector3.ZERO)
	ragdoll_recovered.emit()
	_refresh_visual_state()

## Mientras se levanta del piso cuenta como stun: no camina, no ataca, y un golpe lo interrumpe
## (entra el stun normal). Lo pide EnemyAnimationController con el largo real del clip.
func hold_stun_for_getup(seconds: float) -> void:
	if _dead or seconds <= 0.0:
		return
	combat_state = CombatState.STUNNED
	_stunned_until = maxf(_stunned_until, World.now() + seconds)
	_refresh_visual_state()

## El ragdoll fisico sigue siendo una capsula por ahora, pero su visual es el maniqui UAL. Se deja
## congelado en una pose de impacto para que ruede como un cuerpo y no como una capsula visible.
func _play_ragdoll_visual_pose() -> void:
	if ragdoll_body == null:
		return
	var animation_player := _find_animation_player(ragdoll_body)
	if animation_player == null or not animation_player.has_animation(&"Hit_Knockback"):
		return
	animation_player.play(&"Hit_Knockback")
	animation_player.advance(0.12)
	animation_player.pause()

func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _freeze_ragdoll_for_stun() -> void:
	if ragdoll_body == null:
		return
	ragdoll_body.linear_velocity = Vector3.ZERO
	ragdoll_body.angular_velocity = Vector3.ZERO
	ragdoll_body.freeze = true
	_ragdoll_until = maxf(_ragdoll_until, _stunned_until)

## Devuelve el control al CharacterBody donde quedo el ragdoll: X/Z del RigidBody y Y del piso
## real (raycast, no la altura de despegue). Congela y esconde el RigidBody, reactiva colision y
## Visual. NO endereza: el que llama decide (getup normal o re-launch para juggle). Devuelve la
## posicion donde estaba el ragdoll.
func _restore_body_from_ragdoll() -> Vector3:
	_push_floor_slide_active = false
	_stop_push_smoke()
	var rest := ragdoll_body.global_position if ragdoll_body != null else global_position
	if ragdoll_body != null:
		ragdoll_body.freeze = true
		ragdoll_body.visible = false
		ragdoll_body.linear_velocity = Vector3.ZERO
		ragdoll_body.angular_velocity = Vector3.ZERO
	_ragdolling = false
	air_state = AirState.GROUNDED
	velocity = Vector3.ZERO
	# La Y sale de un raycast al piso real: si el ragdoll rodo por un borde a otro nivel, el cuerpo
	# se para donde quedo y no salta de vuelta a la altura desde la que lo lanzaron.
	global_position.x = rest.x
	global_position.z = rest.z
	global_position.y = _floor_y_below(rest, _airborne_ground_y)
	if _body_shape != null:
		_body_shape.set_deferred("disabled", false)
	if visual != null:
		visual.visible = true
		visual.scale = Vector3.ONE
	return rest

## Se para: restaura el cuerpo donde se asento el ragdoll y lo endereza con un tween.
func _end_ragdoll() -> void:
	_restore_body_from_ragdoll()
	_lying = false
	if visual != null:
		# LayToIdle anima la incorporacion con el esqueleto; el padre visual vuelve neutro para no
		# sumar la antigua inclinacion procedural al clip.
		_apply_visual_rotation(Quaternion.IDENTITY, Vector3.ZERO)
	ragdoll_recovered.emit()
	_refresh_visual_state()

## Un golpe que va a re-levantar (juggle) interrumpe el ragdoll: el cuerpo vuelve a mandar donde
## quedo y sigue acostado para el nuevo vuelo. El ragdoll ya es un estado quebrado (venia de stun o
## push), asi que el poise no lo frena (ver _breaks_poise / try_apply_stun). Lo llama launch().
func _interrupt_ragdoll() -> void:
	if not _ragdolling:
		return
	_restore_body_from_ragdoll()
	_lying = true
	# El cuerpo sigue quebrado: se marca STUNNED para que el stun del mismo golpe (que cae justo
	# despues, en el receive_hit del hitbox) entre directo y sostenga el juggle, sin depender de
	# que el poise del launcher vuelva a quebrar la reserva. El landed extiende la duracion real.
	combat_state = CombatState.STUNNED
	_refresh_visual_state()

## Y del piso justo debajo de `pos` (mask LAYER_WORLD). Si no encuentra piso (borde/vacio) devuelve
## `fallback` (la altura de despegue). Barre desde el centro de la capsula hacia abajo.
func _floor_y_below(pos: Vector3, fallback: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return fallback
	var from := pos + Vector3.UP * _body_center_height()
	var to := pos + Vector3.DOWN * 50.0
	var query := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD)
	var hit := space.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else fallback

## Altura del centro de la capsula sobre los pies (el CollisionShape del cuerpo esta offset +Y).
func _body_center_height() -> float:
	# La de escena, no la actual: la capsula gira con la pose y su altura no es la del centro.
	return _body_shape_rest.origin.y if _body_shape != null else 0.9

## Eje horizontal, perpendicular a la direccion del golpe, sobre el que voltea el ragdoll al rodar.
func _ragdoll_spin_axis() -> Vector3:
	var dir := Vector3(_last_hit_direction.x, 0.0, _last_hit_direction.z)
	if dir.length_squared() < 0.0001:
		return Vector3.RIGHT
	var axis := Vector3.UP.cross(dir.normalized())
	return axis.normalized() if axis.length_squared() > 0.0001 else Vector3.RIGHT

## Dirección en la que este enemigo retrocede y se inclina al ser golpeado: SIEMPRE se aleja
## del atacante, nunca de la hitbox que lo tocó. La hoja del arma orbita alrededor del jugador
## (ver la Hand en WeaponBase), así que a mitad de un swing está a un costado del enemigo —
## usarla como origen mandaba el retroceso de lado, o de vuelta hacia el jugador.
## hit_direction (hitbox → hurtbox) queda solo de fallback: golpes sin atacante posicionable.
## Fuerza la direccion del PROXIMO golpe recibido en vez de deducirla del atacante. Se consume en
## el primer `_remember_hit_direction`, asi que vale para un golpe y despues vuelve el calculo
## normal — un override que sobrevive es un enemigo que se acuesta mal el resto de la pelea.
##
## Existe porque la regla de abajo (deducir del atacante) resuelve el problema del MELEE, donde la
## hoja orbita al jugador. Un proyectil no orbita: viaja recto, y quien lo tiro puede estar en
## cualquier lado — mas todavia tras un homing o un deflect. Ahi la trayectoria ES la direccion real
## del golpe. `apply_spike_hit` ya escribia `_last_hit_direction` a mano por el mismo motivo.
##
## Ojo que esto no es solo pose: `_apply_stun_knockback` mueve el cuerpo con esta direccion, asi que
## tambien decide hacia donde retrocede el golpeado. *(2026-08-04)*
func override_next_hit_direction(direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return
	_hit_direction_override = flat.normalized()

func _remember_hit_direction(from: Node, hit_direction: Vector3) -> void:
	if _hit_direction_override.length_squared() > 0.0001:
		_last_hit_direction = _hit_direction_override
		_hit_direction_override = Vector3.ZERO
		return
	var attacker := from as Node3D
	if attacker != null:
		var away := global_position - attacker.global_position
		away.y = 0.0
		if away.length_squared() > 0.0001:
			_last_hit_direction = away.normalized()
			return
	if hit_direction.length_squared() > 0.0001:
		_last_hit_direction = hit_direction.normalized()

## Chispas del impacto: nacen en la superficie que mira al atacante, no en el centro del cuerpo.
## Salen en TODO golpe recibido, stunee o no. El emisor es `top_level`, asi que las particulas
## viven en el mundo: el squash, la inclinacion y el giro del enemigo no las deforman.
## Arranca la estela del push. El emisor NO usa local_coords, asi que las nubes quedan clavadas
## donde nacieron y el enemigo las va dejando atras: eso es lo que dibuja el recorrido del empujon
## en vez de una nube pegada al cuerpo.
func _start_push_smoke() -> void:
	if push_smoke == null:
		return
	_apply_push_smoke_color()
	push_smoke.restart()
	push_smoke.emitting = true

## Corta la EMISION, no las particulas vivas: las nubes que ya salieron terminan su lifetime y se
## disuelven solas. Cortarlas de golpe haria desaparecer la estela en el aire.
func _stop_push_smoke() -> void:
	if push_smoke == null:
		return
	push_smoke.emitting = false

## Pinta la estela. Se aplica por codigo aunque el color sea fijo para que el emisor no tenga que
## guardar el mismo valor repetido en cada prefab: la fuente es el export de aca.
func _apply_push_smoke_color() -> void:
	if push_smoke == null:
		return
	# Duck typing igual que VfxInjector: sirve con SmokeStylizedVFX o cualquier emisor que exponga
	# las mismas props, sin atar EnemyBase a una clase de VFX concreta.
	if "tint_color" in push_smoke:
		push_smoke.set("tint_color", push_smoke_color)
	if "brightness" in push_smoke:
		push_smoke.set("brightness", push_smoke_brightness)

func _play_hit_sparks() -> void:
	if hit_sparks == null:
		return
	var toward_attacker := -_last_hit_direction  # _last_hit_direction se aleja del atacante
	hit_sparks.global_position = global_position \
			+ Vector3.UP * hit_sparks_height \
			+ toward_attacker * hit_sparks_offset
	hit_sparks.restart()
	hit_sparks.emitting = true

## El rojo es un estado visual temporal que tambien consulta `_refresh_visual_state`, asi que el
## refresh amarillo/cian del stun no lo puede tapar en el mismo frame.
func _play_hit_flash() -> void:
	if _dead or not _is_active or hit_flash_time <= 0.0:
		return
	_hit_flash_active = true
	if _hit_flash_tween != null and _hit_flash_tween.is_valid():
		_hit_flash_tween.kill()
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_interval(hit_flash_time)
	_hit_flash_tween.tween_callback(_end_hit_flash)
	_refresh_visual_state()

## Particulas por la ESPALDA: nacen en el cuerpo, corridas hacia el lado opuesto al atacante, y
## salen en esa direccion. Le pegas de frente y le salen por atras.
func _play_hit_exit() -> void:
	if hit_exit == null:
		return
	var away := Vector3(_last_hit_direction.x, 0.0, _last_hit_direction.z)  # se aleja del atacante
	if away.length_squared() < 0.0001:
		away = -forward()
	away = away.normalized()
	var origin := global_position + Vector3.UP * hit_exit_height + away * hit_exit_offset
	# El emisor dispara por su -Z (direction del process material): se lo apunta hacia la espalda.
	hit_exit.global_transform = Transform3D(Basis.looking_at(away, Vector3.UP), origin)
	hit_exit.restart()
	hit_exit.emitting = true

## Fogonazo blanco tramado: overlay sobre cada malla del cuerpo, que arranca en `hit_dither_start`
## de pixeles encendidos y se disuelve a 0. No toca los materiales del cuerpo, asi que convive con
## el amarillo del stun y el color de mundo sin pisarlos. Al terminar saca el overlay.
func _play_hit_dither_flash() -> void:
	if _dead or not _is_active or hit_dither_time <= 0.0:
		return
	if _hit_dither_material == null:
		_hit_dither_material = ShaderMaterial.new()
		_hit_dither_material.shader = HIT_DITHER_SHADER
	_hit_dither_material.set_shader_parameter("flash_color", hit_dither_color)
	_hit_dither_material.set_shader_parameter("brightness", hit_dither_brightness)
	_hit_dither_material.set_shader_parameter("pixel_size", hit_dither_pixel_size)
	_set_hit_dither_overlay(_hit_dither_material)
	if _hit_dither_tween != null and _hit_dither_tween.is_valid():
		_hit_dither_tween.kill()
	_set_hit_dither_coverage(hit_dither_start)
	_hit_dither_tween = create_tween()
	_hit_dither_tween.tween_method(_set_hit_dither_coverage, hit_dither_start, 0.0, hit_dither_time)
	_hit_dither_tween.tween_callback(_set_hit_dither_overlay.bind(null))

func _is_hit_dither_flashing() -> bool:
	return _hit_dither_tween != null and _hit_dither_tween.is_valid() and _hit_dither_tween.is_running()

func _set_hit_dither_coverage(coverage: float) -> void:
	_hit_dither_material.set_shader_parameter("coverage", coverage)

## Pone (o saca, con null) el overlay en las mallas del cuerpo y del ragdoll. Solo pisa overlays
## vacios o el propio: si una malla trae otro overlay de escena, se respeta.
func _set_hit_dither_overlay(material: ShaderMaterial) -> void:
	for mesh_root: Node in [visual, ragdoll_body]:
		if mesh_root == null:
			continue
		for mesh in mesh_root.find_children("*", "MeshInstance3D", true):
			var mesh_instance := mesh as MeshInstance3D
			if mesh_instance.material_overlay == null \
					or mesh_instance.material_overlay == _hit_dither_material:
				mesh_instance.material_overlay = material

func _is_hit_flashing() -> bool:
	return _hit_flash_active and not _dead and _is_active

func _end_hit_flash() -> void:
	_hit_flash_active = false
	_refresh_visual_state()

func _apply_stun_knockback() -> void:
	var direction := Vector3(_last_hit_direction.x, 0.0, _last_hit_direction.z)
	if direction.length_squared() < 0.0001:
		direction = Vector3.FORWARD
	var vertical := velocity.y if is_airborne() else 0.0
	velocity = direction.normalized() * stun_knockback_speed
	velocity.y = vertical

func _tick_stun_knockback(delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(Vector3.ZERO, stun_knockback_decay * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

## Golpe recibido: el enemigo se encoge de golpe y se inclina hacia atras. El squash rebota
## hasta su escala normal a lo largo del stun; la inclinacion entra con su propio tween.
## Cada golpe reinicia ambos, asi un combo se siente como una sucesion de impactos.
## El squash escala el pivote `Visual`, cuyo origen esta en los pies: se hunde contra el piso.
func _play_stun_reaction(duration: float) -> void:
	if visual == null:
		return
	# Acostado (stun aereo) gira al angulo pleno sobre la MITAD del modelo; en el piso, la
	# inclinacion corta de siempre sobre los pies (pivot cero).
	if _lying:
		_rotate_visual_to(_tilt_quaternion(lie_angle), _lie_pivot(), stun_tilt_time)
	else:
		_rotate_visual_to(_tilt_quaternion(stun_tilt_angle), Vector3.ZERO, stun_tilt_time)
	_play_squash(duration)

## El rebote arranca con el golpe y termina mucho antes que el stun: encoge en
## `stun_squash_in_time` y ya recupero su tamaño en `stun_squash_out_time`; el resto del stun
## se queda grande. Tween propio, para correr en paralelo con la inclinacion sin atarse a su
## ritmo. Un stun mas corto que el gesto lo recorta en vez de dejarlo encogido.
func _play_squash(duration: float) -> void:
	if _squash_tween != null:
		_squash_tween.kill()
	var total := maxf(0.01, duration)
	var in_time := minf(stun_squash_in_time, total)
	var out_time := maxf(0.01, minf(stun_squash_out_time, total) - in_time)
	_squash_tween = create_tween()
	_squash_tween.tween_property(visual, "scale", Vector3.ONE * stun_squash_scale, maxf(0.01, in_time))
	_squash_tween.tween_property(visual, "scale", Vector3.ONE, out_time)

func _reset_stun_reaction() -> void:
	if visual == null:
		return
	if _squash_tween != null:
		_squash_tween.kill()
	visual.scale = Vector3.ONE  # el rebote ya termino a mitad del stun
	# Si sigue acostado (juggle terminado pero aun cayendo) NO se endereza: espera el ragdoll.
	if _lying:
		_rotate_visual_to(_tilt_quaternion(lie_angle), _lie_pivot(), stun_tilt_time)
	else:
		_rotate_visual_to(Quaternion.IDENTITY, Vector3.ZERO, stun_tilt_time)

## Inclinacion del golpe: el cuerpo cae en la direccion en que el golpe lo aleja del atacante,
## pivotando desde los pies. Se expresa como Quaternion (eje + angulo), no como Euler.
##
## `_last_hit_direction` es global, pero `visual.quaternion` es local al enemigo, que gira con
## `look_at` para encarar a su objetivo. Sin pasar la direccion a espacio local, la inclinacion
## depende de hacia donde este mirando: de frente al jugador, el cuerpo cae hacia adelante.
func _tilt_quaternion(angle_deg: float) -> Quaternion:
	var direction := Vector3(_last_hit_direction.x, 0.0, _last_hit_direction.z)
	if direction.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	var basis_no_scale := global_transform.basis.orthonormalized()
	var local_dir := basis_no_scale.inverse() * direction.normalized()
	local_dir.y = 0.0
	if local_dir.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	var axis := Vector3.UP.cross(local_dir.normalized())
	if axis.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	return Quaternion(axis.normalized(), deg_to_rad(angle_deg))

## Igual que _tilt_quaternion pero en espacio MUNDO: para el `Ragdoll`, que es `top_level` y cuya
## rotacion NO la compensa ningun padre. Usa la direccion del golpe global directa (mismo eje que
## `_ragdoll_spin_axis`). Con la version local, el ragdoll se acostaba segun hacia donde miraba el
## enemigo al caer, no segun la direccion real del golpe. *(2026-07-15)*
func _tilt_quaternion_world(angle_deg: float) -> Quaternion:
	var direction := Vector3(_last_hit_direction.x, 0.0, _last_hit_direction.z)
	if direction.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	var axis := Vector3.UP.cross(direction.normalized())
	if axis.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	return Quaternion(axis.normalized(), deg_to_rad(angle_deg))

func _set_run_dust(active: bool) -> void:
	if run_dust != null and run_dust.emitting != active:
		run_dust.emitting = active

func _die() -> void:
	_dead = true
	if _bounce_hitbox != null:
		_bounce_hitbox.set_active(false)
	if _ragdolling:
		# Murio a mitad del ragdoll: apaga la fisica y devuelve el cuerpo a la vista para la
		# reaccion de muerte normal.
		_ragdolling = false
		if ragdoll_body != null:
			ragdoll_body.freeze = true
			ragdoll_body.visible = false
		if _body_shape != null:
			_body_shape.set_deferred("disabled", false)
		if visual != null:
			visual.visible = true
	_lying = false
	_set_run_dust(false)
	remove_from_group("enemy")  # los vivos ya no lo ven (targeting/provocación)
	collision_layer = 0
	collision_mask = 0
	# Diferido: _die suele correr dentro de una senal de fisica (el golpe que lo mata), donde el
	# motor bloquea cambiar monitoring/monitorable.
	if hurtbox != null:
		hurtbox.set_deferred("monitorable", false)
		hurtbox.set_deferred("monitoring", false)
	if ground_sense != null:
		ground_sense.set_deferred("monitoring", false)
		ground_sense.set_deferred("monitorable", false)
	_refresh_visual_state()
	if is_world_switch():
		_play_death_flash()
	await get_tree().create_timer(death_destroy_delay).timeout
	if is_instance_valid(self):
		queue_free()

func _refresh_visual_state() -> void:
	var color := normal_color
	var hit_flashing := _is_hit_flashing()
	if is_world_switch():
		# El enemigo de world switch no usa el rojo comun: anuncia el mundo al que manda.
		_announced_color = _world_switch_color()
		color = _announced_color
	if _dead:
		color = Color(0.2, 0.2, 0.2, 1.0)
	elif not _is_active:
		color = inactive_color
	elif hit_flashing:
		color = hit_flash_color
	elif is_armored():
		color = Color(0.6, 0.2, 0.9, 1.0)
	elif is_stunned():
		color = _stun_feedback_color
	elif _parry_window_open:
		color = parry_tuning.window_color
	var stunned := is_stunned() and not _dead and _is_active
	var telegraphing := _parry_window_open and not stunned and not hit_flashing and not is_armored() \
			and not _dead and _is_active
	# El de world switch late siempre que este vivo y entero: su emision queda prendida y la
	# energia la mueve _process. El stun sigue mandando (amarillo) mientras dura.
	var pulsing := is_world_switch() and not stunned and not _dead and _is_active
	if stun_light != null:
		stun_light.visible = stunned
		stun_light.light_color = _stun_feedback_color if stunned else Color.WHITE
		stun_light.light_energy = stun_light_energy if stunned else 0.0
		stun_light.omni_range = stun_light_range
	var mesh_roots: Array[Node] = []
	if visual != null:
		mesh_roots.append(visual)
	if ragdoll_body != null:
		mesh_roots.append(ragdoll_body)
	if mesh_roots.is_empty():
		mesh_roots.append(self)
	for mesh_root in mesh_roots:
		for mesh in mesh_root.find_children("*", "MeshInstance3D", true):
			var mesh_instance := mesh as MeshInstance3D
			var material := _own_material_for(mesh_instance)
			material.albedo_color = color
			material.emission_enabled = stunned or pulsing or hit_flashing or telegraphing
			if hit_flashing:
				material.emission = hit_flash_color
				material.emission_energy_multiplier = hit_flash_energy
			elif stunned:
				material.emission = color
				# Vulnerable por parry = celeste brilloso: mas emision que el stun amarillo comun.
				material.emission_energy_multiplier = parry_tuning.cyan_emission_energy \
						if _is_parry_vulnerable() else stun_emission_energy
			elif telegraphing:
				material.emission = parry_tuning.window_color
				material.emission_energy_multiplier = parry_tuning.window_emission_energy
			elif pulsing:
				material.emission = color

## Material exclusivo de ESTE enemigo. El de la escena es un SubResource compartido por todas
## las instancias: si se pinta directo, un solo stun tine a todo el roster. Se duplica una vez
## por mesh y se cachea; el original queda intacto como plantilla.
func _own_material_for(mesh_instance: MeshInstance3D) -> StandardMaterial3D:
	var cached: StandardMaterial3D = _own_materials.get(mesh_instance)
	if cached != null:
		return cached
	var scene_material := mesh_instance.get_surface_override_material(0) as StandardMaterial3D
	var material: StandardMaterial3D = scene_material.duplicate() if scene_material != null else StandardMaterial3D.new()
	mesh_instance.set_surface_override_material(0, material)
	_own_materials[mesh_instance] = material
	return material
