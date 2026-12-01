class_name SwordTuning extends WeaponTuning
## Tuning de la Espada (ex SwordWeapon.cs). Instancia editable: data/sword_tuning.tres.
## Los tamaños de los hitboxes (hoja, disco aéreo, vertical) viven como shapes en
## sword.tscn, igual que la cápsula del player.
##
## Organizacion del inspector: una CATEGORIA por tipo de ataque (normales, cargados, taps),
## un GRUPO por golpe y un SUBGRUPO por tramo (suelo/aire) con los perfiles Mover/Floater de
## cada cuerpo. Un perfil solo mueve/cuelga a su dueno: si un golpe toca a los dos, hay dos
## campos (Player y Enemy); si solo toca a uno, hay uno solo. Ver obsidian/Mover y Floater.
##
## TODOS los ataques especiales —taps direccionales de X y de Y, cargados de Y— tienen UN
## AttackMovementProfile por GESTO (gesto x tramo) con todo lo que le hace a la posicion de los
## cuerpos, en vez de Movers y Floaters sueltos. La variante RT vive adentro como porcentajes sobre
## esa misma base, no como un perfil aparte. Debajo de cada gesto quedan los knobs de coreografia e
## input (ventana, vueltas, dano RT), que si siguen teniendo su valor propio porque no son posicion.
## Ver data/attack_movement_profile.gd.
##
## Un slot vacio dentro de un perfil es una decision legitima y visible ("este golpe no mueve a
## nadie"), asi que agregar o sacar movimiento de un especial se hace en el inspector, sin tocar
## codigo. El unico que NO lleva perfil es el X cargado, que mueve con force_dash y no con un Mover.
##
## Los COMBOS tambien son datos: un AttackSequence por cadena, con un AttackStep por golpe. Cada
## paso lleva su propio perfil de movimiento, asi que "el Mover sale en el tercer golpe" se declara
## en el inspector — era lo unico que faltaba para que la coreografia de una cadena dejara de ser
## codigo. Ver data/attack_sequence.gd.

# Los gizmos de los golpes se prenden y apagan en juego con el menu F2 (ui/hitbox_debug_menu.gd);
# el viejo `debug_show_hitboxes` de este tuning se saco para que no hubiera dos llaves.

# ============================================================================
@export_category("Combo: aviso de rama de espera")
## Estallido one-shot al entrar en una rama de espera, incluidas las esperas anidadas.
@export var wait_branch_vfx_scene: PackedScene = preload("res://visual/vfx_sweetspot_activate.tscn")
## Posicion del aviso respecto de los pies del Player, en metros y ejes de mundo.
@export var wait_branch_vfx_offset := Vector3(0.0, 1.0, 0.0)
## Escala uniforme del aviso; 2 replica el estallido del checkpoint.
@export_range(0.1, 5.0, 0.05) var wait_branch_vfx_scale := 2.0
## Intensidad HDR del aviso; controla el brillo y el bloom.
@export_range(0.0, 10.0, 0.1) var wait_branch_vfx_emission := 6.0
## Color del aviso si el tap que abre la rama es X.
@export var wait_branch_vfx_x_color := Color.WHITE
## Color del aviso si el tap que abre la rama es Y.
@export var wait_branch_vfx_y_color := Color.RED

@export_category("Hojas: light (X) y heavy (Y)")
# ============================================================================
## Todo lo que sale de X (combo, taps direccionales, cargado, X + salto) pega con la hoja LIGHT; todo
## lo que sale de Y, con la HEAVY. El TAMAÑO de cada hoja es su shape en sword.tscn
## (BladeHitbox/CollisionShape3D = light, BladeHitbox/HeavyCollisionShape3D = heavy); aca van el
## dano y la velocidad. La hoja se elige en cada press y se aplica al empezar el paso siguiente, asi
## que un Y a mitad de un combo de X cambia de hoja recien en el golpe que dispara.

