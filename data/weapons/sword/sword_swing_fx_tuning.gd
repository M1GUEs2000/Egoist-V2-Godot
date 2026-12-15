class_name SwordSwingFxTuning extends Resource
## Tuning del blur y las rayas del swing de la Espada (ver visual/sword_swing_fx.gd). Capa SOLO
## visual: no toca dano, timing ni hitbox. Cuando sale lo decide la ventana de dano del golpe, igual
## que la estela (SwordTrail.emit / stop).
##
## Port de la escena `TrailEspadas` de Espadas_Cristal.blend (TE_Viento_* y TE_Rayas_*). En Blender
## el swing va de x = 0 a 1 y `progress` avanza 1 cada 15 cuadros (0.5 s): aca las dos cosas se
## miden en `time_unit` segundos desde que el swing arranca.

## Segundos que vale una unidad de tiempo del swing (Blender: 15 cuadros a 30 fps = 0.5 s). Mas
## chico = todo nace y se apaga mas rapido.
@export_range(0.05, 2.0, 0.01, "suffix:s") var time_unit := 0.5

@export_group("Blur")
@export var blur_enabled := true
## El borde interno del blur arranca en la guarda + esta fraccion del largo de la hoja.
@export_range(0.0, 0.9, 0.01) var blur_inner_fraction := 0.12
## Cuanto pasa la punta el borde externo del blur, en metros.
@export_range(0.0, 0.5, 0.005, "suffix:m") var blur_tip_margin := 0.06
## Edad (en unidades de swing) que tarda un tramo en apagarse: age = (progress - x) / esto.
@export_range(0.05, 2.0, 0.01) var blur_life := 0.5
## Cuanto aclara lo que se ve atras (Blender: la mascara x 2.2).
@export_range(0.0, 6.0, 0.05) var blur_brightness := 2.2
## Deformacion de la imagen de atras (el pase de calor del compositor).
@export_range(0.0, 0.03, 0.0005) var blur_refract := 0.006
## Radio del desenfoque gaussiano, en fraccion del alto de pantalla.
@export_range(0.0, 0.03, 0.0005) var blur_radius := 0.0075
## Opacidad maxima del blur (antes de la trama Bayer).
@export_range(0.0, 1.0, 0.01) var blur_opacity := 0.92
## Cuanta trama Bayer lleva el blur: 1 = puntos duros puros, 0 = sin trama (alpha suave).
@export_range(0.0, 1.0, 0.01) var blur_dither_strength := 1.0
## Tamaño del punto de la trama, en pixeles (3 = el estandar de VFX del proyecto).
@export_range(1.0, 6.0, 1.0) var blur_dither_pixel_size := 3.0
## Cuanto se nubla el fondo ademas del gaussiano (nivel de mipmap extra).
@export_range(0.0, 5.0, 0.05) var blur_lod := 1.8
## Que tan finos son los bordes a lo ancho de la cinta: mas alto = se concentra en el centro.
@export_range(0.5, 5.0, 0.05) var blur_edge_power := 2.2

@export_group("Rayas")
@export var streaks_enabled := true
## Color de las rayas con la espada verde (X).
@export var streak_color_light := Color("#BEFF31")
## Color de las rayas con la espada rosa (Y).
@export var streak_color_heavy := Color("#FF1A8C")
## Brillo del color (emision). 1 = el color tal cual.
@export_range(0.0, 6.0, 0.05) var streak_energy := 1.0
## Haces de rayas, como fraccion del largo agarre->punta de la hoja vigente.
@export var streak_bands := PackedFloat32Array([0.41, 0.65, 0.89])
## Trazos por haz (minimo y maximo, al azar por swing).
@export_range(1, 12, 1) var streaks_per_band_min := 3
@export_range(1, 12, 1) var streaks_per_band_max := 5
## Corrimiento al azar del radio de cada trazo, en metros (+-).
@export_range(0.0, 0.5, 0.005, "suffix:m") var streak_radius_jitter := 0.1
## Ancho de cada trazo, en metros (minimo y maximo).
@export_range(0.005, 0.5, 0.005, "suffix:m") var streak_width_min := 0.045
@export_range(0.005, 0.5, 0.005, "suffix:m") var streak_width_max := 0.11
## Temblor de cada trazo: amplitud en metros y ondas a lo largo del trazo.
@export_range(0.0, 0.2, 0.001, "suffix:m") var streak_wobble_min := 0.007
@export_range(0.0, 0.2, 0.001, "suffix:m") var streak_wobble_max := 0.037
@export_range(0.0, 6.0, 0.05) var streak_wobble_freq_min := 1.0
@export_range(0.0, 6.0, 0.05) var streak_wobble_freq_max := 2.5
## Cada trazo arranca entre estos x del swing...
@export var streak_start := Vector2(0.0, 0.12)
## ...y termina entre estos.
@export var streak_end := Vector2(0.5, 0.8)
## Ningun trazo pasa la punta: su borde externo queda esto antes, en metros.
@export_range(0.0, 0.2, 0.005, "suffix:m") var streak_tip_clearance := 0.01
## Edad (en unidades de swing) que vive un tramo de raya: age = (progress - x) / esto.
@export_range(0.05, 2.0, 0.01) var streak_life := 0.32
## Cuanto rompe la cola como tinta: visible si age < 1 - esto * ruido.
@export_range(0.0, 1.0, 0.01) var streak_break := 0.55
## Ancho del centro negro de cada trazo (|2y-1| < core): uno al azar por trazo.
@export var streak_cores := PackedFloat32Array([0.0, 0.45, 0.6, 0.7, 0.75])
