class_name GroundedEnemy extends EnemyBase
## GLUE del enemigo de suelo: Perception + GroundLocomotion + ataques hijos.

## Cambio el estado de IA. `reason` es la misma linea que queda en `ai_reason`. Lo escucha la
## escena de prueba de IA para el log de transiciones.
signal ai_decision_changed(old_state: int, new_state: int, reason: String)

enum AIState {
	IDLE,
	ROAM,
	ACTIVITY,
	ALERT,
	CHASE,
	GUARD,
	SEARCH,
	ATTACK_MELEE,
	ATTACK_RANGED,
	ATTACK_GROUP,
	EVADE,
	DEFEND,
	CALL_HELP,
	FLEE,
	HIDE,
	## Espaciado de combate: retrocede u orbita en su ring esperando ventana. Antes era EVADE; se
	## separo para que EVADE sea solo el esquive real (Tutupa, 2026-11-04). No tiene flag propio en
	## `allowed_state_flags`: lo habilita el flag de EVADE, como siempre.
	SPACING,
}

## Cono de trayectoria del telegraph: dot minimo entre la direccion del swing y la direccion
## hacia el enemigo. Generoso porque la mano orbita al player y el arco del swing es ancho.
const EVADE_TRAJECTORY_DOT := 0.25
## Tope del esquive saltando (salto + ataque + caida), por si algo lo deja colgado.
const EVADE_LEAP_TIMEOUT := 6.0

## Rutas del esquive saltando desde la cima (ver `_run_evade_leap`).
enum EvadeLeapRoute { ATTACK, AIRDASH_ATTACK, AIRDASH_FALL }

## Histeresis del ring: solo retrocede si esta por DEBAJO de esta fraccion del ring. Sin margen,
## el borde exacto lo deja temblando entre retroceder y orbitar frame a frame.
const RING_ENTER_MARGIN := 0.9
## Histeresis del limite de aviso de la zona: al volver, camina estos metros mas adentro del limite
## antes de soltar la vuelta. Sin esto, perseguir a alguien de afuera lo hace temblar en la linea.
const ZONE_RETURN_DEPTH := 1.5
## Al pisar la franja de aviso se da vuelta hacia el otro lado de su zona: el destino queda entre
## estas fracciones del camino que hay del centro al lado opuesto.
const ZONE_RETURN_FAR_MIN := 0.2
const ZONE_RETURN_FAR_MAX := 0.6
## Distancia al destino de la vuelta que ya cuenta como llegado, y tope de tiempo por si se traba.
const ZONE_RETURN_ARRIVE := 1.0
const ZONE_RETURN_TIMEOUT := 8.0
## Distancia a su lugar de la manada que ya cuenta como llegado.
const PACK_SLOT_TOLERANCE := 0.6
## Angulo aureo: reparte los lugares de la manada en espiral sin que dos caigan en la misma linea.
const PACK_GOLDEN_ANGLE := 2.39996
## Huida de la turba (ver `_mob_flee_point`): rumbos que prueba alrededor suyo, el dot maximo con la
## direccion al grande que todavia no cuenta como "ir hacia el", y cada cuanto rehace el destino.
const MOB_FLEE_DIRECTIONS := 8
const MOB_FLEE_TOWARD_DOT := 0.3
const MOB_FLEE_REPLAN := 0.5
## Metros que tiene que moverse la ultima posicion conocida para rehacer el plan de busqueda.
const SEARCH_REPLAN_DISTANCE := 1.5
## Grados por segundo al girar mirando alrededor en cada punto de busqueda.
const SEARCH_LOOK_TURN_SPEED := 160.0
## Segundos de mas, sobre lo que tardaria caminando, para llegar a cada punto de busqueda.
const SEARCH_LEG_SLACK := 2.0

const ALL_STATE_FLAGS := (
	(1 << AIState.IDLE)
	| (1 << AIState.ROAM)
	| (1 << AIState.ACTIVITY)
	| (1 << AIState.ALERT)
	| (1 << AIState.CHASE)
	| (1 << AIState.GUARD)
	| (1 << AIState.SEARCH)
	| (1 << AIState.ATTACK_MELEE)
	| (1 << AIState.ATTACK_RANGED)
	| (1 << AIState.ATTACK_GROUP)
	| (1 << AIState.EVADE)
	| (1 << AIState.DEFEND)
	| (1 << AIState.CALL_HELP)
	| (1 << AIState.FLEE)
	| (1 << AIState.HIDE)
)

@export_category("IA — objetivo")

@export_group("Estados habilitados")
## Que estados del enum puede producir ESTE enemigo. Un estado apagado no se elige nunca: sin
## EVADE no hay reposicionamiento ni esquive reactivo, sin CHASE no persigue. Es el knob de
## personalidad mas grueso que hay (ver obsidian/Gameplay/IA/Comportamientos).
@export_flags("IDLE", "ROAM", "ACTIVITY", "ALERT", "CHASE", "GUARD", "SEARCH", "ATTACK_MELEE", "ATTACK_RANGED", "ATTACK_GROUP", "EVADE", "DEFEND", "CALL_HELP", "FLEE", "HIDE") var allowed_state_flags := ALL_STATE_FLAGS

@export_group("Objetivo y memoria")
## Segundos que espera antes de retomar la persecucion despues de un world switch. Le da al
## player una ventana de reaccion al cambiar de mundo, en vez de reengancharlo en el mismo frame.
@export var chase_delay_after_world_switch := 1.0
## Un pasivo provocado conserva a su atacante en vez de olvidarlo cuando vence su memoria.
@export var passive_remembers_attackers := false
@export_subgroup("Score de target", "target_")
## Peso de la cercania en el score de target del ULTRA_AGGRESSIVE (el unico que retargetea).
@export var target_proximity_weight := 1.0
## Peso del compromiso: bonus que el target ACTUAL recibe solo por serlo. Es la histeresis, en
## unidades de cercania — 0.25 significa que para robarle el foco hay que estar un 25% mas cerca.
## En 0 vuelve el flip-flop: dos candidatos a distancia similar se turnan el target cada frame.
@export var target_commitment_weight := 0.25

@export_group("Huida por vida baja")
## Fraccion de vida por debajo de la cual tira el dado de huida. La tirada es UNICA por enemigo:
## si sale que no huye, no se vuelve a preguntar por mas dano que reciba despues.
@export_range(0.0, 1.0) var low_health_threshold := 0.30
## Probabilidad de huir al cruzar el umbral siendo PASIVO. El ULTRA_AGGRESSIVE nunca huye.
@export_range(0.0, 1.0) var passive_flee_chance := 0.50
## Probabilidad de huir al cruzar el umbral siendo REACTIVO.
@export_range(0.0, 1.0) var reactive_flee_chance := 0.25
## Probabilidad de huir al cruzar el umbral siendo AGRESIVO.
@export_range(0.0, 1.0) var aggressive_flee_chance := 0.05

@export_category("IA — combate")

@export_group("Espaciado")
## Ring del MELEE: fraccion de su `attack_range` a la que se mantiene mientras espera su ventana.
## Mayor a 1 = espera FUERA de su alcance y tiene que entrar para pegar, en vez de quedarse
## encima del jugador entre combo y combo. Bajarlo lo vuelve mas asfixiante.
##
## OJO al cruzarlo con las bandas de `MeleeAttack`: el enemigo pasa la espera parado en este
## ring, asi que el gesto que cubra esa distancia es el que sale siempre. Si una variante tapa
## el ring, el combo cercano deja de salir (lo vigila tests/test_enemy_attack_distance).
@export_range(0.5, 3.0) var melee_ring_fraction := 1.5
## Ring del RANGED: fraccion de su `attack_range` a la que orbita. Menor a 1 para quedar dentro
## de su alcance y poder disparar sin re-acercarse.
@export_range(0.1, 1.0) var ranged_ring_fraction := 0.75
## Fraccion del `attack_range` hasta la que AVANZA cuando decide pegar: entra un poco adentro
## del filo para no quedar al borde exacto y whiffear por un centimetro.
@export_range(0.1, 1.0) var strike_distance_fraction := 0.8

@export_group("Cadencia")
## Pausa entre combos (segundos, minimo): al terminar un ataque el enemigo rodea al target
## en vez de re-atacar apenas el cooldown del arma lo deja. Con min y max en 0 ataca apenas puede.
@export var attack_pause_min := 0.8
## Pausa entre combos (segundos, maximo); la pausa real se sortea entre min y max por combo.
@export var attack_pause_max := 1.6
## Anticipo visual del primer ataque de cada encuentro REACTIVE. El ataque entra en su pose
## inicial y la sostiene antes de avanzar hacia el impacto.
@export_range(0.0, 3.0, 0.05) var reactive_opening_attack_windup := 0.7

@export_group("Leer al Player")
## Castiga la recuperacion: si el Player acaba de cerrar un gesto, el enemigo corta su pausa entre
## combos y ataca ya (igual necesita su banda, su cooldown y el turno del director).
@export var punish_recovery := true
## Segundos despues de que el Player cierra un gesto en los que cuenta como "recuperandose".
@export_range(0.0, 2.0, 0.05, "suffix:s") var punish_window := 0.4
## No se mete en un combo ajeno: mientras su target (Player o enemigo) sigue en su gesto no entra a
## pegarle. Le tira un proyectil si tiene, o espera afuera de `evade_range` a que termine, y ahi
## castiga. Apagado, puede entrar a mitad del combo como antes.
@export var wait_out_combos := true
## Segundos que sostiene el castigo una vez que vio la apertura: le alcanzan para entrar desde
## afuera (esperando el combo) aunque `punish_window` se cierre en el camino.
@export_range(0.0, 3.0, 0.05, "suffix:s") var punish_commit_time := 1.0
## Se adapta al ritmo del Player: contra uno que spamea espera mas entre combos (y castiga),
## contra uno pasivo toma la iniciativa. Apagado, la pausa es la de siempre.
@export var adapt_to_player_pace := true

@export_group("Contraataque con armadura", "armor_counter_")
## Si le pegan y la armadura aguanta el golpe sin stun (la de golpes, `armored`, o la de locura),
## devuelve el golpe por instinto: corta la pausa entre combos, no espera a que termine el combo
## ajeno y no pide turno al director. Pedido de Tutupa 2026-10-28.
@export var armor_counter_enabled := true
## Segundos despues del golpe aguantado en los que sigue queriendo devolverlo (le alcanza para
## entrar en banda si el golpe lo empujo).
@export_range(0.0, 2.0, 0.05, "suffix:s") var armor_counter_window := 0.6
## Segundos hacia atras en los que mide el ritmo del Player (ataques que le vio tirar).
@export_range(0.5, 10.0, 0.5, "suffix:s") var pace_window := 3.0
## Ataques por segundo desde los que el Player cuenta como spameando: ahi la pausa llega a
## `pace_patient_scale`. Entre 0 y esto, la escala va lineal desde `pace_initiative_scale`.
@export_range(0.1, 5.0, 0.1) var pace_spam_rate := 1.5
## Multiplicador de la pausa entre combos contra un Player que spamea. Mayor = mas paciente.
@export_range(0.1, 4.0, 0.05) var pace_patient_scale := 1.6
## Multiplicador de la pausa contra un Player que no ataca. Menor = mas iniciativa.
@export_range(0.0, 2.0, 0.05) var pace_initiative_scale := 0.4

@export_group("Turnos de ataque")
## Pide turno al AttackDirector antes de comprometerse a atacar: con varios enemigos contra el
## mismo target solo entran los que tienen token y el resto orbita mas abierto esperando. Apagado,
## este enemigo ataca por su cuenta como un lobo solitario (cuantos tokens hay y el ritmo viven en
## data/attack_director_tuning.tres).
@export var uses_attack_director := true

@export_group("Compromiso del combo", "combo_")
## Grados por segundo que puede corregir su orientacion ENTRE golpes del combo. El giro libre
## solo existe antes de comprometer el ataque; adentro del combo esto es todo lo que tiene.
@export var combo_turn_speed := 120.0
## Grados por segundo DURANTE el swing activo. Cerca de 0 = el golpe sale hacia donde apunto
## al lanzarlo y ya no te persigue; subirlo lo vuelve un misil teledirigido.
@export var combo_swing_turn_speed := 20.0