@export_group("Light (X)", "light_")
## Multiplicador del dano de cada golpe de X (1 = el dano del paso tal cual).
@export_range(0.0, 3.0, 0.05) var light_damage_scale := 0.8
## Bono % de velocidad de los ataques de X: acorta pasos, ventanas de encadene y recovery.
## 0 = la velocidad de los datos; 20 = un 20 % mas rapido.
@export_range(-80.0, 200.0, 1.0, "suffix:%") var light_speed_bonus := 20.0

@export_group("Heavy (Y)", "heavy_")
## Multiplicador del dano de cada golpe de Y.
@export_range(0.0, 3.0, 0.05) var heavy_damage_scale := 1.4
## Bono % de velocidad de los ataques de Y. Negativo = mas lento.
@export_range(-80.0, 200.0, 1.0, "suffix:%") var heavy_speed_bonus := -40.0
## Tinte de la slash card de cada golpe de Y (la de X sale con el color de su escena).
@export var heavy_slash_tint := Color(1.0, 0.3, 0.3)
## Opacidad de la slash card de Y (la de X es la de su escena, 0.09).
@export_range(0.0, 1.0, 0.01) var heavy_slash_opacity := 0.18
## Multiplicador de los frames de hitstop del push de Y (antes y despues), sobre los de PlayerTuning
## que usa el push de X.
@export_range(0.0, 5.0, 0.05) var heavy_push_hitstop_scale := 2.0

# ============================================================================
@export_category("Ataques normales (tap)")
# ============================================================================

@export_group("Combo terrestre (X X X X)")
## La cadena entera declarada como datos: los cuatro golpes con su clip, su duracion, su dano y su
## movimiento, mas la rama de espera que convierte los golpes 3-4 en vueltas. Ver
## data/attack_sequence.gd. La ventana de encadene y el umbral de la rama viven adentro, no aca:
## son forma de la cadena, no personalidad del arma.
@export var ground_combo: AttackSequence

@export_group("Combo terrestre Y (Y Y Y Y)")
## La cadena terrestre del boton Y (heavy). null = usa `ground_combo`.
@export var heavy_ground_combo: AttackSequence

@export_group("Combo aereo (X X X)")
## La cadena aerea como datos, con sus DOS ramas de espera: tras el golpe 1 se va a vueltas
## (X espera X X) y tras el golpe 2 al plunge (X X espera X). Los Movers del spike, del hop y del
## plunge viven dentro del AttackMovementProfile del paso que los emite, no sueltos aca: el beat de
## la cadena en el que sale un recorrido es justamente lo que un paso puede expresar y un campo
## suelto no. Ver data/attack_sequence.gd.
@export var air_combo: AttackSequence

@export_group("Combo aereo Y (Y Y Y)")
## La cadena aerea del boton Y (heavy). null = usa `air_combo`.
## Golpe unico de Y neutro en el aire.
@export var tap_neutral_y_air_sequence: AttackSequence

@export_subgroup("Hitbox del finisher aereo")
## Estira el hitbox del hachazo aereo mientras dura ese golpe: alarga la capsula de la hoja a lo
## largo de su eje, extendiendo el alcance del corte (el disco aereo ya no existe: en aire golpea
## la hoja real). 1 = sin estirar. Aplica al finisher (X X X), al plunge (X X espera X) y al tap
## atras + Y aereo, que comparten coreografia; no afecta a los otros golpes.
@export var air_finisher_hitbox_v_scale := 1.5

@export_subgroup("Impacto aereo — Floater")
## Hold del ENEMIGO al conectarle un golpe aereo NORMAL (no cargado): lo suspende en el aire
## mientras dura el juggle, simetrico al air_hit_player_floater de WeaponTuning. Es un hold PURO
## sin recorrido (request_float), no un Mover. Cada golpe renueva el tiempo (el Floater usa max),
## asi el enemigo queda "pegado" durante el combo y cae al dejar de golpearlo. Sin esto, pegarle
## en plena caida no lo frena (solo lo sostenia el launcher/hang, ya vencido). fall_scale 0 =
## hold total (vertical en 0); subirlo lo deja hundirse. duration 0 = desactiva el hold.
## Ver combat/floater.gd y obsidian/Plan Autoridad Vertical. Pendiente de tunear jugando.
@export var air_hit_enemy_floater: FloaterSettings

