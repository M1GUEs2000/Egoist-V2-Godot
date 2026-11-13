class_name MeshAfterimagesTuning extends Resource
## Todo lo tuneable de las siluetas que deja el Player al gastar meter (ver
## visual/mesh_afterimages.gd). Agrupado por decision, no por tipo de dato.
##
## El sweet spot NO tiene su propio bloque de valores: son ESCALAS sobre los de abajo. Un segundo
## juego de knobs se desincroniza al primer retuneo — mismo criterio que la variante RT de los taps,
## que es un porcentaje y no otro perfil (ver la boveda, Armas > La variante RT es un porcentaje).

@export_group("Color")
## Color de la silueta. Arranca en el mismo magenta que `SwordTrailTuning.meter_tint`, el canal que
## ya dice "este golpe costo barra" mientras el golpe sale: las siluetas y el arco de la hoja salen
## del mismo gesto, asi que salen del mismo color y se leen como una sola cosa.
@export var tint := Color(0.93333334, 0.0, 0.3529412)
## La cola sale en BANDAS de dos colores en vez de un color plano. Cada silueta nace con un color
## fijo que sale de su lugar en la tanda —no de su edad— asi que el gradiente se lee a lo largo del
## recorrido y cada silueta conserva el suyo hasta apagarse. Apagado por default: un perfil que no
## lo pida se ve exactamente igual que antes.
@export var gradient_enabled := false
## El segundo color de la banda. Es una COPIA del valor, no una lectura de su fuente: un perfil que
## leyera la constante no se podria sacar de la familia despues (misma regla que `tint`, ver la
## boveda, Afterimages > Dos colores).
@export var gradient_tint := Color(0.101960786, 0.8509804, 1.0)
## Cuantas siluetas tarda el color en ir de `tint` a `gradient_tint`. Va y VUELVE: con 3 son tres
## siluetas para llegar y otras tres para volver, o sea bandas de seis. Es un largo en SILUETAS, no
## en tiempo — bajar `snapshot_interval` hace las bandas mas finas sin tocar esto.
@export_range(1, 16, 1, "suffix:siluetas") var gradient_span := 3
## Multiplicador general del color. Por encima de 1 entra al bloom del mundo (su umbral HDR es 1.0).
@export_range(0.0, 8.0, 0.05) var brightness := 1.6
## Hace que las siluetas nuevas nazcan segun la energia restante enviada por su fuente. En el
## bloque de sprint es 1 al tocarlo y baja durante `sprint_block_boost_duration`.
@export var brightness_follows_source := false
## Hace que cada silueta nazca con `brightness` y pierda energía durante su propio fade.
@export var brightness_fade_enabled := false
## Brillo final como fraccion del inicial, tanto para el drenaje de fuente como para el fade local.
@export_range(0.0, 1.0, 0.05) var brightness_end_scale := 0.25
## Cuanto MAS brilla el contorno que el cuerpo. Es el knob principal de "se ve la silueta".
@export_range(0.0, 8.0, 0.05) var rim_boost := 1.4
## Cuanto se cierra el contorno sobre la silueta. Mas alto = anillo mas fino y pegado al borde.
@export_range(0.1, 8.0, 0.1) var fresnel_power := 2.0
## Cuanto del CUERPO se ve, con el borde siempre a full. 0 = cascara hueca, 1 = silueta llena.
## Por encima de ~0.4 deja de leer como fantasma y empieza a leer como una copia opaca del player.
@export_range(0.0, 1.0, 0.01) var body_fill := 0.22

@export_group("Ritmo")
## Cuanto tiempo se siguen sacando poses desde que el gesto arranca. Un gesto que dura mas que esto
## deja de dejar siluetas antes de terminar; uno mas corto las deja hasta el final.
@export_range(0.0, 1.5, 0.01, "suffix:s") var active_time := 0.26
## Cada cuanto se congela una pose. Es el knob de COSTO: cada snapshot hornea la malla desde la GPU
## y eso puede frenar el RenderingServer un instante. Bajarlo mucho es lo unico caro que hay aca.
@export_range(0.01, 0.4, 0.005, "suffix:s") var snapshot_interval := 0.05
## Cuanto tarda una silueta en apagarse del todo. Mas largo = cola mas presente detras del jugador.
@export_range(0.05, 2.0, 0.01, "suffix:s") var fade_time := 0.34
## Techo duro de siluetas vivas a la vez. Al pasarse muere la mas vieja. Es el presupuesto, no el
## look: con el ritmo de arriba nunca se toca, y existe para que un encadenado raro no lo reviente.
@export_range(1, 64, 1) var max_ghosts := 16

@export_group("Sweet spot")
## El escalon extra cuando el cargado se solto dentro de la ventana perfecta (ver [[Sweet Spots]]).
## Todo lo de este grupo son MULTIPLICADORES sobre los valores de arriba: 1.0 = igual que un gesto
## pago normal.
@export var sweet_spot_enabled := true
## Cuanto mas brilla la silueta entera. Es lo primero que se toca si el escalon no se nota.
@export_range(0.5, 6.0, 0.05) var sweet_spot_brightness_scale := 1.9
## Cuanto mas brilla el CONTORNO por encima del cuerpo. Sube el borde sin encender la panza, que es
## lo que mantiene la lectura de silueta en vez de mancha.
@export_range(0.5, 6.0, 0.05) var sweet_spot_rim_scale := 1.6
## Estira la ventana de snapshots: mas siluetas en la cola.
@export_range(0.5, 3.0, 0.05) var sweet_spot_active_time_scale := 1.0
## Achica el intervalo entre poses: siluetas mas juntas. OJO, es el multiplicador del COSTO — a 0.5
## se hornea el doble de veces.
@export_range(0.25, 1.0, 0.05) var sweet_spot_interval_scale := 1.0

@export_group("Offset lateral")
## Desplazamiento lateral (en metros, sobre el eje X horizontal del Player) con el que nacen las
## siluetas respecto a la malla original. 0 = nacen en el lugar del cuerpo; > 0 = salen corridas a
## los costados (izquierda y derecha).
@export_range(0.0, 3.0, 0.01, "suffix:m") var lateral_offset := 0.0
## Si es true y `lateral_offset > 0`, cada snapshot genera el par a ambos lados (izquierda y derecha)
## a la vez, con fases opuestas del gradiente para que se lean ambos colores desde el primer frame.
@export var lateral_both_sides := true
## Velocidad lateral (m/s) a la que las siluetas se abren hacia los costados mientras se apagan.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var lateral_drift_speed := 0.0