@export_group("Esquive reactivo", "evade_")
## Prendido (y con EVADE en `allowed_state_flags`) esquiva los golpes que ve venir, con la chance de
## `evade_chance`. Apagado no esquiva nunca, pero conserva el resto de EVADE (el reposicionamiento).
## Lo prende y apaga el HUD de la Escena Prueba Enemigos. Ver `_on_attack_telegraphed`.
@export var evade_reactive := true
## Chance de esquivar cada golpe que ve venir (antes era siempre). El que no esquiva se lo come. La
## locura la baja mas (`madness_evade_loss`).
@export_range(0.0, 1.0, 0.01) var evade_chance := 0.7
## Fraccion del esquive con i-frames, desde que arranca (tras `evade_reaction_time`): ningun golpe
## ni proyectil lo toca mientras dura (`is_invulnerable`). 0 = sin i-frames (moverse fuera de la
## trayectoria y nada mas). En el esquive saltando cuenta la misma cantidad de segundos desde el
## salto. Tutupa (2026-11-04): veloz 0.75, intermedia 0.4, fuerte 0.25.
@export_range(0.0, 1.0, 0.01) var evade_iframe_fraction := 0.0
## Puntos de armadura de locura con locura total (ver `_madness_points_left`): con locura 0.5, la
## mitad. Cuerdo, 0. Cada golpe le quita los puntos de quien pega. Tutupa (2026-11-04): veloz 2,
## intermedia 3, fuerte 4.
@export_range(0.0, 10.0, 0.25) var madness_armor_points := 3.0
## Segundos sin que le peguen tras los que la armadura de locura se recarga entera. Tutupa
## (2026-11-04): veloz 4, intermedia 5, fuerte 7.
@export_range(0.0, 15.0, 0.1, "suffix:s") var madness_armor_reset := 4.0
## Fraccion del esquive que pierde con locura total. Tutupa (2026-11-04): intermedia y fuerte 0.5;
## la veloz loca esquiva 50 % (0.33 sobre su 75 %).
@export_range(0.0, 1.0, 0.01) var madness_evade_loss := 0.5
## Segundos entre el telegraph y el inicio del esquive: retraso humano simulado. Los swings
## procedurales tardan en llegar, asi que la ventana es real sin tocar el feel del player.
@export var evade_reaction_time := 0.2
## Metros que recorre el salto de esquive. Es EL knob de "no se despega lo suficiente": subilo
## hasta que el enemigo salga del arco del arma. La velocidad sale sola (distancia / duracion),
## asi que tocar esto no obliga a recalcular nada. Es distancia deseada: si choca con geometria
## o con otro enemigo, recorre menos.
@export var evade_distance := 3.0
## Segundos que dura el salto. Con la misma distancia, mas corto = mas explosivo (mas rapido).
@export var evade_duration := 0.45
## Distancia maxima (m) al origen del telegraph para considerarse amenazado por el golpe.
@export var evade_range := 3.5

@export_group("Defensa", "defend_")
## Con DEFEND en `allowed_state_flags`, ante un golpe que lo amenaza (el mismo telegraph que el
## esquive) se planta y bloquea en vez de esquivar si: no puede esquivar (`evade_reactive` apagado o
## sin EVADE), o sale el dado de esta chance. El dado crece con el ritmo del Player: 0 si no ataca,
## esto contra uno que spamea (`pace_spam_rate`). En 0, solo bloquea cuando no puede esquivar.
@export_range(0.0, 1.0, 0.05) var defend_spam_chance := 0.5
## Segundos que sostiene la guardia desde que la levanta (tras `evade_reaction_time`). Cada golpe
## nuevo que le tiran mientras bloquea la extiende.
@export_range(0.1, 3.0, 0.05, "suffix:s") var defend_duration := 0.6
## Fraccion del dano que entra con la guardia arriba y el golpe de frente. 0 = bloqueo total.
@export_range(0.0, 1.0, 0.05) var defend_damage_scale := 0.25
## Fraccion del poise que come el golpe bloqueado. Bajo = aguanta mas antes de que le rompan la
## guardia; con suficiente poise igual se quiebra y entra al stun normal.
@export_range(0.0, 1.0, 0.05) var defend_poise_scale := 0.5
## Cono del bloqueo: dot minimo entre su frente y la direccion al atacante. 0 = cubre 180°;
## un golpe por la espalda o el costado entra entero.
@export_range(-1.0, 1.0, 0.05) var defend_front_dot := 0.3

@export_group("Busqueda", "search_")
## Puntos que revisa alrededor de donde lo perdio, despues de llegar ahi. 0 = solo va al ultimo
## punto, mira y se rinde.
@export_range(0, 8) var search_points := 3
## Metros alrededor de la ultima posicion conocida donde caen los puntos de busqueda.
@export var search_radius := 4.0
## Segundos que se queda mirando alrededor en cada punto (sorteado entre min y max).
@export_range(0.0, 5.0, 0.1, "suffix:s") var search_pause_min := 0.6
@export_range(0.0, 5.0, 0.1, "suffix:s") var search_pause_max := 1.4

@export_group("Esquive saltando", "evade_leap_")
## Probabilidad de que un esquive sea el SALTO (el counter, ver `_run_evade_leap`) en vez del de
## siempre hacia atras. 0 = nunca salta.
@export_range(0.0, 1.0, 0.05) var evade_leap_chance := 0.0
## Metros que sube el salto hasta la cima del arco. La velocidad vertical sale sola de esto y de
## `airborne_gravity`, asi la altura no depende de recalcular nada.
@export var evade_leap_height := 5.0
## Velocidad horizontal del salto, alejandose del Player, en m/s.
@export var evade_leap_back_speed := 5.0
## Pausa quieto en el aire antes de atacar (en la cima, o tras frenar el empujon).
@export_range(0.0, 2.0, 0.05, "suffix:s") var evade_leap_hang := 0.15
## Peso de la ruta A desde la cima: se frena y ataca.
@export_range(0.0, 10.0, 0.1) var evade_leap_attack_weight := 1.0
## Peso de la ruta B: empujon aereo, se frena y ataca.
@export_range(0.0, 10.0, 0.1) var evade_leap_airdash_attack_weight := 1.0
## Peso de la ruta C: empujon aereo y se deja caer, sin atacar.
@export_range(0.0, 10.0, 0.1) var evade_leap_airdash_fall_weight := 1.0
## Empujon aereo como el del Player: un impulso (no un recorrido) a esta velocidad en m/s, despues
## mandan la gravedad y el momentum. El del Player es el 90 % del wall jump pleno: |(24, 15)| * 0.9.
@export var evade_leap_airdash_speed := 25.5
## Grados del empujon sobre el horizonte. 0 = plano (el del Player sube a 30, `airdash_push_angle`).
@export_range(0.0, 90.0, 1.0) var evade_leap_airdash_angle := 30.0
## Hacia donde sale el empujon, en grados desde "atras" (lejos del Player), a la izquierda o a la
## derecha al azar. 90 = de costado puro; 0 = recto atras; 45 = diagonal atras.
@export_range(0.0, 180.0, 1.0) var evade_leap_airdash_yaw := 90.0
## Variacion al azar sobre `evade_leap_airdash_yaw`, en grados para cada lado. 0 = siempre igual.
@export_range(0.0, 90.0, 1.0) var evade_leap_airdash_spread := 0.0
## Segundos que vuela empujado. En la ruta B despues se frena en seco para atacar.
@export_range(0.05, 2.0, 0.05, "suffix:s") var evade_leap_airdash_time := 0.25
## Probabilidad de que el ataque aereo sea el proyectil (su primer `RangedAttack`); el resto es el
## dash de `evade_leap_dash_option`. Si falta uno de los dos, sale el otro.
@export_range(0.0, 1.0, 0.05) var evade_leap_projectile_chance := 0.5
## Opcion melee del dash aereo: su lunge aereo y su `lunge_air_sequence` (la corre su MeleeAttack).
@export var evade_leap_dash_option: EnemyMeleeAttackOption
## Carga del proyectil en el aire, en segundos (el aro se ve arriba).
@export_range(0.0, 2.0, 0.05, "suffix:s") var evade_leap_projectile_windup := 0.3

var ai_state := AIState.IDLE
## Por que esta en `ai_state`, en una linea humana ("ve al target a 6 m: persigue"). Se reescribe
## cada tick con la decision vigente; solo es lectura de debug, nadie decide con esto.
var ai_reason := ""
## Hoja del arbol de LimboAI que produjo la decision de este tick (ej. "engage_target").
var ai_active_task := ""
## Lider al que sigue sin target (ecosistema de niveles): va en manada con el, en su lugar
## `pack_slot` (ver `_process_pack`). Lo asigna EcosystemPopulation; null = anda por su cuenta.
var ai_leader: Node3D
## Lugar en la manada (0, 1, 2...), cada uno a una distancia y angulo fijos del lider.
var pack_slot := 0
## Metros entre lugares de la manada y distancia desde la que corre para alcanzarla. Los copia
## EcosystemPopulation de EcologyTuning.
var pack_spacing := 2.0
var pack_catchup_distance := 6.0
## Lider de su manada (lo marca EcosystemPopulation). No se mete en la pelea de los suyos: la mira
## desde `leader_watch_distance` (ver `_process_watch_fight`). Si lo atacan a el, se defiende.
var is_pack_leader := false
## Pelea que mira sin meterse (INF = ninguna): la de su manada si es lider, o la de los de mas
## nivel de su zona (jerarquia, ver EcosystemPopulation._assign_watched_fights). Si lo atacan a el,
## se defiende.
var watched_fight := Vector3.INF
var leader_watch_distance := 7.0
## Turba (ver EcosystemPopulation._assign_mobs): el grande de su zona contra el que va con los locos
## de su nivel, o del que huye porque murio el mas valiente. Huye mientras lo tenga a menos de
## `mob_flee_distance`. Los pone la poblacion; null = sin turba.
var mob_target: Node3D
var mob_flee_from: Node3D
var mob_flee_distance := 12.0
## Zona de la que un nivel 1-3 no sale nunca (ver `_keep_inside_zone`). Null = sin zona.
var ai_zone: EcosystemZone
## Metros que queda adentro del borde de `ai_zone` cuando lo empujan contra el.
var zone_margin := 0.5
## Limite de aviso, metros adentro del borde: al entrar a esa franja vuelve hasta pasarlo de nuevo
## (ver `limbo_return_to_zone`). 0 = sin aviso, solo el borde duro.
var zone_return_margin := 0.0
## Ultimo enemigo que le pego. Lo lee EcosystemPopulation al morir (el loco que mato al cuerdo).
var last_attacker: EnemyBase
## Mas loco, mas armadura y menos esquive (ver `_madness`). Los copia EcosystemPopulation de
## EcologyTuning al hacerlo nacer; sin poblacion quedan en 0 y no cambian nada.
var madness_damage_armor := 0.0
## Chance de esquivar con locura total segun su nivel (`CapsuleLevelStats.madness_evade_chance`). La
## pone EcosystemPopulation.spawn. Negativo = sin tabla: `evade_chance` baja con `madness_evade_loss`.
var madness_evade_chance := -1.0
var blackboard := EnemyAIBlackboard.new()

var _player: Player
var _attacks: Array[Node] = []
var _base_hostility := Hostility.AGGRESSIVE
var _forced_target: Node3D
var _current_target: Node3D
var _can_chase_at := 0.0
var _passive_provoked_until := -999.0
var _low_health_checked := false
var _flee_requested := false
var _hide_unlocked := false
var _limbo_ready := false
## La pausa entre combos se guarda como inicio + base sorteada, no como instante fijo: la escala del
## ritmo del Player (`_pace_scale`) se aplica en vivo mientras corre.
var _attack_pause_from := -999.0
var _attack_pause_base := 0.0
var _player_combat: PlayerCombat
var _player_read := PlayerRead.new()
## Lectura del enemigo que tiene de target, la misma que la del Player. Se rehace al cambiar de
## target: lo que sabia del anterior no vale para el nuevo.
var _foe_read := PlayerRead.new()
var _foe_read_target: GroundedEnemy
var _returning_to_zone := false
## A donde va al darse vuelta, y hasta cuando como mucho (ver `_update_zone_return`).
var _zone_return_point := Vector3.ZERO
var _zone_return_until := 0.0
## Destino de la huida de la turba y cuando se rehace (ver `_mob_flee_point`).
var _mob_flee_target := Vector3.ZERO
var _mob_flee_replan_at := -1.0
## Plan de busqueda: el ultimo punto conocido y los de alrededor, en orden. Se rehace si lo vuelve
## a ver o si la ultima posicion conocida cambia.
var _search_plan: Array[Vector3] = []
var _search_origin := Vector3.INF
var _search_index := 0
var _search_pause_until := -1.0
## Tope para llegar al punto actual: uno que no alcanza (detras de un muro) se saltea.
var _search_leg_until := -1.0
## Armadura de locura (ver `_madness_points_left`): puntos gastados y cuando fue el ultimo golpe.
var _madness_points_spent := 0.0
var _madness_last_hit := -999.0
var _search_look := Vector3.FORWARD
## Ultimo target que tuvo. Si muere, lo olvida (ver `_forget_dead_target`).
var _last_target_id := 0
var _was_attacking := false
var _reactive_opening_attack_pending := false
var _reactive_opening_attack_target: Node3D
var _evade_starts_at := INF
var _evade_ends_at := -999.0
var _evade_from := Vector3.ZERO
var _evade_iframe_starts_at := INF
var _evade_iframe_ends_at := -999.0
var _evade_leap_id := 0
var _defend_starts_at := INF
var _defend_ends_at := -999.0
## Frame de fisica del ultimo golpe bloqueado: el dano (Hurtbox) y el poise (try_apply_stun) llegan
## en el mismo frame que `on_hurtbox_hit`, que es donde se decide si el golpe vino de frente.
var _blocked_hit_frame := -1
var _holds_attack_token := false
## Castigo comprometido (ver `_can_punish`): contra quien y hasta cuando.
var _punish_target_id := 0
var _punish_commit_until := -999.0
# Contraataque con armadura: a quien le devuelve el golpe y hasta cuando.
var _armor_counter_target_id := 0
var _armor_counter_until := -999.0
# Frame en que la armadura de locura se comio un golpe (try_apply_stun corre dentro del hit).
var _madness_absorbed_frame := -1