# ============================================================================
@export_category("Cargados (hold)")
# ============================================================================

@export_group("X cargado suelo — corte pasante", "ground_charged_x_")
## El gesto de un paso. Su `player_travel` es el recorrido: FORWARD, corta en DISTANCE|WALL y con
## `maintain_animation` para quedar congelado en la pose de Sword_Dash mientras dura. NO es el
## force_dash: atraviesa a TODOS los enemigos del camino (le pega una vez a cada uno) y termina donde
## se acaba la distancia o donde choca con una pared.
@export var ground_charged_x_sequence: AttackSequence
## Sweet spot: segundos que cada enemigo golpeado espera stuneado antes de salir disparado. El timer
## es de cada enemigo y arranca cuando lo golpeaste, así salen en el orden en que los cortaste.
@export_range(0.0, 2.0, 0.05) var ground_charged_x_sweet_launch_delay := 0.4
## Sweet spot: el recorrido con el que sale disparado cada enemigo (UP, 5 m). Sale con el humo del
## push detrás mientras dura.
@export var ground_charged_x_sweet_launch: MoverSettings
## Sweet spot: el stun del LAUNCHER, el que le entra ya en el aire al salir disparado. Es el que pone
## la animación de launcher (stun aéreo, acostado); `airborne` es cuánto dura el vuelo stuneado.
## El stun del corte, antes de salir, dura exactamente `ground_charged_x_sweet_launch_delay`.
@export var ground_charged_x_sweet_launch_stun: StunSettings

@export_group("X cargado aereo — SIN sweet spot", "charged_x_")
## El X cargado AEREO SIN sweet spot (el de suelo es `ground_charged_x_sequence`): solo el recorrido.
## Un paso cuyo `player_travel` es el dash (pose de Sword_Dash congelada con `maintain_animation`);
## con `tracking` en la secuencia persigue al objetivo hard o soft. Le pega al primer enemigo.
@export var charged_x_sequence: AttackSequence

@export_group("X cargado aereo — CON sweet spot", "charged_x_sweet_")
## El X cargado AEREO CON sweet spot: el mismo tipo de recorrido, con su propio paso y su propio
## Mover. null = el sweet spot usa `charged_x_sequence`.
@export var charged_x_sweet_sequence: AttackSequence

