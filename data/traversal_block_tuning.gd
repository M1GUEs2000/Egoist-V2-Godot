class_name TraversalBlockTuning extends Resource
## Tuning visual compartido por los bloques de traversal componibles.

## Radio a partir del cual el glow empieza a subir por proximidad al jugador.
@export var proximity_radius := 7.0
## Emision de reposo cuando el jugador esta lejos: casi apagado, solo se distingue el color.
@export_range(0.0, 4.0, 0.05) var glow_min_energy := 0.2
## Emision al estar encima del bloque: bien encendido. Con albedo apagado, este es el
## que hace que "prenda" al acercarse; subilo si el glow se ve debil.
@export_range(0.0, 4.0, 0.05) var glow_max_energy := 0.8
## Alcance en metros de la luz real que emite el bloque hacia el entorno (piso, paredes).
@export var light_range := 4.0
## Energia maxima de esa luz cuando el jugador esta encima. 0 = el bloque no ilumina nada
## (solo brilla su superficie por emision). Subilo si queres que tiña mas fuerte el entorno.
@export_range(0.0, 8.0, 0.1) var light_energy_max := 2.5

@export_group("Derrame hacia abajo")
## Cono de luz que cae del bloque al piso, uno por feature (cada uno con su color puro).
## Alcance en metros: hasta que altura de caida sigue marcando el suelo.
@export var down_light_range := 12.0
## Apertura del cono en grados. Chico = mancha concentrada; grande = derrame ancho y difuso.
@export_range(1.0, 80.0, 1.0) var down_light_angle_degrees := 30.0
## Energia del cono con el jugador lejos (fuera de proximity_radius). Igual que el resto del
## bloque, el derrame prende por proximidad: 0 = apagado hasta que el jugador se acerca.
@export_range(0.0, 8.0, 0.1) var down_light_min_energy := 0.0
## Energia del cono con el jugador encima.
@export_range(0.0, 8.0, 0.1) var down_light_max_energy := 3.0

@export_group("Particulas hacia abajo")
## Motas del color de la feature cayendo del bloque. Se leen en el aire aunque no haya piso debajo.
@export var particles_enabled := true
## Cantidad de motas vivas a la vez POR FEATURE. Subir con cuidado: es costo por bloque.
@export_range(0, 64, 1) var particle_amount := 10
## Cuanto vive cada mota en segundos. Junto con la velocidad define que tan lejos cae.
@export_range(0.1, 8.0, 0.1) var particle_lifetime := 1.6
## Velocidad de caida en m/s (gravedad simulada del emisor, no la del mundo).
@export var particle_fall_speed := 3.0
## Lado de cada mota en metros.
@export_range(0.01, 0.5, 0.01) var particle_size := 0.07

@export_group("Zarcillo al jugador")
# Una cinta POR FEATURE (con el color puro de esa feature) tendida desde su gajo hasta el jugador
# mientras esta dentro de proximity_radius: el bloque se estira para alcanzarlo. Conecta punta a
# punta apenas entra al radio; lo que sube con la proximidad es la intensidad, no el largo. Durante
# el hit_cooldown se apaga junto con el resto del glow (ver TraversalBlock._set_glow_off).
## Cinta hacia el jugador. Apagalo si el bloque se lee mejor solo con su glow y su derrame.
@export var tether_enabled := true
## Ancho de la tira de geometria, en metros. Es el TECHO del grosor: el afinado real lo talla el
## shader adentro de este ancho con tether_belly. Bajarlo es lo unico que ahorra overdraw de verdad.
@export_range(0.05, 2.0, 0.05) var tether_width := 0.5
## Cuantos tramos tiene la curva. Mas = serpenteo mas suave, mas vertices por cinta y por bloque.
@export_range(4, 64, 1) var tether_segments := 24
## Altura sobre el pie del jugador a la que apunta la cinta, en metros. Al centro del cuerpo lee
## mejor que a los pies.
@export var tether_player_offset_y := 1.0
## Intensidad de la cinta justo al entrar al radio (borde de proximity_radius). 0 = aparece de la
## nada al acercarte; subilo si queres que ya se vea desde lejos.
@export_range(0.0, 1.0, 0.05) var tether_min_intensity := 0.15
## Intensidad con el jugador encima del bloque.
@export_range(0.0, 1.0, 0.05) var tether_max_intensity := 1.0

## La cinta se topa con la geometria del nivel (World.LAYER_WORLD) en vez de atravesarla: si hay una
## pared entre el gajo y el jugador, muere contra la pared. Apagalo para que llegue siempre (y se
## ahorra un raycast por cinta y por frame).
@export var tether_blocked_by_walls := true
## Cuanto se retira la punta del punto de impacto, en metros, para que no z-fightee con la pared.
@export_range(0.0, 1.0, 0.01) var tether_wall_margin := 0.12

