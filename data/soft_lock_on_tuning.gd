class_name SoftLockOnTuning extends Resource
## Asistencia direccional de ataques, independiente del hard lock-on.

## Activa la seleccion automatica y la ayuda al comenzar ataques.
@export var enabled: bool = true
## Distancia maxima 3D al enemigo, en metros.
@export_range(0.1, 100.0, 0.1) var max_range: float = 24.0
## Apertura horizontal a cada lado del stick de movimiento, en grados.
@export_range(0.0, 180.0, 1.0) var half_angle: float = 60.0
## Tolerancia sobre/bajo el plano horizontal, en grados.
@export_range(0.0, 90.0, 1.0) var vertical_half_angle: float = 45.0
## Opacidad de la dona soft: 0 invisible, 0.25 al 25%, 1 como el hard.
@export_range(0.0, 1.0, 0.01) var reticle_opacity: float = 0.25