@onready var perception: Perception = get_node_or_null("Perception") as Perception
@onready var locomotion: GroundLocomotion = get_node_or_null("GroundLocomotion") as GroundLocomotion
## Opcional: sin el, el enemigo usa todos sus ataques (comportamiento historico).
@onready var attack_loadout: AttackLoadout = get_node_or_null("AttackLoadout") as AttackLoadout
@onready var _bt_player: Node = get_node_or_null("BTPlayer")

func _ready() -> void:
	super._ready()
	_base_hostility = hostility
	_player = get_tree().get_first_node_in_group("player") as Player
	if perception != null:
		perception.setup(self)
	if locomotion != null:
		locomotion.setup(self, func() -> bool: return is_airborne() or is_stunned() or is_ragdolling())
	if health != null and not health.damaged.is_connected(_on_damaged):
		health.damaged.connect(_on_damaged)
	# El token se suelta tambien por las salidas que NO pasan por la cadencia: stun (a veces sigue en
	# ragdoll, donde tick_base corta antes), muerte y salir del arbol.
	stun_started.connect(_release_attack_token.unbind(1))
	stun_started.connect(_cancel_reaction_on_stun.unbind(1))
	if health != null:
		health.died.connect(_release_attack_token)
	tree_exiting.connect(_release_attack_token)
	_collect_attacks()
	_connect_player_telegraph()
	_setup_limbo_backend()

func _physics_process(delta: float) -> void:
	if not tick_base(delta):
		return
	if locomotion == null or perception == null:
		return
	locomotion.run_jump_physics(delta)
	_update_passive_memory()
	var effective_hostility := _effective_hostility()
	_forget_dead_target()
	perception.tick(_acquire_target(), effective_hostility, World.now() >= _can_chase_at)
	# El que huye de la turba no sale a buscar al que acaba de perder.
	if _fleeing_mob() and perception.is_searching():
		perception.end_search()
	if perception.target != null:
		_last_target_id = perception.target.get_instance_id()
	if perception.can_see_target:
		_search_plan.clear()
	_update_reactive_opening_attack(effective_hostility)
	_player_read.tick(_player_combat, punish_window)
	_read_foe()
	_update_zone_return()
	_sync_blackboard()
	_update_attack_cadence()
	_tick_limbo(delta)
	_keep_inside_zone()

## Reactivos anuncian solo su primer ataque por encuentro. Al perder el target, el siguiente
## encuentro vuelve a tener el mismo anticipo; los ataques posteriores usan la cadencia normal.
func _update_reactive_opening_attack(effective_hostility: int) -> void:
	if effective_hostility != Hostility.REACTIVE:
		_reactive_opening_attack_pending = false
		_reactive_opening_attack_target = null
		return
	var target := perception.target
	if target == null:
		_reactive_opening_attack_pending = true
		_reactive_opening_attack_target = null
		return
	if target != _reactive_opening_attack_target:
		_reactive_opening_attack_target = target
		_reactive_opening_attack_pending = true

func face_current_target() -> void:
	if locomotion == null:
		return
	var target := perception.target if perception != null else _player
	if target != null:
		locomotion.face_target(target.global_position)

## Encarar con el ataque ya comprometido: el giro deja de ser libre. Entre golpes puede corregir
## a `combo_turn_speed`; durante el swing, solo a `combo_swing_turn_speed`. Asi el combo apunta a
## donde estabas cuando lo lanzo, y esquivarlo de costado sirve.
func face_target_committed(delta: float) -> void:
	if locomotion == null:
		return
	var target := perception.target if perception != null else _player
	if target == null:
		return
	var turn_speed := combo_swing_turn_speed if _any_swinging() else combo_turn_speed
	locomotion.face_target_clamped(target.global_position, turn_speed, delta)

## True mientras alguna hoja esta barriendo (no entre golpe y golpe del combo). Solo el melee
## tiene fases de swing: preguntarle `is_in_swing` a un RangedAttack devuelve null, no false.
func _any_swinging() -> bool:
	for attack in _attacks:
		var melee := attack as MeleeAttack
		if melee != null and melee.is_in_swing:
			return true
	return false

func search_last_known(delta: float) -> void:
	if perception != null and locomotion != null:
		blackboard.search_at(perception.last_known_position)
		locomotion.execute_intent(blackboard, delta)

func execute_ai_intent(delta: float) -> void:
	if locomotion != null:
		locomotion.execute_intent(blackboard, delta)

## Verbos del avance de ataque. `MeleeAttack` los pide por duck typing a su DUENO (no conoce a
## GroundLocomotion), asi que el glue los expone y los delega hacia abajo: sin ellos el gesto
## declarado con `lunge_max_distance` hacia el windup entero y despues pegaba en el aire.
func begin_attack_lunge(target_position: Vector3, max_distance: float, stop_distance: float,
		duration: float, pass_distance := -1.0) -> void:
	if locomotion != null:
		locomotion.begin_attack_lunge(target_position, max_distance, stop_distance, duration,
				pass_distance)

## El lunge en curso sigue a `target` en vuelo (ver `GroundLocomotion.track_attack_lunge`).
func track_attack_lunge(target: Node3D, turn_rate_degrees: float, stop_distance: float) -> void:
	if locomotion != null:
		locomotion.track_attack_lunge(target, turn_rate_degrees, stop_distance)

## Recorrido del ATACANTE (`player_travel` de su AttackMovementProfile, ver AttackMovement): el
## enemigo se mueve a si mismo mientras pega, por ejemplo SUBE con el lanzador y queda sostenido por
## el Floater (`float_duration`) para seguir al Player en el aire. Despega como `request_mover`, pero
## sin su gate de poise: aca nadie lo golpeo, se lanza el solo. Los perfiles `only_floater` se
## ignoran (es lo que traen los combos de siempre y hoy no hacen nada). Quien lo llama es una rutina
## ya en curso, asi que sigue corriendo en el aire. Al acabar el Floater cae y aterriza como
## cualquier enemigo aereo.
func request_attack_mover(settings: MoverSettings) -> void:
	if settings == null or settings.only_floater or is_airborne():
		return
	_start_own_mover(settings)

## Arranca un recorrido propio desde el piso o ya en el aire (encadena con el anterior: el lunge
## aereo y los tramos del esquive saltando). Un recorrido nuevo pisa el Floater del anterior.
func _start_own_mover(settings: MoverSettings) -> void:
	if not can_receive_hit() or is_stunned() or _ragdolling:
		return
	cancel_attack_lunge()
	_begin_airborne()
	_air_gravity = airborne_gravity
	velocity = Vector3.ZERO
	_airborne_until = World.now()
	_cancel_air_hold()
	mover.start_mover(settings)

## Lunge AEREO (`EnemyMeleeAttackOption.lunge_air_enabled`): mismo compromiso que
## `begin_attack_lunge` —direccion y distancia se fijan una sola vez contra donde estaba el objetivo—
## pero en 3D, asi que alcanza a un objetivo que salto. Lo ejecuta el Mover del propio enemigo (como
## la subida de `request_attack_mover`) y al llegar lo deja colgado `hang` segundos para seguir
## pegando a esa altura. Sale tambien desde el aire (el dash del esquive saltando). Devuelve false
## si no salio (muy cerca, stuneado): quien lo pide sigue con el ataque de piso.
func begin_air_attack_lunge(target_position: Vector3, max_distance: float, stop_distance: float,
		duration: float, hang: float) -> bool:
	if max_distance <= 0.0 or duration <= 0.0:
		return false
	var offset := target_position - global_position
	var travel := minf(max_distance, maxf(0.0, offset.length() - stop_distance))
	if travel <= 0.0:
		return false
	var settings := MoverSettings.new()
	settings.aimed_direction = offset.normalized()
	settings.distance = travel
	settings.speed = travel / duration
	settings.stop_on = MoverSettings.STOP_ON_DISTANCE | MoverSettings.STOP_ON_WALL
	settings.float_duration = hang
	if locomotion != null:
		locomotion.face_target(target_position)
	_start_own_mover(settings)
	return mover.is_moving()

func cancel_attack_lunge() -> void:
	if locomotion != null:
		locomotion.cancel_attack_lunge()

func limbo_has_target() -> bool:
	return blackboard.perception_target != null

func limbo_can_see_target() -> bool:
	return blackboard.perception_can_see_target

func limbo_is_searching() -> bool:
	return blackboard.perception_is_searching

func limbo_is_alerted() -> bool:
	return blackboard.perception_is_alerted

func limbo_is_attacking() -> bool:
	return _any_attacking()

func limbo_keep_attack_state(delta: float) -> bool:
	if not _any_attacking():
		return false
	ai_active_task = "keep_attack_state"
	_change_state(_active_attack_state(), "en pleno ataque (%s): sostiene el gesto" % _active_attack_name())
	# Mientras el lunge tiene autoridad no se reorienta: su direccion se comprometio al terminar la
	# carga y `tick_attack_lunge` ya encara hacia ella. La correccion que evita es chica
	# (combo_swing_turn_speed por lunge_duration, hoy ~7°), pero apunta al lado contrario.
	if locomotion != null and locomotion.tick_attack_lunge(delta):
		return true
	face_target_committed(delta)
	return true

func limbo_should_flee() -> bool:
	return _should_flee(blackboard.perception_target, _effective_hostility())

func limbo_can_hide() -> bool:
	return _state_allowed(AIState.HIDE) and _hide_unlocked and not blackboard.perception_can_see_target

func limbo_face_target() -> bool:
	var target := blackboard.perception_target
	if target == null:
		return false
	ai_active_task = "face_target"
	_explain("acaba de ver al target: lo encara antes de reaccionar")
	blackboard.face(target.global_position)
	execute_ai_intent(get_physics_process_delta_time())
	return true

func limbo_stop_moving(delta: float) -> bool:
	ai_active_task = "stop_moving"
	_change_state(_fallback_state(AIState.HIDE), "huyo y perdio de vista al target: se esconde")
	blackboard.hold()
	execute_ai_intent(delta)
	return true

func limbo_flee_from_target(delta: float) -> bool:
	var target := blackboard.perception_target
	if target == null:
		return false
	ai_active_task = "flee_from_target"
	_change_state(_fallback_state(AIState.FLEE), "vida baja y salio el dado de huida: huye")
	blackboard.flee_from(target.global_position)
	execute_ai_intent(delta)
	return true

func limbo_no_target_by_hostility(delta: float) -> bool:
	ai_active_task = "no_target_by_hostility"
	_process_no_target(delta, _effective_hostility())
	return true

func limbo_in_attack_range() -> bool:
	var radius := _engage_radius()
	return radius > 0.0 and perception != null and perception.within(radius)

func limbo_engage_target(delta: float) -> bool:
	var target := blackboard.perception_target
	if target == null:
		return false
	ai_active_task = "engage_target"
	_process_engage(delta, target, _max_attack_range())
	return true

func limbo_evade_window(delta: float) -> bool:
	if not _evade_window_active():
		return false
	ai_active_task = "evade_window"
	_change_state(AIState.EVADE, "le tiraron un golpe de frente y lo vio venir: esquiva")
	blackboard.evade_from(_evade_from, _evade_speed())
	execute_ai_intent(delta)
	return true

func limbo_defend_window(delta: float) -> bool:
	if not _defend_window_active():
		return false
	ai_active_task = "defend_window"
	_change_state(AIState.DEFEND, "le tiran golpes y bloquea (%.1f s de guardia)"
			% (_defend_ends_at - World.now()))
	var target := blackboard.perception_target
	if target != null:
		blackboard.face(target.global_position)
	else:
		blackboard.hold()
	execute_ai_intent(delta)
	return true

## Entro a la franja de aviso de su zona: deja target y roam, se da vuelta y camina hacia el otro
## lado de la zona (`_zone_return_point`). Va despues del ataque, la huida, el esquive y la guardia:
## no corta un gesto.
func limbo_return_to_zone(delta: float) -> bool:
	if not _returning_to_zone:
		return false
	ai_active_task = "return_to_zone"
	_change_state(_fallback_state(AIState.ROAM),
			"entro a la franja de aviso de la zona %s: se da vuelta y va al otro lado" % ai_zone.zone_id)
	blackboard.move_to(_zone_return_point, EnemyAIBlackboard.SpeedProfile.CHASE)
	execute_ai_intent(delta)
	return true

## Guardia arriba: entre que la levanta (tras el retraso humano) y que se le vence.
func is_defending() -> bool:
	return _defend_window_active()