@export_group("X cargado aereo — Stab_State (sweet spot)", "stab_")
## Al conectar el sweet spot aereo el Player se CLAVA al enemigo (Stab_State): quedan pegados, caen
## juntos y los inputs cambian a cuatro salidas (salto, X, atras + X, adelante + X). El stab NO hace
## daño: lo hacen el salto y los ataques que salen de el. false = el sweet spot es solo el recorrido.
@export var stab_enabled := true
## Segundos que el Floater sostiene a los dos al clavarse. Despues caen juntos con gravedad normal.
@export_range(0.0, 2.0, 0.05) var stab_float_duration := 0.3
## Escala de caida de ese Floater (0 = quietos, 1 = gravedad normal).
@export_range(0.0, 1.0, 0.05) var stab_float_fall_scale := 0.1
## Segundos pegados. Al vencer, el Player se suelta solo con un enemy bounce (el de PlayerTuning).
@export_range(0.1, 5.0, 0.05) var stab_duration := 1.0
## Metros entre el Player y el centro del enemigo mientras estan pegados (debajo de 0.8 se solapan).
@export_range(0.0, 3.0, 0.05) var stab_gap := 0.9
## Distancia de la camara al Player mientras dura el stab, en metros. Entra y sale con
## `event_zoom_blend_time` del CameraTuning. 0 = sin zoom.
@export_range(0.0, 40.0, 0.5) var stab_camera_distance := 10.0
## Altura del punto de mira sobre los pies del Player durante el stab (1.0 = la pelvis).
@export_range(0.0, 3.0, 0.05) var stab_camera_focus_height := 1.0
## Que tan alineado tiene que estar el stick con el enemigo para leer adelante/atras + X (producto
## punto: 1 = exacto, 0 = cualquier cosa del semiplano).
@export_range(0.0, 1.0, 0.05) var stab_direction_dot := 0.5
## Salto: potencia del rebote de wall jump (100 = el maximo del wall jump).
@export_range(0.0, 200.0, 5.0) var stab_jump_power_percent := 100.0
## Salto con stick: angulo de salida sobre el horizonte, hacia donde apunta el stick.
@export_range(0.0, 90.0, 1.0) var stab_jump_angle := 45.0
## Salto con stick neutro: angulo de salida (90 = derecho para arriba).
@export_range(0.0, 90.0, 1.0) var stab_jump_neutral_angle := 90.0
## Salto: golpe al enemigo al despegarse (`damage` es el daño). Sale antes del empujon.
@export var stab_jump_stun: StunSettings
## Salto: empujon del enemigo, hacia el lado contrario del salto (con stick neutro, hacia afuera).
@export var stab_jump_enemy_push: PushSettings
## Atras + X (alejandose del enemigo): spike, el mismo remate hacia abajo del tercer golpe del combo
## aereo. X solo sigue con el combo aereo desde el golpe A.
@export var stab_back_x_sequence: AttackSequence
## Adelante + X (hacia el enemigo): lo saca hacia arriba y adelante con el push de tap atras + Y aereo.
@export var stab_forward_x_sequence: AttackSequence

@export_group("X cargado — hitbox (suelo y aire)", "charged_x_")
## Radio del hitbox y del barrido que acompañan al recorrido (lo comparten el X cargado de suelo y
## los dos aereos).
@export var charged_x_dash_hit_radius := 1.1

@export_group("Launcher vertical", "ground_charged_y_")
## Secuencia del launcher usada por la sonda de animaciones. Declara el recorte de Sword_Launcher, su ventana
## vertical y el perfil que eleva Player y Enemy; el Enemy sale BEFORE_DAMAGE para abrir el juggle.
@export var ground_charged_y_sequence: AttackSequence

@export_subgroup("Hitbox", "ground_charged_y_")
## Si el launcher cobra daño ademas de elevar. Apagarlo lo deja como puro abre-juggle.
@export var ground_charged_y_deals_damage := true

@export_group("Ataque X + Salto — launcher", "x_jump_")
## Launcher propio (clip, Movers de Player y Enemy y stun) que nacio del Y cargado de suelo y se tunea
## aparte. No tiene sweet spot: `with_meter` lo prende RT, que aplica los bonos
## `rt_*` del perfil y los pasos que la secuencia declara con `repeat_with_meter`.
@export var x_jump_sequence: AttackSequence

@export_subgroup("Coreografia e input", "x_jump_")
## Segundos que puede llegar el salto despues de X para que salga el gesto. Solo cuenta X primero y
## desde el suelo; salto primero es un salto normal. 0 desactiva el gesto.
@export var x_jump_window := 0.15
## Barras que cuesta mantener RT al salir el gesto. Sin barra sale igual, sin los extras de RT.
@export_range(0.0, 5.0, 0.05) var x_jump_meter_cost := 0.5

@export_group("Cargados — variantes del menu de pausa")
## Lo que el menu de pausa ofrece para cada cargado, ademas de "Actual" (el de arriba). Una variante
## es solo su secuencia: corre por el runner con `with_meter` = sweet spot, asi que el premio se
## declara en ella con `repeat_with_meter` (p.ej. el Proyectil: un disparo, dos con sweet spot).
## Cobra la misma barra que el cargado "Actual" de su boton. Ver SwordMove.
@export var charged_x_ground_options: Array[SwordMove] = []
@export var charged_x_air_options: Array[SwordMove] = []

