class_name MaceTuning extends WeaponTuning
## Tuning del Mazo (bóveda: Armas/Mazo). Instancia editable: data/mace_tuning.tres.
## Arma de más daño, más knockback, más lenta que la Espada (ver SwordTuning para
## el mismo patrón). Tamaños de hitboxes (cabeza, smash, launcher) viven como shapes
## en mace.tscn, igual que en sword.tscn.
##
## TODOS los golpes del Mazo son AttackSequence desde el 2026-08-06: los dos combos, las tres
## vueltas del X cargado terrestre, el ground pound aéreo y el launcher del Y terrestre. Los pasos,
## sus clips, su daño, su stun y lo que le hacen a la posición de los cuerpos viven en
## data/weapons/mace/attacks/, no acá. Lo que queda son los knobs que NO son la forma de una cadena:
## el input de carga, el force_dash (que no es un Mover), el shape del launcher y la caída recta del
## ground pound. Ver obsidian/Armas > Los combos tambien son datos.
##
## Reconstruido sobre el contrato Mover/Floater (obsidian/Plan Autoridad Vertical):
## el Y cargado aereo (caida diagonal + AOE + rebote balistico) no forma parte de este
## build porque depende de un "bouncer" que todavia no existe. En el aire, Y cargado
## cae al combo aereo normal, como cualquier cargado sin barra. Si el bouncer se
## implementa mas adelante, ese move se diseña de nuevo desde cero.

# ============================================================================
@export_category("Ataques normales (tap)")
# ============================================================================

@export_group("Combo terrestre (X X X)")
## La cadena entera como datos: swing, swing, smash. La rama por espera cuelga del paso 2 y
## reemplaza el smash único por dos smashes intermedios más el final (5 golpes). La ventana de
## encadene y el umbral de la rama viven adentro de la secuencia: son forma de la cadena, no
## personalidad del arma.
@export var ground_combo: AttackSequence

@export_group("Combo aereo (X X)")
## Los dos golpes aéreos: jab con el mango (sin push) y cabezazo con knockback. El empujón del
## segundo vive en el `enemy_push` de SU paso, no en el `push` genérico del arma: así el finisher
## aéreo se tunea sin arrastrar a ningún otro golpe.
##
## Sigue sin set aéreo propio — reusa los dos tramos del combo terrestre (ver bóveda Animacion Mazo).
@export var air_combo: AttackSequence

# ============================================================================
@export_category("Cargados (hold)")
# ============================================================================

@export_group("X cargado suelo — vueltas por nivel")
## Una AttackSequence por NIVEL de carga: índice 0 = nivel 1, índice 1 = nivel 2, etc. El nivel sale
## de cuánto se sostuvo (`charge_level`) recortado a las barras que alcanzan, así que cada entrada
## declara cuántas vueltas salen y cuáles congelan en vez de empujar.
##
## Es un array y no un campo por nivel porque el nivel ES un índice numérico: agregar un cuarto nivel
## es subir `max_charge_level` y agregar una entrada, sin tocar código.
##
## El sweet spot (llegar al nivel máximo real) viaja como `with_meter`, así que una entrada puede
## declarar vueltas extra con `repeat_with_meter` sin necesidad de otra secuencia.
@export var charged_x_level_sequences: Array[AttackSequence] = []
## Segundos sostenidos MÁS ALLÁ de hold_threshold que suman un nivel de carga.
@export var charge_level_step := 0.35
@export var max_charge_level := 3

@export_group("X cargado aereo — ground pound", "air_")
## El gesto entero como datos: la caída con AOE y —solo en sweet spot— la vuelta congelante que la
## remata. Esa vuelta es un paso con `repeat = 0` / `repeat_with_meter = 1`, o sea que solo existe
## acertando el sweet spot, sin un flag aparte.
@export var air_charged_x_sequence: AttackSequence
## Caída forzada del X cargado aéreo (ground pound). Escritura directa de vertical_velocity
## sancionada por el plan (obsidian/Plan Autoridad Vertical, fase F5): es una caida recta, no
## un arco balistico, y no depende del bouncer. NO es un Mover y por eso no vive en el perfil.
@export var air_smash_fall_speed := 22.0
## Segundos extra de airborne que pide el jugador al salir la vuelta congelante del sweet spot.
@export var air_freeze_extra_hang_time := 0.5

@export_group("Y cargado suelo — launcher", "ground_y_")
## El launcher entero como datos: un paso con `uses_vertical_hitbox`, cuyo AttackClip declara el
## recorte de animación y —en `hitbox_open` / `hitbox_close`— cuándo abre y cuánto dura la ventana
## vertical. Su perfil eleva SOLO al Enemy (Mover UP + Floater) en BEFORE_DAMAGE, o sea antes del
## daño, que es lo que hace que el Stun del mismo golpe ya lo vea en el aire y abra juggle. El slot
## del Player queda vacío a propósito: "eleva enemigos pero no al jugador" (bóveda Mazo).
##
## El shockwave del sweet spot es su SEGUNDO paso (`repeat = 0` / `repeat_with_meter = 1`): otra
## ventana vertical, más ancha y que eleva más. Soltar fuera de la ventana de sweet spot deja el
## launcher solo, sin necesidad de otra secuencia ni de un flag.
@export var ground_y_sequence: AttackSequence

@export_group("Y cargado aereo — caida diagonal + rebote", "air_y_")
## Caida diagonal con AOE que rebota a los dos cuerpos. Dos pasos: la caida (Mover FORWARD con
## `pitch_degrees` negativo, que corta al conectar por `advance_on_hit`, y manda al enemigo con un
## `enemy_push`) y el rebote del Player, que sale del `pusher` de su Mover — o sea el arco balistico
## de verdad, no un Mover lineal fingiendo uno.
##
## OJO, ESTO REABRE UNA DECISION DE LA BOVEDA: el move se habia BORRADO el 2026-07-21 porque
## dependia de un "bouncer" balistico que no existia y el contrato de armas prohibe fingir un arco
## con un Mover lineal. `MoverSettings.pusher` aparecio despues y es exactamente esa primitiva (la
## Espada ya la usa en su tap adelante + Y aereo), asi que el motivo del borrado ya no aplica. Los
## numeros de aca son un primer pase SIN JUGAR: el diseño del move sigue sin aprobarse.
##
## null = el gesto no existe y sostener Y en el aire cae al combo aereo normal, como estaba.
@export var air_y_sequence: AttackSequence
## Distancia del dash corto de alcance antes del launcher, en metros. Es un paso, no un dash ofensivo.
## Va por `force_dash` y no por un Mover del perfil, igual que el X cargado de la Espada.
@export var ground_y_dash_distance := 2.6
## Duracion del dash corto del Y terrestre, en segundos.
@export var ground_y_dash_duration := 0.12
## Tamano del hitbox del launcher terrestre, en metros (X/Y/Z).
@export var ground_y_launcher_size := Vector3(3.0, 2.0, 3.0)
## Si el launcher terrestre tambien hace dano ademas de elevar.
@export var ground_y_launcher_deals_damage := true