func _defend_window_active() -> bool:
	var now := World.now()
	return now >= _defend_starts_at and now < _defend_ends_at and not is_stunned() \
			and not _ragdolling

## Bloqueo real: con la guardia arriba, el golpe de frente come menos dano (`incoming_damage_multiplier`)
## y menos poise (`try_apply_stun`). Aca, que corre antes que los dos, se decide si vino de frente.
func on_hurtbox_hit(from: Node, damage: float, hit_direction: Vector3, stun: StunSettings) -> void:
	if from is EnemyBase:
		last_attacker = from as EnemyBase
		# Antes de que la base reaccione: asi el golpe de uno mas alto ya lo habilita a devolverlo.
		if creature != null and last_attacker.creature != null:
			creature.note_attacked_by(last_attacker.creature)
	var blocked := is_defending() and _comes_from_front(from, hit_direction)
	_blocked_hit_frame = Engine.get_physics_frames() if blocked else -1
	super.on_hurtbox_hit(from, damage, hit_direction, stun)
	if blocked and not is_stunned():
		_play_poise_chip_flash()
	_note_armor_counter(from)

## La armadura aguanto el golpe (sigue armado despues del hit, o la de locura se lo comio) y no
## quedo stuneado: abre la ventana para devolverselo al que le pego.
func _note_armor_counter(from: Node) -> void:
	if not armor_counter_enabled or not from is Node3D or is_dead() or is_stunned() or _ragdolling:
		return
	var absorbed_by_madness := _madness_absorbed_frame == Engine.get_physics_frames()
	if not is_armored() and not absorbed_by_madness:
		return
	_armor_counter_target_id = from.get_instance_id()
	_armor_counter_until = World.now() + armor_counter_window

## Ventana de contraataque abierta contra este target (ver `_note_armor_counter`).
func _armor_countering(target: Node3D) -> bool:
	return target != null and target.get_instance_id() == _armor_counter_target_id \
			and World.now() < _armor_counter_until and not is_stunned()

func incoming_damage_multiplier() -> float:
	var multiplier := super.incoming_damage_multiplier() * (1.0 - _madness() * madness_damage_armor)
	return multiplier * defend_damage_scale if _blocking_this_frame() else multiplier

func try_apply_stun(duration: float, poise_damage: float,
		feedback_color := Color.TRANSPARENT) -> bool:
	if _blocking_this_frame():
		poise_damage *= defend_poise_scale
	return super.try_apply_stun(duration, poise_damage, feedback_color)

## Primero gasta la armadura de nacimiento y despues la de locura. Un golpe con
## `StunSettings.breaks_madness_armor` stunea igual, pero le cobra sus puntos una vez.
func _armor_absorbs(poise_damage: float) -> bool:
	var had_birth_armor := is_armored()
	if super._armor_absorbs(poise_damage):
		return true
	if poise_damage <= 0.0:
		return false
	var left := _madness_points_left()
	# Cualquier golpe atrasa la recarga, tambien los que entran ya stuneado.
	_madness_last_hit = World.now()
	if had_birth_armor or is_stunned() or _ragdolling or left <= 0.0:
		return false
	_madness_points_spent += _incoming_armor_points
	if _armor_piercing_hit:
		return false
	_madness_absorbed_frame = Engine.get_physics_frames()
	return true

## El lanzador consulta el poise ANTES del golpe: con armadura de locura no lo levanta, salvo que el
## golpe la rompa (`StunSettings.breaks_madness_armor`).
func _breaks_poise(stun: StunSettings = null) -> bool:
	if stun != null and not stun.breaks_madness_armor and not is_stunned() and not _ragdolling \
			and not is_airborne() and _madness_points_left() > 0.0:
		return false
	return super._breaks_poise(stun)

## Puntos que le quedan a su armadura de locura (`madness_armor_points` con locura total). Se recarga
## entera tras `madness_armor_reset` segundos sin que le peguen.
func _madness_points_left() -> float:
	if World.now() - _madness_last_hit > madness_armor_reset:
		_madness_points_spent = 0.0
	return _madness() * madness_armor_points - _madness_points_spent

func _blocking_this_frame() -> bool:
	return _blocked_hit_frame == Engine.get_physics_frames()

## Locura de su ficha, 0-1 (`Creature.madness`). Sin ficha, 0: cuerdo.
func _madness() -> float:
	return creature.madness() if creature != null else 0.0

## Chance de esquivar un golpe que vio venir: `evade_chance` cuerdo y, con la locura, va hacia la de
## su nivel (`madness_evade_chance`); sin tabla baja con `madness_evade_loss`.
func _evade_chance() -> float:
	if madness_evade_chance >= 0.0:
		return lerpf(evade_chance, madness_evade_chance, _madness())
	return evade_chance * (1.0 - _madness() * madness_evade_loss)

## Esta atacando (cualquier gesto, del windup a la recuperacion). Lo lee el enemigo que pelea con
## el: el arranque es su telegraph y el final abre la ventana de castigo (ver `_read_foe`).
func is_attacking() -> bool:
	return _any_attacking()

func _comes_from_front(from: Node, hit_direction: Vector3) -> bool:
	var to_attacker := Vector3.ZERO
	var attacker := from as Node3D
	if attacker != null:
		to_attacker = attacker.global_position - global_position
	else:
		to_attacker = -hit_direction
	to_attacker.y = 0.0
	if to_attacker.length_squared() < 0.0001:
		return true
	var facing := -global_basis.z
	facing.y = 0.0
	return facing.normalized().dot(to_attacker.normalized()) >= defend_front_dot

func limbo_chase_target(delta: float) -> bool:
	var target := blackboard.perception_target
	if target == null:
		return false
	# Un 1-3 no persigue a quien esta afuera de su limite de aviso: no puede alcanzarlo y lo dejaria
	# yendo contra el borde. Cae al roam (si se le acerca, el ataque en rango sigue).
	if _zoned() and zone_return_margin > 0.0 \
			and not ai_zone.contains(target.global_position, zone_return_margin):
		return false
	ai_active_task = "chase_target"
	_process_chase(delta, target, _effective_hostility())
	return true

func limbo_search_last_known(delta: float) -> bool:
	ai_active_task = "search_last_known"
	_process_search(delta, _effective_hostility())
	return true

func on_world_changed() -> void:
	if membership != null and membership.mode == WorldMembership.Mode.FOLLOWS:
		_can_chase_at = World.now() + chase_delay_after_world_switch

## Algun ataque esta en su ventana de parry sin haber conectado: un golpe del Player que le llegue
## ahora lo parrea. Lo consulta el Player para ganar el choque (ver Player.wins_parry_clash).
func has_open_parry_window() -> bool:
	for attack in _attacks:
		if attack.has_method("is_parry_window_open") and attack.call("is_parry_window_open"):
			return true
	return false

func try_parry(player_ref: Player, hit_direction: Vector3 = Vector3.ZERO) -> bool:
	for attack in _attacks:
		if attack.has_method("try_parry") and attack.call("try_parry"):
			# El ataque ya guardo el punto de contacto ANTES de resetear su mano (ver
			# MeleeAttack.parry_contact_point): la hitbox ya volvio a la pose de reposo aca.
			if attack.has_method("parry_contact_point"):
				_last_parry_weapon_point = attack.call("parry_contact_point")
				_has_parry_weapon_point = true
			# El ataque estaba en ventana: EnemyBase resuelve el outcome (poise del player → cian+stun
			# o fogonazo blanco). El poise sale del arma/ataque con que el player pego (player_ref).
			resolve_parry(player_ref, hit_direction)
			return true
	return false

func on_defensive_parried(player_ref: Node, hit_direction := Vector3.ZERO) -> void:
	_has_parry_weapon_point = false
	for attack in _attacks:
		if attack.has_method("on_defensive_parried") and attack.call("on_defensive_parried"):
			if attack.has_method("parry_contact_point"):
				_last_parry_weapon_point = attack.call("parry_contact_point")
				_has_parry_weapon_point = true
			break
	if not _has_parry_weapon_point and player_ref is Node3D:
		_last_parry_weapon_point = (player_ref as Node3D).global_position + Vector3.UP
		_has_parry_weapon_point = true
	super.on_defensive_parried(player_ref, hit_direction)

func _on_passive_attacked(from: Node) -> void:
	super._on_passive_attacked(from)
	react_to_enemy_attack(from)

## La represalia solo aparece despues de recibir un golpe valido. La afiliacion queda intacta;
## _effective_hostility transforma temporalmente el comportamiento del pasivo, no su alianza.
func react_to_enemy_attack(attacker: Node) -> void:
	var enemy_attacker := attacker as EnemyBase
	if enemy_attacker != null and not EnemyBase.can_damage_enemy(self, enemy_attacker):
		return
	var attacker_node := attacker as Node3D
	if attacker_node == null:
		return
	_forced_target = attacker_node
	if _base_hostility == Hostility.PASSIVE:
		_passive_provoked_until = World.now() + _memory_for_hostility(Hostility.PASSIVE)

## Registra los ataques que la IA puede usar. `AttackLoadout` (si existe) filtra por familia: un
## ataque no registrado nunca recibe `try_attack`, asi que su Hitbox jamas prende (queda inerte).
## Ademas se le apaga la malla — un enemigo solo-ranged no pasea con una espada colgando.
func _collect_attacks() -> void:
	_attacks.clear()
	for child in get_children():
		if child.has_method("setup") and (child.has_method("try_attack") or child.has_method("try_parry")):
			child.call("setup", self)
		if not child.has_method("try_attack"):
			continue
		var equipped := attack_loadout == null or attack_loadout.allows(child)
		if child is Node3D:
			(child as Node3D).visible = equipped
		if equipped:
			_attacks.append(child)

func _select_attack(distance: float, preferred_state := -1, ready_only := false) -> Node:
	var candidates: Array[Node] = []
	var weights: Array[float] = []
	var total_weight := 0.0
	for attack in _attacks:
		if preferred_state >= 0 and not _attack_matches_state(attack, preferred_state):
			continue
		if not _state_allowed(_attack_state_for(attack)):
			continue
		var weight := _attack_selection_weight(attack, distance, ready_only)
		if weight <= 0.0:
			continue
		candidates.append(attack)
		weights.append(weight)
		total_weight += weight
	if candidates.is_empty():
		return null
	var roll := randf() * total_weight
	for index in candidates.size():
		if roll < weights[index]:
			return candidates[index]
		roll -= weights[index]
	return candidates.back()

func _start_attack_node(attack: Node, target: Node3D) -> bool:
	if attack == null or target == null or not attack.has_method("try_attack"):
		return false
	var opening_windup := reactive_opening_attack_windup \
			if _reactive_opening_attack_pending else 0.0
	var started := bool(attack.call("try_attack", target, opening_windup))
	if started and _reactive_opening_attack_pending:
		_reactive_opening_attack_pending = false
	if started:
		_punish_commit_until = -999.0
		# Un ataque sin lunge deja el cuerpo quieto pero nadie le toca `velocity`: quedaba la de la
		# corrida anterior, y con ella el polvo de correr y el adelanto de quien le apunta.
		velocity.x = 0.0
		velocity.z = 0.0
	return started

func _attack_matches_state(attack: Node, state: int) -> bool:
	if state == AIState.ATTACK_RANGED:
		return attack is RangedAttack
	if state == AIState.ATTACK_MELEE:
		return attack is MeleeAttack
	return true

func _has_attack_state(state: int) -> bool:
	for attack in _attacks:
		if _attack_matches_state(attack, state) and _state_allowed(state):
			return true
	return false

func _attack_state_for(attack: Node) -> AIState:
	return AIState.ATTACK_RANGED if attack is RangedAttack else AIState.ATTACK_MELEE

func _attack_selection_weight(attack: Node, distance: float, ready_only: bool) -> float:
	if attack.has_method("selection_weight_at_distance"):
		return float(attack.call("selection_weight_at_distance", distance, ready_only))
	var attack_range := float(attack.get("attack_range"))
	return 1.0 if distance <= attack_range else 0.0

func _attack_max_range(attack: Node) -> float:
	if attack == null:
		return 0.0
	if attack.has_method("max_attack_range"):
		return float(attack.call("max_attack_range"))
	return float(attack.get("attack_range"))

func _attack_spacing_range(attack: Node) -> float:
	if attack.has_method("spacing_range"):
		return float(attack.call("spacing_range"))
	return float(attack.get("attack_range"))

func _attack_approach_range(attack: Node, distance: float) -> float:
	if attack == null:
		return 0.0
	if attack.has_method("approach_range_from"):
		return float(attack.call("approach_range_from", distance))
	var attack_range := _attack_max_range(attack)
	return attack_range if attack_range < distance else 0.0

func _has_attack_at_distance(distance: float, preferred_state := -1) -> bool:
	for attack in _attacks:
		if preferred_state >= 0 and not _attack_matches_state(attack, preferred_state):
			continue
		if not _state_allowed(_attack_state_for(attack)):
			continue
		if _attack_selection_weight(attack, distance, false) > 0.0:
			return true
	return false