@export_group("Dash — X cargado del menu de pausa", "dash_")
## Tipo "Dash" del X cargado: el mismo recorrido que el Actual (secuencias con choreography
## `ground_charged_x_dash` / `air_charged_x_dash`), con sus propios sweet spots.
## SUELO con sweet spot: a cada enemigo cortado, tantos segundos despues de su corte, le caen
## `dash_ground_sweet_slashes` slashes seguidos.
@export_range(0.0, 2.0, 0.05, "suffix:s") var dash_ground_sweet_delay := 0.4
@export_range(1, 20, 1) var dash_ground_sweet_slashes := 5
## Daño de cada uno de esos slashes, sobre el daño del corte.
@export_range(0.0, 2.0, 0.05) var dash_ground_sweet_slash_damage_scale := 0.2
## Segundos entre slash y slash (0 = todos en el mismo frame).
@export_range(0.0, 0.3, 0.01, "suffix:s") var dash_ground_sweet_slash_interval := 0.03
## AIRE con sweet spot: veces que el Player atraviesa al enemigo (cada pasada pega). Con un numero
## par termina del lado donde empezo, frente al enemigo.
@export_range(1, 10, 1) var dash_air_sweet_passes := 4
@export_range(0.02, 0.5, 0.01, "suffix:s") var dash_air_sweet_pass_time := 0.08
## Metros que el Player se pasa del centro del enemigo hacia cada lado en cada pasada.
@export_range(0.5, 6.0, 0.1, "suffix:m") var dash_air_sweet_overshoot := 2.5
## Floater del Player al terminar las pasadas (gravedad `dash_air_sweet_end_fall_scale`).
@export_range(0.0, 2.0, 0.05, "suffix:s") var dash_air_sweet_end_float := 0.3
@export_range(0.0, 1.0, 0.05) var dash_air_sweet_end_fall_scale := 0.1

## Y cargado de tierra y aire: comparte el tajo recto del X Proyectil, doble con sweet spot.
@export var charged_y_projectile_sequence: AttackSequence

@export_group("Onda circular del combo terrestre", "ring_wave_")
## Escena de los pasos con `choreography = &"ring_wave"`. Su hitbox y su aspecto viven en la escena.
@export var ring_wave_scene: PackedScene
## Radio final del anillo, en metros.
@export_range(0.5, 30.0, 0.5, "suffix:m") var ring_wave_radius := 7.0
## Radio del anillo cuando lo suelta un paso con `slam` (el remate de `Y Y Y espera Y`), en metros.
@export_range(0.5, 30.0, 0.5, "suffix:m") var ring_wave_slam_radius := 3.5
## Segundos que tarda en llegar a ese radio.
@export_range(0.05, 3.0, 0.05, "suffix:s") var ring_wave_duration := 0.45
## Daño a cada enemigo que alcanza. El stun reutiliza el `stun` de la Espada.
@export var ring_wave_damage := 4.0
## Altura del centro del anillo sobre los pies del Player, en metros.
@export var ring_wave_height := 1.0

# ============================================================================
@export_category("Taps direccionales (lock-on)")
# ============================================================================

@export_group("Extension de espada")
## Estocada de adelante X, compartida entre tierra y aire.
@export var tap_extension_sequence: AttackSequence
## Largo desde la punta para X sin Meter e Y con Meter.
@export_range(0.1, 15.0, 0.1, "suffix:m") var extension_reach := 3.0
## Alcance para X con Meter.
@export_range(0.1, 15.0, 0.1, "suffix:m") var extension_x_rt_reach := 5.0
## Ancho y alto de la zona recta que golpea.
@export_range(0.1, 3.0, 0.05, "suffix:m") var extension_hit_width := 0.7
## Diametro visual del tubo azul.
@export_range(0.01, 0.2, 0.005, "suffix:m") var extension_tube_diameter := 0.1
## Segundos para pulsar X tras tocar la direccion hacia el objetivo.
@export var tap_forward_x_window := 0.15