@export_subgroup("Serpenteo")
## Cuanto se sale la cinta de la linea recta bloque-jugador, en metros. 0 = cinta recta y tiesa.
@export_range(0.0, 4.0, 0.05) var tether_wave_amplitude := 0.55
## Cuantas ondas caben a lo largo de la cinta. Bajo = una S larga y perezosa; alto = rizado.
@export_range(0.1, 8.0, 0.1) var tether_wave_frequency := 1.3
## Velocidad a la que la onda recorre la cinta hacia el jugador, en radianes/segundo.
@export_range(0.0, 12.0, 0.1) var tether_wave_speed := 2.2

@export_subgroup("Forma y color")
## Grosor al centro, en fraccion del ancho de la tira. 1.0 = usa la tira entera.
@export_range(0.05, 1.0, 0.05) var tether_belly := 0.85
## Cuanto afila hacia las dos anclas. 1 = parejo; mas alto = panza gorda que se cierra de golpe.
@export_range(0.2, 6.0, 0.1) var tether_taper := 1.4
## Suavidad del contorno: lo que la hace difusa en vez de una banda recortada.
@export_range(0.001, 0.5, 0.005) var tether_edge_softness := 0.22
## Donde arranca el nucleo brillante, en fraccion del grosor LOCAL: asi se afina solo junto con la
## cinta y siempre queda orillado del color de borde.
@export_range(0.0, 1.0, 0.05) var tether_core_width := 0.45
## Cuanto pesa el nucleo sobre el color de borde. >1 lo empuja al bloom.
@export_range(0.0, 8.0, 0.1) var tether_core_gain := 2.2
## Multiplicador general de brillo de la cinta, a cualquier distancia.
@export_range(0.0, 8.0, 0.1) var tether_brightness := 1.8
## Cuanto MULTIPLICA ese brillo el estar encima del bloque. 1 = la cinta brilla igual de lejos que
## de cerca y lo unico que sube al acercarse es la opacidad; mas alto = se calienta y entra al bloom
## recien cuando llegas. Es el "prende al acercarse" de la cinta, hermano de glow_min/max_energy.
@export_range(1.0, 8.0, 0.1) var tether_proximity_gain := 3.0
## Desvanecido en el ancla del bloque, en fraccion del largo.
@export_range(0.0, 0.5, 0.01) var tether_fade_at_block := 0.06
## Desvanecido en el ancla del jugador. Suele ir mas alto que el del bloque: la cinta se disuelve
## antes de tocarlo en vez de clavarsele encima.
@export_range(0.0, 0.5, 0.01) var tether_fade_at_player := 0.22

@export_subgroup("Erosion")
## Velocidad del paneo del ruido a lo largo de la cinta, en UV/segundo. POSITIVO viaja del bloque al
## jugador (la energia que el bloque ofrece); negativo da vuelta la lectura y parece que absorbe.
@export_range(-4.0, 4.0, 0.05) var tether_flow_speed := 0.45
## Cuantas veces cabe el ruido sobre la cinta (X a lo largo, Y a lo ancho).
@export var tether_erosion_scale := Vector2(3.0, 1.0)
## Cuanto se come el ruido a la cinta. 0 = llena y pareja; 1 = hecha jirones.
@export_range(0.0, 1.0, 0.05) var tether_erosion_strength := 0.45
## Que tan blando es el borde de la erosion.
@export_range(0.01, 1.0, 0.05) var tether_erosion_softness := 0.45
## Frecuencia del ruido procedural. Bajo = manchones grandes; alto = grano fino.
@export_range(0.001, 0.2, 0.001) var tether_noise_frequency := 0.02

@export_group("Explosion al golpe")
## Estallido de motas del color del bloque cada vez que lo golpean. Una explosion por feature.
@export var burst_enabled := true
## Cantidad de motas por feature en cada golpe.
@export_range(0, 128, 1) var burst_amount := 24
## Velocidad de salida de las motas en m/s. Mas alto = explosion mas amplia.
@export var burst_speed := 7.0
## Gravedad que tira las motas al piso despues de estallar (m/s^2 del emisor, no la del mundo).
@export var burst_gravity := 9.0
## Cuanto vive cada mota del estallido, en segundos.
@export_range(0.1, 3.0, 0.1) var burst_lifetime := 0.6
## Lado de cada mota del estallido en metros.
@export_range(0.01, 0.5, 0.01) var burst_size := 0.12