func _best_approach_attack(distance: float) -> Node:
	var best: Node
	var best_range := 0.0
	for attack in _attacks:
		if not _state_allowed(_attack_state_for(attack)):
			continue
		var approach_range := _attack_approach_range(attack, distance)
		if approach_range > best_range:
			best = attack
			best_range = approach_range
	return best

func _max_attack_range() -> float:
	var max_range := 0.0
	for attack in _attacks:
		if not _state_allowed(_attack_state_for(attack)):
			continue
		max_range = maxf(max_range, _attack_max_range(attack))
	return max_range

## Radio en el que ya esta "en combate" y deja de perseguir. Incluye el ring, no solo el alcance:
## si el melee espera su ventana MAS lejos de lo que pega, un radio igual al alcance lo dejaria
## saliendo del engage apenas retrocede, y volveria a entrar persiguiendo — un yo-yo.
## Esperando turno el ring se abre (`_waiting_ring_scale`), y el radio lo acompana por la misma
## razon: sin eso el que espera retrocederia hasta salir del engage y volveria persiguiendo.
func _engage_radius() -> float:
	var radius := 0.0
	var waiting_scale := _waiting_ring_scale()
	for attack in _attacks:
		if not _state_allowed(_attack_state_for(attack)):
			continue
		var attack_range := _attack_max_range(attack)
		var spacing_range := _attack_spacing_range(attack)
		var fraction := ranged_ring_fraction if attack is RangedAttack else melee_ring_fraction
		radius = maxf(radius, maxf(attack_range, spacing_range * fraction * waiting_scale))
	return radius

## Pide turno al AttackDirector para comprometerse con `attack` contra `target`. Sin director (o con
## `uses_attack_director` apagado) siempre hay turno.
func _claim_attack_token(attack: Node, target: Node3D) -> bool:
	if not uses_attack_director:
		return true
	var kind := AttackDirector.KIND_RANGED if attack is RangedAttack else AttackDirector.KIND_MELEE
	_holds_attack_token = AttackDirector.request(self, kind, target)
	return _holds_attack_token

func _release_attack_token() -> void:
	if not _holds_attack_token:
		return
	_holds_attack_token = false
	AttackDirector.release(self)

func _waiting_ring_scale() -> float:
	if not uses_attack_director or _holds_attack_token:
		return 1.0
	return AttackDirector.waiting_ring_scale_for(self)

func _any_attacking() -> bool:
	for attack in _attacks:
		if bool(attack.get("is_attacking")):
			return true
	return false

## Fuera de mundo no hay pelea posible: su hurtbox deja de ser monitorable y su collision_layer
## queda en 0 (ver EnemyBase._on_membership_changed), asi que ni el conecta un golpe ni se lo
## conectan. Sin target cae solo en la rama de _process_no_target que le toque por hostilidad
## (el agresivo sigue vagando, el reactivo monta guardia) en vez de perseguir a un intocable.
func _acquire_target() -> Node3D:
	if not _is_active:
		return null
	# La turba se desarmo: no pelea con nadie mientras huye del grande (ver `_process_mob_flee`).
	if _fleeing_mob():
		return null
	if _forced_target != null and is_instance_valid(_forced_target):
		return _forced_target
	if mob_target != null and is_instance_valid(mob_target) and not _is_dead_node(mob_target):
		return mob_target
	if _base_hostility == Hostility.PASSIVE:
		return null
	# Mira una pelea (la de su manada si lidera, o la de los de mas nivel) en vez de buscarse una:
	# solo pelea si lo atacan (arriba). Sin busqueda: no va a rondar al target que solto.
	if _watching_fight():
		if perception != null:
			perception.end_search()
		return null
	if hostility != Hostility.AGGRESSIVE and hostility != Hostility.ULTRA_AGGRESSIVE:
		# Un Player muerto no es target: si no, al matarlo lo seguiria rondando.
		return null if _player == null or _is_dead_node(_player) else _player
	_current_target = _best_target_by_utility()
	return _current_target

## Target del ULTRA_AGGRESSIVE por score de utility: proximidad + compromiso (ver
## ai_spec/leaf_tasks.yaml#target_selection). El termino de compromiso ES la histeresis — el
## target actual arranca con ventaja, asi que solo lo desbanca alguien claramente mas cercano,
## no un empate. Sin el, comparar distancias crudas cada tick hacia oscilar el target frame a
## frame entre dos candidatos equidistantes. Es la semilla de la capa utility que ATTACK_GROUP
## reusara; no crece a mas consideraciones hasta que haya un segundo caso real (regla de 2).
func _best_target_by_utility() -> Node3D:
	if not is_instance_valid(_current_target):
		_current_target = null
	var vision_range := perception.vision_range if perception != null else 12.0
	var best: Node3D = null
	var best_score := -INF
	for candidate in _target_candidates():
		var score := _target_score(candidate, vision_range)
		if score > best_score:
			best = candidate
			best_score = score
	return best

## Agresivos y ultras comparan jugador y enemigos que su alianza les permite danar. Los muertos
## ya salieron del grupo "enemy" (EnemyBase._die), asi que no aparecen.
func _target_candidates() -> Array[Node3D]:
	var candidates: Array[Node3D] = []
	if _player != null and not _is_dead_node(_player):
		candidates.append(_player)
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as EnemyBase
		if enemy == null or not enemy.is_active_in_current_world():
			continue
		if not EnemyBase.can_damage_enemy(self, enemy):
			continue
		candidates.append(enemy)
	return candidates

func _target_score(candidate: Node3D, vision_range: float) -> float:
	var proximity := 1.0 - clampf(
			_flat_distance_to(candidate.global_position) / maxf(0.01, vision_range), 0.0, 1.0)
	var commitment := 1.0 if candidate == _current_target else 0.0
	return target_proximity_weight * proximity + target_commitment_weight * commitment

func _flat_distance_to(world_pos: Vector3) -> float:
	var to := world_pos - global_position
	to.y = 0.0
	return to.length()

func _on_damaged(_amount: float) -> void:
	if _low_health_checked or health == null or health.max_health <= 0.0:
		return
	var ratio := health.current / health.max_health
	if ratio > low_health_threshold:
		return
	_low_health_checked = true
	var chance := _flee_chance_for(_effective_hostility())
	if randf() <= chance:
		_flee_requested = true
		_hide_unlocked = true

func _should_flee(target: Node3D, effective_hostility: int) -> bool:
	if effective_hostility == Hostility.ULTRA_AGGRESSIVE:
		return false
	if not _flee_requested or target == null:
		return false
	return _state_allowed(AIState.FLEE)

func _process_no_target(delta: float, effective_hostility: int) -> void:
	if _flee_requested and _hide_unlocked and _state_allowed(AIState.HIDE) \
			and _state_legal_for_hostility(AIState.HIDE):
		_change_state(AIState.HIDE, "huyo y ya no tiene target: sigue escondido")
		blackboard.hold()
		execute_ai_intent(delta)
		return
	if _fleeing_mob():
		_process_mob_flee(delta)
		return
	if _watching_fight():
		_process_watch_fight(delta)
		return
	if is_instance_valid(ai_leader):
		_process_pack(delta)
		return
	match effective_hostility:
		Hostility.ULTRA_AGGRESSIVE:
			_change_state(_fallback_state(AIState.ROAM), "ultra sin target a la vista: vaga cazando")
			blackboard.roam()
			execute_ai_intent(delta)
		Hostility.REACTIVE:
			_change_state(_fallback_state(AIState.GUARD), "reactivo sin target: monta guardia")
			blackboard.hold()
			execute_ai_intent(delta)
		Hostility.AGGRESSIVE:
			_change_state(_fallback_state(AIState.ROAM), "agresivo sin target: vaga")
			blackboard.roam()
			execute_ai_intent(delta)
		_:
			_change_state(_fallback_state(AIState.ACTIVITY), "pasivo sin provocar: en lo suyo")
			if ai_state == AIState.ACTIVITY or ai_state == AIState.IDLE:
				blackboard.hold()
			else:
				blackboard.roam()
			execute_ai_intent(delta)

## Combate en rango. El ciclo del melee es: pega, SALE retrocediendo de cara, orbita esperando su
## ventana y elige un gesto legal para la nueva distancia (combo cercano o lunge hoy). Un enemigo
## solo-ranged tambien retrocede si invaden su ring; un hibrido conserva sus respuestas melee.
##
## Sin EVADE en allowed_state_flags no hay reposicionamiento: espera quieto mirando al target.
func _process_engage(delta: float, target: Node3D, attack_range: float) -> void:
	var distance := _flat_distance_to(target.global_position)
	# Por que no ataca este tick, si termina orbitando. Lo pisa cada rama que lo descarta.
	var wait_reason := "pausa entre combos (%.1f s, ritmo x%.2f)" \
			% [_attack_pause_left(), blackboard.combat_pace_scale]
	# La armadura le aguanto el golpe: lo devuelve ya, aunque el otro siga en su combo.
	var countering := _armor_countering(target)
	var punishing := countering or _can_punish(target)
	# Un combo ajeno en curso (4 golpes, esquivo el primero): no entra a pegarle a mitad. Si tiene
	# proyectil y su pausa termino, se lo tira; si no, espera afuera y castiga al cerrarse el combo.
	var target_busy := not punishing and _target_mid_gesture(target)
	if target_busy:
		wait_reason = "%s sigue en su combo: espera afuera a que termine para castigarlo" \
				% _target_label(target)
		var shot: Node = null
		if _attack_pause_left() <= 0.0:
			shot = _select_attack(distance, AIState.ATTACK_RANGED, true)
		if shot != null and _state_allowed(AIState.ATTACK_RANGED) and _claim_attack_token(shot, target):
			_change_state(AIState.ATTACK_RANGED, "%s sigue en su combo: le tira %s mientras"
					% [_target_label(target), shot.name])
			if _start_attack_node(shot, target):
				return
			_release_attack_token()
	elif _attack_pause_left() <= 0.0 or punishing:
		# La ventana se decide UNA vez aca: primero filtra bandas/cooldowns y despues sortea por peso.
		# Asi dos ataques solapados dan variedad sin cambiar de plan aleatoriamente cada tick.
		# Sin token no hay compromiso: ni lanza el ataque ni entra a buscarlo. Cae al orbitado de
		# abajo y vuelve a pedir el proximo tick (ver AttackDirector).
		wait_reason = "ningun ataque listo a %.1f m (banda o cooldown)" % distance
		var selected := _select_attack(distance, -1, true)
		if selected != null:
			var selected_state := _attack_state_for(selected)
			# El contraataque es instintivo: no espera turno del director.
			if _state_allowed(selected_state) \
					and (countering or _claim_attack_token(selected, target)):
				var why := "ventana abierta"
				if countering:
					why = "la armadura aguanto el golpe de %s: se lo devuelve" % _target_label(target)
				elif punishing:
					why = "%s se esta recuperando: lo castiga" % _target_label(target)
				_change_state(selected_state, "%s a %.1f m y tiene turno: lanza %s"
						% [why, distance, selected.name])
				if _start_attack_node(selected, target):
					if countering:
						_armor_counter_until = -999.0
					return
				_release_attack_token()
				wait_reason = "%s no pudo arrancar" % selected.name
			else:
				wait_reason = "quiere lanzar %s pero no tiene turno del director" % selected.name
		# Si ninguna banda alcanza todavia, entra hasta la banda mas lejana que puede ganar
		# ACERCANDOSE. Una variante cuyo minimo queda mas lejos no se elige: avanzar no la habilita.
		# El acercamiento ya pide token: si no, todos entrarian juntos y se apilarian en el alcance.
		if not _has_attack_at_distance(distance):
			var approach := _best_approach_attack(distance)
			var approach_range := _attack_approach_range(approach, distance)
			if approach != null and approach_range > 0.0 and _state_allowed(AIState.CHASE) \
					and _claim_attack_token(approach, target):
				_change_state(_fallback_state(AIState.CHASE),
						"ningun ataque alcanza a %.1f m: entra hasta %.1f m para %s"
						% [distance, approach_range * strike_distance_fraction, approach.name])
				blackboard.move_to(
						target.global_position,
						EnemyAIBlackboard.SpeedProfile.CHASE,
						approach_range * strike_distance_fraction)
				execute_ai_intent(delta)
				return

	var attack_state := _best_attack_state_for_range(distance)
	var reference_range := _range_of_attack_state(attack_state, attack_range)
	var is_melee := attack_state == AIState.ATTACK_MELEE
	var ring := reference_range * (melee_ring_fraction if is_melee else ranged_ring_fraction) \
			* _waiting_ring_scale()
	# Con un combo ajeno en curso el ring es por lo menos su zona de amenaza: espera fuera del alcance.
	if target_busy:
		ring = maxf(ring, evade_range)

	if not _state_allowed(AIState.EVADE):
		_explain("%s; sin EVADE: espera quieto mirandolo" % wait_reason)
		face_current_target()
		return

	# Dentro del ring y con la ventana cerrada: primero gana distancia de frente, y recien
	# afuera orbita. El margen evita el temblor entre retroceder y orbitar justo en el borde.
	if (is_melee or _is_ranged_only() or target_busy) and distance < ring * RING_ENTER_MARGIN:
		_change_state(AIState.SPACING, "%s; esta adentro de su ring (%.1f < %.1f m): retrocede"
				% [wait_reason, distance, ring])
		blackboard.backpedal_from(target.global_position, ring)
	else:
		_change_state(AIState.SPACING, "%s; orbita en su ring de %.1f m" % [wait_reason, ring])
		blackboard.strafe_around(target.global_position, ring)
	execute_ai_intent(delta)