@export_group("Estocada con estallido")
## Secuencia de atras X. El paso sin Meter empuja en diagonal y el pagado hacia arriba.
@export var tap_back_x_burst_sequence: AttackSequence
## Altura del estallido respecto a los pies.
@export_range(0.0, 3.0, 0.05, "suffix:m") var thrust_height := 1.0
## Distancia al centro del estallido hacia adelante.
@export_range(0.1, 5.0, 0.05, "suffix:m") var thrust_burst_offset := 1.45
## Radio de la explosion de la estocada.
@export_range(0.1, 3.0, 0.05, "suffix:m") var thrust_burst_radius := 1.1
## Estallido mostrado al abrir la ventana de dano.
@export var thrust_burst_vfx: PackedScene
## Segundos para pulsar X tras tocar la direccion opuesta al objetivo.
@export var tap_back_x_window := 0.15

@export_group("Taps Y aereos sin Meter")
## Golpe hacia adelante y arriba, con el jugador en el sitio.
@export var tap_back_y_air_stationary_sequence: AttackSequence
## Golpe recto hacia adelante, con el jugador en el sitio.
@export var tap_forward_y_air_stationary_sequence: AttackSequence

@export_group("Tap X direccional + RT — meter y brillo", "tap_x_meter_")
## Barras que cuesta combinar RT con tap adelante/atras + X. 0 desactiva el coste.
@export_range(0.0, 5.0, 0.05) var tap_x_meter_cost := 0.5
## Fogonazo aditivo del Player al pagar el gesto. Su duracion sale de la AttackSequence RT.
@export var tap_x_meter_flash_color := Color(1.0, 0.16, 0.015)
@export_range(0.0, 12.0, 0.1) var tap_x_meter_flash_energy := 5.0

@export_group("Tap X direccional — proyectil", "tap_x_meter_projectile_")
## Valores de vuelo y dano compartidos. Cada ataque que dispara define su launcher junto a sus
## propios perfiles; el proyectil no decide cuanto eleva al Enemy.
##
## La onda de corte que sale hoy (`visual/vfx_sword_slash.tscn`): un `Projectile` con `pierce`, su
## CollisionShape3D propio y la media luna procedural de `vfx_slash_wave.gdshader`.
## Va como PackedScene y no armada por codigo para cumplir el contrato de VFX del proyecto: cambiar
## el efecto es cambiar este campo, y su FORMA (tamano del hitbox, ancho del arco, color, brillo) se
## tunea abriendo la escena, no con campos duplicados aca.
@export var tap_x_meter_projectile_scene: PackedScene
## Velocidad del proyectil, en m/s.
@export var tap_x_meter_projectile_speed := 22.0
## Grados por segundo de homing hacia el target bloqueado. 0 = recto, que es lo que quiere una onda
## de corte: la direccion la elige el gesto y el jugador apunta con el.
@export var tap_x_meter_projectile_turn_rate := 0.0
## Daño del proyectil ofensivo. El stun reutiliza el `stun` de la Espada.
@export var tap_x_meter_projectile_damage := 3.0
## Segundos antes de destruir el proyectil si no impacta.
@export var tap_x_meter_projectile_lifetime := 1.5
## Escala de la escena del proyectil. 1 = el tamano con el que esta autorada.
@export_range(0.1, 4.0, 0.05) var tap_x_meter_projectile_scale := 1.0
## Avance y altura del origen respecto al Player, en metros.
@export var tap_x_meter_projectile_forward_offset := 1.1
@export var tap_x_meter_projectile_height := 1.0

