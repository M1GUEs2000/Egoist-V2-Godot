class_name FusionSynergy extends Resource
## Una fila de la sinergia de combinacion (ver boveda: Sinergia de Combinacion): que gana el
## fusionado de dos cuerpos. Los porcentajes se acumulan sobre lo que ya traian los padres y se
## suman a lo que da el nivel. La tabla vive en `EcologyTuning.fusion_synergies`.

## Cuerpos de los padres, en cualquier orden.
@export var parent_a: PackedScene
@export var parent_b: PackedScene
## Cuerpo del fusionado. Null = moneda 50/50 entre los dos padres. Si una pareja tiene varias filas
## (veloz + fuerte: sale veloz o sale fuerte), se sortea la fila.
@export var result: PackedScene
## Vida maxima, en %.
@export_range(0.0, 100.0, 0.5, "suffix:%") var health := 0.0
## Velocidad de ataque (los mismos tiempos que escala el nivel), en %.
@export_range(0.0, 100.0, 0.5, "suffix:%") var speed := 0.0
## Armadura: % menos de dano recibido.
@export_range(0.0, 100.0, 0.5, "suffix:%") var armor := 0.0
## Dano de todos sus golpes (espada, proyectil, slam, agarre), en %.
@export_range(0.0, 100.0, 0.5, "suffix:%") var damage := 0.0
## Cuanto recibe el fusionado de lo que sube por nivel (1 = todo). Las parejas con una intermedia son
## fusiones imperfectas: sale el cuerpo de la otra, puro, con menos subida (Tutupa, 2026-11-05).
@export_range(0.0, 1.0, 0.01) var level_boost := 1.0

## Da alguna mejora: solo entonces es un hibrido de verdad y deja linaje.
func gives_bonus() -> bool:
	return health > 0.0 or speed > 0.0 or armor > 0.0 or damage > 0.0

func matches(a: PackedScene, b: PackedScene) -> bool:
	return (parent_a == a and parent_b == b) or (parent_a == b and parent_b == a)