func _is_ranged_only() -> bool:
	return _has_attack_state(AIState.ATTACK_RANGED) \
			and not _has_attack_state(AIState.ATTACK_MELEE)

## Rango del ataque que va a usar. El ring se mide contra ESE rango, no contra el mayor: un
## hibrido con un ranged largo no debe espaciarse como si su melee alcanzara 10 m.
func _range_of_attack_state(attack_state: AIState, fallback: float) -> float:
	var result := 0.0
	for attack in _attacks:
		if not _attack_matches_state(attack, attack_state):
			continue
		if not _state_allowed(_attack_state_for(attack)):
			continue
		result = maxf(result, _attack_spacing_range(attack))
	return result if result > 0.0 else fallback

func _connect_player_telegraph() -> void:
	if _player == null:
		return
	var player_combat := _player.get_node_or_null("Combat") as PlayerCombat
	_player_combat = player_combat
	if player_combat != null and not player_combat.attack_telegraphed.is_connected(_on_player_attack_telegraphed):
		player_combat.attack_telegraphed.connect(_on_player_attack_telegraphed)

## Receptor del telegraph del player (ver Comportamientos > "EVADE — diseño acordado"): corre
## los gates en orden barato→caro y, si todos pasan, agenda el esquive con retraso humano (o la
## guardia de DEFEND, ver `_defend_chance`).
## Sin dado ni cooldown: con `evade_reactive` y EVADE permitido esquiva cada ataque que lo amenaza.
## I-frames: `evade_iframe_fraction` del esquive, desde que arranca (ver `is_invulnerable`).
func _on_player_attack_telegraphed(origin: Vector3, direction: Vector3) -> void:
	# El ritmo del Player se mide con lo que este enemigo VE, antes de los gates del esquive.
	if perception != null and perception.target == _player and perception.can_see_target:
		_player_read.record_attack()
	_on_attack_telegraphed(_player, origin, direction)

## Lee al enemigo que tiene de target como lee al Player. No hay señal: cada tick muestrea si esta
## atacando. El arranque del ataque es su telegraph (lo esquiva o lo bloquea con los mismos gates) y
## cuenta para su ritmo; el final abre la ventana de castigo.
func _read_foe() -> void:
	var foe: GroundedEnemy = null
	if is_instance_valid(perception.target):
		foe = perception.target as GroundedEnemy
	if foe != _foe_read_target:
		_foe_read_target = foe
		_foe_read = PlayerRead.new()
	if foe == null:
		return
	if _foe_read.sample(foe.is_attacking(), punish_window) and perception.can_see_target:
		_foe_read.record_attack()
		_on_attack_telegraphed(foe, foe.global_position, foe.forward())

## Un golpe de `attacker` (el Player o un enemigo) sale de `origin` hacia `direction`: si lo
## amenaza y lo ve, agenda el esquive o la guardia.
func _on_attack_telegraphed(attacker: Node3D, origin: Vector3, direction: Vector3) -> void:
	var can_evade := evade_reactive and _state_allowed(AIState.EVADE)
	if not can_evade and not _state_allowed(AIState.DEFEND):
		return
	# Ya agendado o saltando: un golpe nuevo no le reinicia el salto a la mitad. No es cooldown,
	# al terminar el salto vuelve a esquivar el siguiente.
	if World.now() < _evade_ends_at:
		return
	# En recovery o mitad de su propio ataque tiene prohibido esquivar: ataca en la
	# ventana correcta y el golpe del player entra.
	if _any_attacking() or is_stunned() or is_ragdolling():
		return
	if ai_state == AIState.FLEE or ai_state == AIState.HIDE:
		return
	# Solo se esquiva lo que se percibe: por la espalda o fuera del cono no hay evade.
	if attacker == null or perception == null or perception.target != attacker \
			or not perception.can_see_target:
		return
	var to_me := global_position - origin
	to_me.y = 0.0
	if to_me.length() > evade_range or to_me.length_squared() < 0.0001:
		return
	var flat_dir := direction
	flat_dir.y = 0.0
	if flat_dir.length_squared() < 0.0001:
		return
	if flat_dir.normalized().dot(to_me.normalized()) < EVADE_TRAJECTORY_DOT:
		return
	# Con la guardia ya arriba sigue bloqueando: no la suelta para esquivar a mitad de la rafaga.
	if is_defending() or _state_allowed(AIState.DEFEND) \
			and (not can_evade or randf() < _defend_chance()):
		_begin_defend()
		return
	# No siempre lo intenta (`_evade_chance`): el que no esquiva se come el golpe; el loco, con su armadura.
	if can_evade and randf() < _evade_chance():
		# El esquive saltando persigue al Player: contra un enemigo esquiva por el piso.
		_begin_evade(origin, attacker == _player)

## Chance de bloquear en vez de esquivar: crece lineal con el ritmo del target, de 0 (no ataca) a
## `defend_spam_chance` (spamea). Contra el spam esquivar cada golpe es caro; plantarse, no.
func _defend_chance() -> float:
	var t := clampf(_target_attack_rate() / maxf(0.01, pace_spam_rate), 0.0, 1.0)
	return defend_spam_chance * t

## Ataques por segundo del target que esta leyendo: el enemigo con el que pelea o el Player.
func _target_attack_rate() -> float:
	if _foe_read_target != null and blackboard.perception_target == _foe_read_target:
		return blackboard.foe_attack_rate
	return blackboard.player_attack_rate

## Levanta la guardia tras el mismo retraso humano del esquive. Con la guardia ya arriba, un golpe
## nuevo solo la extiende: no la vuelve a bajar y subir.
func _begin_defend() -> void:
	var now := World.now()
	if now >= _defend_starts_at and now < _defend_ends_at:
		_defend_ends_at = now + defend_duration
	else:
		_defend_starts_at = now + evade_reaction_time
		_defend_ends_at = _defend_starts_at + defend_duration
	blackboard.combat_incoming_attack_until = _defend_ends_at

## Agenda el esquive contra un golpe que sale de `origin`: arranca tras `evade_reaction_time`, dura
## `evade_duration` y escribe combat_incoming_attack_until, la condicion que DEFEND tambien
## consumira. Es el punto donde se elige COMO esquivar.
func _begin_evade(origin: Vector3, allow_leap := true) -> void:
	if allow_leap and randf() < evade_leap_chance and not is_airborne():
		_run_evade_leap()
		return
	_evade_starts_at = World.now() + evade_reaction_time
	_evade_ends_at = _evade_starts_at + evade_duration
	_set_evade_iframes(_evade_starts_at)
	_evade_from = origin
	blackboard.combat_incoming_attack_until = _evade_ends_at
	# La forma del salto (recto atras / diagonal a un lado) se sortea aca, una vez, y se sostiene
	# toda la ventana.
	if locomotion != null:
		locomotion.begin_evade()

## Esquive saltando (`evade_leap_*`), el counter: tras `evade_reaction_time` salta hacia atras y
## alto (arco balistico: impulso y `airborne_gravity`, como cualquier salto) y en la cima sortea la
## ruta por peso:
## A) se frena y ataca;
## B) empujon aereo hacia atras o diagonal atras, se frena y ataca;
## C) el mismo empujon y se deja caer.
## El ataque es el proyectil o el dash. `is_evading()` cubre todo, del telegraph hasta que toca el
## piso, asi nadie lo mueve en el aire (la arena lo devuelve recien despues). La ventana del esquive
## normal (`_evade_starts_at`) queda cerrada: nada lo empuja por el piso mientras.
func _run_evade_leap() -> void:
	_evade_leap_id += 1
	var id := _evade_leap_id
	_evade_starts_at = INF
	_evade_ends_at = World.now() + EVADE_LEAP_TIMEOUT
	if not await _evade_leap_wait(id, evade_reaction_time):
		return
	if is_airborne() or _any_attacking():
		_end_evade_leap(id)
		return
	_set_evade_iframes(World.now())
	var back := _evade_leap_back_dir()
	_launch_self(back * evade_leap_back_speed
			+ Vector3.UP * sqrt(2.0 * absf(airborne_gravity) * evade_leap_height))
	# Sube hasta la cima del arco.
	while velocity.y > 0.0:
		await get_tree().physics_frame
		if not _evade_leap_alive(id) or not is_airborne():
			_end_evade_leap(id)
			return
		locomotion.face_target(_player.global_position)
	var route := _pick_evade_leap_route()
	var use_projectile := _evade_leap_uses_projectile()
	# La carga del tiro se estira con la velocidad de ataque (RangedAttack la escala igual).
	var hang := evade_leap_hang + (charge_time(evade_leap_projectile_windup) if use_projectile else 0.0)
	if route != EvadeLeapRoute.ATTACK:
		var side := 1.0 if randf() < 0.5 else -1.0
		var yaw := deg_to_rad(side * (evade_leap_airdash_yaw
				+ randf_range(-evade_leap_airdash_spread, evade_leap_airdash_spread)))
		var elevation := deg_to_rad(evade_leap_airdash_angle)
		var dash_dir := back.rotated(Vector3.UP, yaw) * cos(elevation) + Vector3.UP * sin(elevation)
		_launch_self(dash_dir * evade_leap_airdash_speed)
		if not await _evade_leap_wait(id, evade_leap_airdash_time, true):
			return
		if route == EvadeLeapRoute.AIRDASH_FALL:
			await _evade_leap_until_landed(id)
			return
	# Se frena en seco y queda quieto para atacar.
	velocity = Vector3.ZERO
	if is_airborne() and floater != null and hang > 0.0:
		floater.start_float(hang, 0.0)
	if not await _evade_leap_wait(id, evade_leap_hang, true):
		return
	locomotion.face_target(_player.global_position)
	if use_projectile:
		_first_ranged_attack().try_air_shot(_player, evade_leap_projectile_windup)
	elif evade_leap_dash_option != null and _first_melee_attack() != null:
		_first_melee_attack().try_air_dash(_player, evade_leap_dash_option)
	await _evade_leap_until_landed(id)

## Impulso propio en el aire (el salto y el empujon): pisa el Floater y la velocidad que traia, y
## despues manda `airborne_gravity`, como el arco del Player.
func _launch_self(launch_velocity: Vector3) -> void:
	_begin_airborne()
	_air_gravity = airborne_gravity
	_airborne_until = World.now()
	_cancel_air_hold()
	velocity = launch_velocity

## Lejos del Player, en horizontal. Sin rumbo (encima suyo), hacia su propia espalda.
func _evade_leap_back_dir() -> Vector3:
	var back := global_position - _player.global_position
	back.y = 0.0
	if back.length_squared() < 0.0001:
		back = global_basis.z
		back.y = 0.0
	return back.normalized()

func _pick_evade_leap_route() -> EvadeLeapRoute:
	var attack_w := maxf(0.0, evade_leap_attack_weight)
	var airdash_attack_w := maxf(0.0, evade_leap_airdash_attack_weight)
	var roll := randf() * (attack_w + airdash_attack_w + maxf(0.0, evade_leap_airdash_fall_weight))
	if roll < attack_w:
		return EvadeLeapRoute.ATTACK
	if roll < attack_w + airdash_attack_w:
		return EvadeLeapRoute.AIRDASH_ATTACK
	return EvadeLeapRoute.AIRDASH_FALL

## Espera encarando al Player. Con `until_landed` corta antes si toca el piso. False si lo cortaron
## (stun, muerte): ahi el salto ya se cerro.
func _evade_leap_wait(id: int, seconds: float, until_landed := false) -> bool:
	var until := World.now() + seconds
	while World.now() < until:
		await get_tree().physics_frame
		if not _evade_leap_alive(id):
			_end_evade_leap(id)
			return false
		if until_landed and not is_airborne():
			return true
		locomotion.face_target(_player.global_position)
	return true

## Hasta que termine el ataque y toque piso: recien ahi deja de esquivar.
func _evade_leap_until_landed(id: int) -> void:
	while is_airborne() or _any_attacking():
		await get_tree().physics_frame
		if not _evade_leap_alive(id) or World.now() >= _evade_ends_at:
			break
	_end_evade_leap(id)

func _evade_leap_alive(id: int) -> bool:
	return id == _evade_leap_id and can_receive_hit() and not is_stunned() and not _ragdolling \
			and is_instance_valid(_player)

func _end_evade_leap(id: int) -> void:
	if id == _evade_leap_id:
		_evade_ends_at = World.now()