@export_group("Tap Y adelante — avance con vuelta", "tap_forward_y_")
## El gesto entero como datos, UNO POR TRAMO. El paso trae el clip y su `movement`: el avance del
## Player hacia el objetivo con el Mover en FORWARD (el gesto ya fijo el facing al lockeado, asi que
## el perfil se clona y se orienta en runtime sin mutar el .tres).
##
## Partirlo en suelo y aire es lo que permitio matar el ULTIMO `arm_push` a mano de la Espada: el
## empujon solo sale en aire, y con un perfil unico para los dos tramos un `enemy_push` habria
## empujado tambien en piso. Ahora el del aire lo declara su propio paso. *(2026-07-30)*
@export var tap_forward_y_ground_sequence: AttackSequence
@export var tap_forward_y_ground_options: Array[SwordMove] = []

@export_subgroup("Coreografia e input", "tap_forward_y_")
## Segundos para pulsar Y despues de un tap que se acerca al objetivo lockeado. 0 desactiva
## el gesto. En aire usa el launcher invertido y ademas arma el push del Enemy.
@export var tap_forward_y_window := 0.15
## Barras que cuesta mantener RT al usar tap adelante + Y. Si no alcanza, conserva las 2 vueltas
## normales; pagando usa las 4 repeticiones declaradas por la AttackSequence aerea.
@export_range(0.0, 5.0, 0.05) var tap_forward_y_meter_cost := 0.5

@export_group("Tap Y atras — launcher / plunge", "tap_back_y_")
## SUELO: el gesto entero como datos, igual que ground_charged_y_sequence. Un paso con
## `uses_vertical_hitbox = true` corre por el mismo runner de secuencias (run_vertical_window_from_profile
## via AttackSequenceRunner), asi que el gesto queda auto_chain y el lock de input lo da
## is_gesture_locked() en vez de un candado propio. Sube al Enemy en BEFORE_DAMAGE dentro del perfil
## del paso, o sea antes del dano, que es lo que hace que el Stun del mismo golpe ya lo vea en el aire
## y el launcher abra juggle. El Player se queda, por eso su perfil deja el slot vacio.
##
## El perfil del paso trae ademas un `enemy_push`, y sale SIEMPRE: el primer golpe del gesto empuja
## hacia arriba con RT y sin RT. Lo que paga RT son los pasos extra que la secuencia declara con
## `repeat_with_meter`. Hubo un hook que le sacaba el push al perfil cuando el gesto no pagaba, y
## dejaba la variante gratis sin push Y sin recorrido (el `enemy_travel` es `only_floater`, que sobre
## un cuerpo parado en el piso no se ve): el gesto no hacia nada. *(2026-08-04)*
@export var tap_back_y_ground_sequence: AttackSequence

## AIRE: el plunge entero como datos. Un paso con el recorte del hachazo, y su `movement` hunde a los
## dos en WINDOW_END —arrancar la caida durante el swing sacaria al objetivo del alcance del propio
## golpe— alineando antes al enemigo a tu altura, que es lo que hace que se sienta "bajamos juntos".
## El estiramiento en V de los hitboxes lo pide el paso con `choreography = air_finisher`, igual que
## el finisher del combo aereo. *(2026-07-30)*
@export var tap_back_y_air_sequence: AttackSequence
@export var tap_back_y_ground_options: Array[SwordMove] = []
@export var tap_back_y_air_options: Array[SwordMove] = []

@export_subgroup("Coreografia e input", "tap_back_y_")
## Segundos para pulsar Y despues de un tap que se aleja del objetivo lockeado. 0 desactiva
## el gesto. Es gratis (no gasta barra): en suelo eleva solo al Enemy, en aire hunde a los dos.
@export var tap_back_y_window := 0.15
## Barras que cuesta la variante RT del launcher y del plunge (mantener meter_button al conectar).
## Sin barra ambos gestos salen igual; RT agrega los pasos que sus secuencias declaran con
## `repeat_with_meter`.
@export_range(0.0, 5.0, 0.05) var tap_back_y_ground_meter_cost := 0.5