@export_group("Glitch (gajo de world switch)")
# El gajo de la feature world switch no se pinta con un StandardMaterial3D como los demas: usa
# visual/traversal_glitch.gdshader y se rompe en bandas, como señal corrupta. Se ve SIEMPRE, no
# solo al golpear el bloque, asi que de lejos ya se lee "este te da vuelta el mundo".
## Fuerza del glitch con world_switch_speed = 0. Es el piso: todo bloque de world switch glitchea
## aunque su onda sea lenta. 0 = sin glitch (el gajo queda liso, como cualquier otra feature).
@export_range(0.0, 4.0, 0.05) var glitch_base_force := 1.0
## El "cada cuanto": cada cuantas unidades de world_switch_speed cuenta un escalon de fuerza.
## Con 10, una onda de 60 m/s son 6 escalones.
@export_range(1.0, 100.0, 1.0) var glitch_speed_step := 10.0
## Cuanto suma cada escalon, en fraccion de la fuerza base. 0.1 = +10% por escalon.
## Ejemplo completo: base 1.0, escalon 10, +0.1 por escalon, onda de 60 m/s -> fuerza 1.6.
@export_range(0.0, 1.0, 0.01) var glitch_force_per_step := 0.1
## Techo de la fuerza: por rapida que sea la onda, el glitch no pasa de aca (a fuerza muy alta el
## gajo se desarma tanto que deja de leerse como bloque).
@export_range(1.0, 10.0, 0.1) var glitch_max_force := 4.0
## En cuantas bandas horizontales se parte el gajo. Alto = tiras finas; bajo = bloques gruesos.
@export_range(2.0, 64.0, 1.0) var glitch_band_count := 14.0
## Cuanto se corre de costado una banda rota, en metros (escala con el tamaño del bloque).
@export_range(0.0, 0.5, 0.005) var glitch_displace := 0.06
## Separacion de canales de color en las bandas rotas: el borde cromatico del glitch.
@export_range(0.0, 2.0, 0.05) var glitch_rgb_split := 0.5
## Que fraccion de las bandas ROTAS se pinta del color del mundo contrario, a fuerza 1 (la fuerza
## lo sube). El gajo de base lleva el color del mundo DESTINO, asi que esto deja ver por la grieta
## el mundo que estas pisando ahora: los dos lados peleando por la misma superficie.
## 0 = el gajo nunca cambia de color, solo se rompe la forma. Subilo si el glitch se ve monocromo.
@export_range(0.0, 1.0, 0.05) var glitch_color_bleed := 0.5
## Grosor de la franja teñida DENTRO de su banda. 1.0 = ocupa la banda entera; 0.75 = un 25% mas
## fina, recortada parejo arriba y abajo. Es cuanto se asoma el mundo actual, sin cambiar cuantas
## bandas se tiñen (eso es glitch_color_bleed) ni el grosor de las bandas (glitch_band_count).
@export_range(0.05, 1.0, 0.05) var glitch_fringe_thickness := 0.75
## Cuanto se apaga una banda rota (perdida de señal). 1 = se va a negro.
@export_range(0.0, 1.0, 0.05) var glitch_dropout := 0.45
## Patrones nuevos por segundo a fuerza 1: el "cada cuanto salta". La fuerza lo acelera.
@export_range(0.0, 60.0, 0.5) var glitch_churn := 12.0
## Que fraccion de las bandas se rompe a fuerza 1. Con fuerza alta se rompen casi todas.
@export_range(0.0, 1.0, 0.05) var glitch_band_activity := 0.35
## Densidad de las scanlines a lo largo del cuerpo.
@export_range(0.0, 80.0, 1.0) var glitch_scanline_density := 30.0
## Cuanto oscurecen las scanlines. 0 = sin scanlines.
@export_range(0.0, 1.0, 0.05) var glitch_scanline_strength := 0.25
## Velocidad a la que las scanlines recorren el cuerpo hacia arriba.
@export_range(-10.0, 10.0, 0.1) var glitch_scanline_scroll := 2.0

@export_group("Flecha de direccion (bloque verde)")
## Largo de la vara, en metros, pegada a la cara -Z del bloque.
@export var arrow_shaft_length := 0.6
## Radio de la vara.
@export_range(0.01, 0.3, 0.01) var arrow_shaft_radius := 0.05
## Largo de la punta (cono).
@export var arrow_head_length := 0.35
## Radio de la base del cono.
@export_range(0.05, 0.5, 0.01) var arrow_head_radius := 0.16
## Transparencia de la flecha: 0 invisible, 1 solida.
@export_range(0.0, 1.0, 0.05) var arrow_alpha := 0.55

@export_group("Trayectoria de preview (bloque rojo/verde)")
## Fuente real de gravedad y frenado de momentum para la parabola de preview: se lee en vivo
## (gravity, move_speed, momentum_bleed_seconds_per_unit, momentum_bleed_air), asi que si se
## destunea el player el preview no se desincroniza. Default apunta al recurso real del juego.
@export var player_tuning: PlayerTuning = preload("res://data/player_tuning.tres")
## Radio del tubo que dibuja la trayectoria.
@export_range(0.01, 0.3, 0.01) var trajectory_line_radius := 0.04
## Transparencia de la trayectoria: 0 invisible, 1 solida.
@export_range(0.0, 1.0, 0.05) var trajectory_alpha := 0.45
## Cantidad de segmentos de la curva del launch (mas = mas suave, mas caro solo en editor).
@export_range(4, 64, 1) var trajectory_segments := 20
