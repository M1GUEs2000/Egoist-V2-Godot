class_name WaterContactTuning extends Resource
## Tuning de WaterContactMap: la captura desde arriba que le dice al agua a que distancia
## HORIZONTAL esta cada cosa que corta la superficie, para dibujar anillos alrededor.
## Lo visual de los anillos (grosor, separacion, velocidad, color) vive en el material del agua;
## aca va solo lo que define la captura y los anillos del Player.

## Lado (m) del cuadrado de agua que se captura, centrado en el Player. Fuera de el no hay anillos.
@export_range(8.0, 256.0) var area_size := 48.0
## Resolucion (texels por lado) de la captura. area_size / resolution = metros por texel:
## mas alto = anillos mas prolijos alrededor de cosas chicas, captura mas cara.
@export_range(32, 1024) var resolution := 192
## Distancia maxima (m) que mide el campo de distancia. Los anillos no llegan mas alla:
## ring_distance + foam_band del material tienen que entrar aca. Mas alto = pasada mas cara.
@export_range(0.5, 8.0) var max_distance := 2.5
## Cuanto (m) tiene que alejarse el Player del centro de la captura para recapturar.
## Bajo = recaptura seguido; alto = te acercas al borde del area antes de que se mueva.
@export_range(1.0, 128.0) var recenter_distance := 12.0
## Metros por ENCIMA de la superficie que cuentan como "corta el agua". Tiene que cubrir la
## altura de las olas (swell_height del material).
@export_range(0.05, 4.0) var slice_above := 0.6
## Metros por DEBAJO de la superficie que cuentan como "corta el agua". Mas alto = el fondo poco
## profundo de una playa tambien cuenta como orilla.
@export_range(0.05, 4.0) var slice_below := 0.6

@export_group("Player")
## Radio (m) del circulo que el Player ocupa en el agua: los anillos arrancan desde ahi.
@export_range(0.0, 2.0) var player_radius := 0.35
## Cuanto (m) por debajo de la superficie pueden estar los pies del Player y seguir haciendo
## anillos (metido en el agua hasta la cintura, etc.).
@export_range(0.0, 4.0) var player_wade_depth := 1.5
## Cuanto (m) por encima de la superficie pueden estar los pies y seguir haciendo anillos.
## Bajo: saltando ya no hace anillos.
@export_range(0.0, 2.0) var player_hover := 0.15