## Proyectil o dash segun `evade_leap_projectile_chance`; si falta uno de los dos, el otro.
func _evade_leap_uses_projectile() -> bool:
	var has_ranged := _first_ranged_attack() != null
	var has_dash := evade_leap_dash_option != null and _first_melee_attack() != null
	if has_ranged and has_dash:
		return randf() < evade_leap_projectile_chance
	return has_ranged

func _first_ranged_attack() -> RangedAttack:
	for attack in _attacks:
		if attack is RangedAttack:
			return attack
	return null

func _first_melee_attack() -> MeleeAttack:
	for attack in _attacks:
		if attack is MeleeAttack:
			return attack
	return null

## I-frames del esquive: `evade_iframe_fraction` de `evade_duration` desde `from`.
func _set_evade_iframes(from: float) -> void:
	_evade_iframe_starts_at = from
	_evade_iframe_ends_at = from + evade_duration * evade_iframe_fraction

## Dentro de los i-frames del esquive: la Hurtbox no recibe nada (ver Hurtbox.can_receive_hit) y
## `take_hit_from_enemy` lo ignora. No es `can_receive_hit`: ese tambien dice "esta vivo y activo"
## y lo usan los ataques propios.
func is_invulnerable() -> bool:
	var now := World.now()
	return now >= _evade_iframe_starts_at and now < _evade_iframe_ends_at

## Lo stunearon con un esquive o una guardia agendados (el golpe entro en el retraso humano, antes
## de que arrancaran): se pierden los dos. Sin esto los i-frames corrian igual sobre el cuerpo ya
## stuneado y el golpe siguiente del combo lo atravesaba. El esquive saltando se corta solo
## (`_evade_leap_alive`); aca solo se le sacan los i-frames.
func _cancel_reaction_on_stun() -> void:
	var now := World.now()
	_evade_iframe_starts_at = INF
	_evade_iframe_ends_at = -999.0
	_defend_starts_at = INF
	_defend_ends_at = -999.0
	if _evade_starts_at != INF:
		_evade_starts_at = INF
		_evade_ends_at = now
	blackboard.combat_incoming_attack_until = minf(blackboard.combat_incoming_attack_until, now)

## Velocidad del salto para recorrer `evade_distance` en `evade_duration`. El knob es la
## distancia: la velocidad es consecuencia, no algo que haya que recalcular a mano.
func _evade_speed() -> float:
	return evade_distance / maxf(0.01, evade_duration)

## Ventana de ejecucion del esquive agendado. Antes de _evade_starts_at el enemigo sigue en lo
## suyo (todavia "no reacciono"); entre starts y ends produce EVADE con intent STRAFE.
func _evade_window_active() -> bool:
	var now := World.now()
	return now >= _evade_starts_at and now < _evade_ends_at

## Hay un esquive agendado o en curso (desde el telegraph hasta que termina el salto).
func is_evading() -> bool:
	return World.now() < _evade_ends_at

## Al cerrar un combo sortea la pausa antes del proximo: la ventana en la que el enemigo rodea
## en vez de re-atacar. La transicion true→false de _any_attacking se detecta en el tick, fuera
## del arbol de LimboAI, para que la cadencia valga sin importar que hoja este corriendo.
##
## Es tambien donde se suelta el token del AttackDirector: al cerrar el ataque, o si lo retuvo
## acercandose mas de `approach_timeout` sin llegar a atacar (el target se alejo).
func _update_attack_cadence() -> void:
	var attacking := _any_attacking()
	if _was_attacking and not attacking:
		_attack_pause_from = World.now()
		_attack_pause_base = randf_range(attack_pause_min, attack_pause_max)
		_release_attack_token()
	elif _holds_attack_token and not attacking \
			and AttackDirector.held_time(self) > AttackDirector.approach_timeout():
		_release_attack_token()
	_was_attacking = attacking

## Segundos que le quedan a la pausa entre combos, ya escalada por el ritmo del Player y por su
## velocidad de ataque (`attack_speed`).
func _attack_pause_left() -> float:
	return maxf(0.0, _attack_pause_from + attack_time(_attack_pause_base * blackboard.combat_pace_scale)
			- World.now())

## Escala de la pausa segun cuantos ataques le vio tirar al Player: lineal de
## `pace_initiative_scale` (no ataca) a `pace_patient_scale` (`pace_spam_rate` o mas).
func _pace_scale() -> float:
	if not adapt_to_player_pace:
		return 1.0
	var t := clampf(_target_attack_rate() / maxf(0.01, pace_spam_rate), 0.0, 1.0)
	return lerpf(pace_initiative_scale, pace_patient_scale, t)

## Lo ve y el target (el Player o el enemigo con el que pelea) acaba de cerrar un gesto: atacar
## ahora es castigarlo.
## Una vez vista la apertura la sostiene `punish_commit_time` contra ese mismo target, para entrar
## desde lejos; la corta si el target arranca otro gesto o si este ya lanzo su ataque.
func _can_punish(target: Node3D) -> bool:
	if not punish_recovery or target == null or not blackboard.perception_can_see_target:
		return false
	if _target_mid_gesture(target):
		_punish_commit_until = -999.0
		return false
	if target.get_instance_id() == _punish_target_id and World.now() < _punish_commit_until:
		return true
	var recovering := blackboard.player_recovering if target == _player \
			else target == _foe_read_target and blackboard.foe_recovering
	if recovering:
		_punish_target_id = target.get_instance_id()
		_punish_commit_until = World.now() + maxf(punish_commit_time, punish_window)
	return recovering

## Su target (el Player o el enemigo con el que pelea) sigue en su gesto: un combo en curso.
func _target_mid_gesture(target: Node3D) -> bool:
	if not wait_out_combos or target == null:
		return false
	if target == _player:
		return blackboard.player_gesture_running
	return target == _foe_read_target and blackboard.foe_gesture_running

## Como nombra al target en la traza.
func _target_label(target: Node3D) -> String:
	return "el Player" if target == _player else str(target.name)

func _process_chase(delta: float, target: Node3D, effective_hostility: int) -> void:
	if effective_hostility == Hostility.PASSIVE and not _is_passive_provoked():
		_process_no_target(delta, effective_hostility)
		return
	if effective_hostility == Hostility.ULTRA_AGGRESSIVE and not _state_allowed(AIState.CHASE):
		_change_state(_fallback_state(AIState.ROAM), "ultra sin CHASE habilitado: vaga")
		blackboard.roam()
		execute_ai_intent(delta)
		return
	# Tampoco entra persiguiendo a mitad de un combo ajeno: espera de cara, fuera de su amenaza.
	var distance := _flat_distance_to(target.global_position)
	if _target_mid_gesture(target) and distance < evade_range:
		_explain("%s sigue en su combo a %.1f m: espera a que termine" % [_target_label(target), distance])
		blackboard.face(target.global_position)
		execute_ai_intent(delta)
		return
	_change_state(_fallback_state(AIState.CHASE), "ve al target a %.1f m, fuera de su alcance: persigue"
			% distance)
	if ai_state == AIState.CHASE:
		blackboard.move_to(target.global_position, EnemyAIBlackboard.SpeedProfile.CHASE)
	else:
		blackboard.roam()
	execute_ai_intent(delta)

func _process_search(delta: float, effective_hostility: int) -> void:
	if effective_hostility == Hostility.ULTRA_AGGRESSIVE and not _state_allowed(AIState.SEARCH):
		_process_no_target(delta, effective_hostility)
		return
	_change_state(_fallback_state(AIState.SEARCH), "lo perdio de vista: lo busca")
	if ai_state != AIState.SEARCH:
		_process_no_target(delta, effective_hostility)
		return
	_tick_search(delta, effective_hostility)

## Busca de verdad: va a donde lo vio por ultima vez, despues revisa `search_points` puntos
## alrededor y en cada uno se queda mirando. Al terminar el recorrido se rinde (corta la memoria) y
## vuelve a lo suyo, sin esperar a que se le acabe.
func _tick_search(delta: float, effective_hostility: int) -> void:
	var origin := perception.last_known_position
	if _search_plan.is_empty() or origin.distance_to(_search_origin) > SEARCH_REPLAN_DISTANCE:
		_plan_search(origin)
	if _search_index >= _search_plan.size():
		perception.end_search()
		_search_plan.clear()
		_process_no_target(delta, effective_hostility)
		return
	var point := _search_plan[_search_index]
	var where := "donde lo vio por ultima vez" if _search_index == 0 \
			else "el punto %d de %d" % [_search_index, _search_plan.size() - 1]
	var distance := _flat_distance_to(point)
	if _search_pause_until < 0.0 and distance > GroundLocomotion.SEARCH_ARRIVE_DISTANCE + 0.1:
		if _search_leg_until < 0.0:
			var speed := locomotion.search_speed if locomotion != null else 2.0
			_search_leg_until = World.now() + distance / maxf(0.1, speed) + SEARCH_LEG_SLACK
		elif World.now() >= _search_leg_until:
			_search_index += 1
			_search_leg_until = -1.0
			return
		_explain("lo perdio de vista: va a %s" % where)
		blackboard.search_at(point)
		execute_ai_intent(delta)
		return
	_search_leg_until = -1.0
	if _search_pause_until < 0.0:
		_search_pause_until = World.now() + randf_range(search_pause_min,
				maxf(search_pause_min, search_pause_max))
		var angle := randf() * TAU
		_search_look = Vector3(cos(angle), 0.0, sin(angle))
	elif World.now() >= _search_pause_until:
		_search_index += 1
		_search_pause_until = -1.0
	_explain("busca en %s: mira alrededor" % where)
	blackboard.hold()
	execute_ai_intent(delta)
	if locomotion != null:
		locomotion.face_target_clamped(global_position + _search_look, SEARCH_LOOK_TURN_SPEED, delta)

## El recorrido: primero la ultima posicion conocida, despues puntos al azar a su alrededor. Con
## zona, los puntos quedan adentro del limite de aviso (no busca donde no puede ir).
func _plan_search(origin: Vector3) -> void:
	_search_origin = origin
	_search_index = 0
	_search_pause_until = -1.0
	_search_leg_until = -1.0
	_search_plan.clear()
	_search_plan.append(_inside_own_zone(origin))
	for i in search_points:
		var angle := randf() * TAU
		var radius := randf_range(0.5, 1.0) * search_radius
		_search_plan.append(_inside_own_zone(origin + Vector3(cos(angle), 0.0, sin(angle)) * radius))

## Manada: sin target, cada seguidor va a su lugar alrededor del lider y se mueve con el. Paseando
## si esta cerca; corriendo si quedo a mas de `pack_catchup_distance`. El lider pasea como siempre.
func _process_pack(delta: float) -> void:
	var slot := _pack_slot_point()
	var distance := _flat_distance_to(slot)
	var far := distance > pack_catchup_distance
	_change_state(_fallback_state(AIState.ROAM), "sin target: va con su manada (%s, %.1f m de su lugar)"
			% ["la alcanza corriendo" if far else "a su paso", distance])
	blackboard.follow(slot,
			EnemyAIBlackboard.SpeedProfile.CHASE if far else EnemyAIBlackboard.SpeedProfile.ROAM,
			PACK_SLOT_TOLERANCE)
	execute_ai_intent(delta)

## Esta en una pelea: tiene un target a la vista. Lo lee EcosystemPopulation para armar la pelea
## que mira el lider.
func is_fighting() -> bool:
	return perception != null and perception.target != null and perception.can_see_target

func _watching_fight() -> bool:
	return watched_fight != Vector3.INF

func _fleeing_mob() -> bool:
	return mob_flee_from != null and is_instance_valid(mob_flee_from) and not _is_dead_node(mob_flee_from)

## Murio el mas valiente de su turba: huye del grande hasta `mob_flee_distance` y desde ahi lo
## vigila de cara, sin volver a meterse (un 1-3 no sale de su zona: la huida se queda adentro).
## Huir en linea recta lo llevaba a la franja de aviso, y la vuelta a la zona lo daba vuelta hacia
## el otro lado, a veces cruzando por el grande: ahora va a un punto de su zona lejos de el.
func _process_mob_flee(delta: float) -> void:
	var from := mob_flee_from.global_position
	var distance := _flat_distance_to(from)
	if distance < mob_flee_distance:
		_change_state(_fallback_state(AIState.FLEE),
				"murio el mas valiente de la turba: huye del grande (%.1f m)" % distance)
		if World.now() >= _mob_flee_replan_at:
			_mob_flee_replan_at = World.now() + MOB_FLEE_REPLAN
			_mob_flee_target = _mob_flee_point()
		blackboard.move_to(_mob_flee_target, EnemyAIBlackboard.SpeedProfile.FLEE)
	else:
		_change_state(_fallback_state(AIState.GUARD),
				"la turba se desarmo: vigila al grande desde %.1f m" % distance)
		blackboard.face(from)
	execute_ai_intent(delta)

## Destino de la huida: de `MOB_FLEE_DIRECTIONS` rumbos a `mob_flee_distance`, llevados adentro del
## limite de aviso de su zona, el que queda mas lejos del grande. Descarta los que lo hacen pasar
## por el grande (salvo que no quede otro, acorralado en un rincon).
func _mob_flee_point() -> Vector3:
	var big := mob_flee_from.global_position
	var to_big := big - global_position
	to_big.y = 0.0
	to_big = to_big.normalized()
	var best := global_position
	var best_score := -INF
	for i in MOB_FLEE_DIRECTIONS:
		var angle := TAU * float(i) / float(MOB_FLEE_DIRECTIONS)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var point := _inside_own_zone(global_position + direction * mob_flee_distance)
		var away := point - big
		away.y = 0.0
		var score := away.length()
		if direction.dot(to_big) > MOB_FLEE_TOWARD_DOT:
			score -= mob_flee_distance * 2.0
		if score > best_score:
			best = point
			best_score = score
	return best

## Mira una pelea sin meterse (el lider la de su manada; los de menos nivel la de los de mas): si
## esta mas cerca que `leader_watch_distance` retrocede de cara a ella; afuera se queda quieto
## mirandola. La manada sigue al lider, asi que los que no pelean tambien quedan mirando.
func _process_watch_fight(delta: float) -> void:
	var distance := _flat_distance_to(watched_fight)
	var whose := "lidera: la pelea de los suyos" if is_pack_leader \
			else "jerarquia: pelean los de mas nivel, espera su turno; la pelea"
	if distance < leader_watch_distance * RING_ENTER_MARGIN:
		_change_state(_fallback_state(AIState.GUARD),
				"%s esta a %.1f m, se aleja a %.1f m para mirarla"
				% [whose, distance, leader_watch_distance])
		blackboard.backpedal_from(watched_fight, leader_watch_distance)
	else:
		_change_state(_fallback_state(AIState.GUARD),
				"%s esta a %.1f m: la mira sin meterse" % [whose, distance])
		blackboard.face(watched_fight)
	execute_ai_intent(delta)

## Su lugar fijo en la manada: espiral aurea alrededor del lider, `pack_spacing` metros entre
## anillos. Adentro de su zona.
func _pack_slot_point() -> Vector3:
	var k := pack_slot + 1
	var angle := k * PACK_GOLDEN_ANGLE
	var offset := Vector3(cos(angle), 0.0, sin(angle)) * pack_spacing * sqrt(float(k))
	return _inside_own_zone(ai_leader.global_position + offset)

## Lleva un punto adentro del limite de aviso de su zona, si la tiene (los 4+ no).
func _inside_own_zone(point: Vector3) -> Vector3:
	if ai_zone == null or creature == null or creature.level >= Creature.INSANE_LEVEL:
		return point
	return ai_zone.clamp_inside(point, zone_return_margin + ZONE_RETURN_DEPTH)

## La personalidad de la criatura mueve sus knobs de escena, una vez antes de entrar al arbol. Cada
## rasgo en 0.5 deja el knob igual; `strength` 0 los ignora. Propuesta de Claude, sin confirmar:
## - valentia: menos huida y mas guardia;
## - nervios: reacciona antes al telegraph;
## - agresion: menos pausa entre combos.
func apply_personality(c: Creature, strength: float) -> void:
	var flee := lerpf(1.0, 2.0 * (1.0 - c.courage), strength)
	passive_flee_chance = clampf(passive_flee_chance * flee, 0.0, 1.0)
	reactive_flee_chance = clampf(reactive_flee_chance * flee, 0.0, 1.0)
	aggressive_flee_chance = clampf(aggressive_flee_chance * flee, 0.0, 1.0)
	defend_spam_chance = clampf(defend_spam_chance * lerpf(1.0, 2.0 * c.courage, strength), 0.0, 1.0)
	evade_reaction_time *= lerpf(1.0, 1.5 - c.nerves(), strength)
	var pause := lerpf(1.0, 1.5 - c.aggression(), strength)
	attack_pause_min *= pause
	attack_pause_max *= pause

## Un nivel 1-3 nunca sale de su zona: si la locomocion lo saco (persiguiendo, empujado), vuelve al
## borde y pierde la velocidad. Es la promesa que sostiene el techo calculable de cada zona. Del 4
## para arriba cruzan.
## El limite de aviso: al entrar a la franja se da vuelta hacia un punto del otro lado de la zona y
## no suelta la vuelta hasta llegar (o `ZONE_RETURN_TIMEOUT`). Volver solo hasta pasar la linea lo
## dejaba yendo y viniendo contra ella: lo que lo habia llevado (target, roam) lo llevaba de nuevo.
func _update_zone_return() -> void:
	if not _zoned() or zone_return_margin <= 0.0:
		_returning_to_zone = false
		return
	if not _returning_to_zone:
		if not ai_zone.contains(global_position, zone_return_margin):
			_returning_to_zone = true
			# Huyendo de la turba, el otro lado de la zona puede quedar pasando por el grande.
			_zone_return_point = _mob_flee_point() if _fleeing_mob() else _far_side_point()
			_zone_return_until = World.now() + ZONE_RETURN_TIMEOUT
		return
	var to := _zone_return_point - global_position
	to.y = 0.0
	if to.length() <= ZONE_RETURN_ARRIVE or World.now() >= _zone_return_until:
		_returning_to_zone = false

## Punto del otro lado de su zona respecto de donde esta, adentro del limite de aviso.
func _far_side_point() -> Vector3:
	# Margen infinito: la zona se achica a su centro.
	var center := ai_zone.clamp_inside(global_position, INF)
	var away := center - global_position
	away.y = 0.0
	var point := center + away * randf_range(ZONE_RETURN_FAR_MIN, ZONE_RETURN_FAR_MAX)
	return ai_zone.clamp_inside(point, zone_return_margin + ZONE_RETURN_DEPTH)

## Nivel 1-3 con zona: no la deja.
func _zoned() -> bool:
	return ai_zone != null and creature != null and creature.level < Creature.INSANE_LEVEL

func _keep_inside_zone() -> void:
	if ai_zone == null or creature == null or creature.level >= Creature.INSANE_LEVEL:
		return
	if ai_zone.contains(global_position):
		return
	global_position = ai_zone.clamp_inside(global_position, zone_margin)
	velocity.x = 0.0
	velocity.z = 0.0

func _sync_blackboard() -> void:
	blackboard.navigation_home_position = locomotion.home_position() if locomotion != null else global_position
	# Un 1-3 nacido en la franja de aviso vagaria alrededor de ella: su casa queda adentro del limite.
	if _zoned() and zone_return_margin > 0.0:
		blackboard.navigation_home_position = ai_zone.clamp_inside(blackboard.navigation_home_position,
				zone_return_margin + ZONE_RETURN_DEPTH)
	blackboard.sync_perception(perception)
	blackboard.combat_attacking = _any_attacking()
	blackboard.player_gesture_running = _player_read.is_gesture_running()
	blackboard.player_recovering = _player_read.is_recovering()
	blackboard.player_attack_rate = _player_read.attack_rate(pace_window)
	var reading_foe := _foe_read_target != null
	blackboard.foe_gesture_running = reading_foe and _foe_read.is_gesture_running()
	blackboard.foe_recovering = reading_foe and _foe_read.is_recovering()
	blackboard.foe_attack_rate = _foe_read.attack_rate(pace_window) if reading_foe else 0.0
	blackboard.combat_pace_scale = _pace_scale()
	blackboard.combat_next_attack_in = _attack_pause_left()

func _setup_limbo_backend() -> void:
	if _bt_player == null or not ClassDB.class_exists("BehaviorTree"):
		_limbo_ready = false
		return
	var tree := EnemyLimboTreeBuilder.build_combat_tree()
	if tree == null:
		_limbo_ready = false
		return
	_bt_player.set("agent_node", NodePath(".."))
	_bt_player.set("behavior_tree", tree)
	_bt_player.set("update_mode", 2)  # BTPlayer.UpdateMode.MANUAL
	_bt_player.set("active", true)
	_bt_player.call("restart")
	_limbo_ready = true

func _tick_limbo(delta: float) -> void:
	if not _limbo_ready or _bt_player == null:
		return
	blackboard.clear_intent()
	_bt_player.call("update", delta)

func _best_attack_state_for_range(distance: float) -> AIState:
	if _has_attack_at_distance(distance, AIState.ATTACK_MELEE) \
			and _state_allowed(AIState.ATTACK_MELEE):
		return AIState.ATTACK_MELEE
	if _has_attack_at_distance(distance, AIState.ATTACK_RANGED) \
			and _state_allowed(AIState.ATTACK_RANGED):
		return AIState.ATTACK_RANGED
	var approach := _best_approach_attack(distance)
	if approach != null:
		return _attack_state_for(approach)
	# Si el target invade la banda minima de un loadout solo-ranged, no existe un ataque legal ni
	# sirve acercarse. Conservar su unica familia hace que calcule el ring ranged y retroceda hacia el.
	if _has_attack_state(AIState.ATTACK_MELEE):
		return AIState.ATTACK_MELEE
	if _has_attack_state(AIState.ATTACK_RANGED):
		return AIState.ATTACK_RANGED
	return AIState.ATTACK_MELEE

func _active_attack_name() -> String:
	for attack in _attacks:
		if bool(attack.get("is_attacking")):
			return attack.name
	return "?"

func _active_attack_state() -> AIState:
	for attack in _attacks:
		if not bool(attack.get("is_attacking")):
			continue
		if attack is RangedAttack:
			return AIState.ATTACK_RANGED
		return AIState.ATTACK_MELEE
	return AIState.ATTACK_MELEE

func _fallback_state(desired: AIState) -> AIState:
	if _state_allowed(desired) and _state_legal_for_hostility(desired):
		return desired
	for fallback in [AIState.ROAM, AIState.GUARD, AIState.IDLE]:
		if _state_allowed(fallback) and _state_legal_for_hostility(fallback):
			return fallback
	return AIState.IDLE

func _state_allowed(state: int) -> bool:
	return (allowed_state_flags & (1 << state)) != 0

func _state_legal_for_hostility(state: int) -> bool:
	if hostility != Hostility.ULTRA_AGGRESSIVE:
		return true
	return not (state in [AIState.FLEE, AIState.HIDE, AIState.GUARD, AIState.ATTACK_GROUP])

## Todo cambio de estado de la IA pasa por aca. `reason` es el porque en una linea humana: queda en
## `ai_reason` y viaja en `ai_decision_changed` cuando el estado cambia de verdad.
func _change_state(next_state: AIState, reason := "") -> void:
	_explain(reason)
	if next_state == ai_state:
		return
	var old_state := ai_state
	ai_state = next_state
	ai_decision_changed.emit(old_state, next_state, ai_reason)

## Actualiza el porque sin cambiar de estado (encarar al ver, esperar quieto sin EVADE).
func _explain(reason: String) -> void:
	if reason != "":
		ai_reason = reason

func _effective_hostility() -> int:
	if _is_passive_provoked():
		return Hostility.AGGRESSIVE
	return hostility

func _is_passive_provoked() -> bool:
	return _base_hostility == Hostility.PASSIVE and World.now() < _passive_provoked_until

## Si el ultimo target murio (o ya se libero), lo olvida: ni lo busca ni lo persigue. Sin esto, al
## matarlo se quedaba buscandolo lo que le durara la memoria.
func _forget_dead_target() -> void:
	# Por id y no por referencia: una referencia a un nodo ya liberado no es confiable contra null.
	if _last_target_id == 0:
		return
	var last := instance_from_id(_last_target_id) as Node
	if is_instance_valid(last) and not _is_dead_node(last):
		return
	if not is_instance_valid(_forced_target) or _forced_target == last:
		_forced_target = null
	if not is_instance_valid(_current_target) or _current_target == last:
		_current_target = null
	_last_target_id = 0
	_search_plan.clear()
	if perception != null:
		perception.end_search()
	_explain("su target murio: lo olvida y vuelve a lo suyo")

## Player y enemigos tienen `health`; el que no lo tiene nunca cuenta como muerto.
static func _is_dead_node(node: Node) -> bool:
	var node_health := node.get(&"health") as Health
	return node_health != null and node_health.is_dead()

func _update_passive_memory() -> void:
	if _base_hostility != Hostility.PASSIVE or passive_remembers_attackers:
		return
	if World.now() < _passive_provoked_until:
		return
	_forced_target = null

func _memory_for_hostility(value: int) -> float:
	if perception == null:
		return 10.0
	match value:
		Hostility.PASSIVE:
			return perception.passive_memory
		Hostility.REACTIVE:
			return perception.reactive_memory
		Hostility.AGGRESSIVE:
			return perception.aggressive_memory
		Hostility.ULTRA_AGGRESSIVE:
			return perception.ultra_aggressive_memory
	return perception.aggressive_memory

func _flee_chance_for(value: int) -> float:
	match value:
		Hostility.PASSIVE:
			return passive_flee_chance
		Hostility.REACTIVE:
			return reactive_flee_chance
		Hostility.AGGRESSIVE:
			return aggressive_flee_chance
	return 0.0
