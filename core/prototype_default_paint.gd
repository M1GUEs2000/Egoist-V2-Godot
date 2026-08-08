class_name PrototypeDefaultPaint extends Node
## Componente hijo para piezas de Structures SIN WorldMembership (no tienen afiliacion de
## mundo). Pinta sus meshes de color verde plano (ver [[Colores de mundo]]).
## Piezas CON WorldMembership no llevan esto: ese modulo ya pinta su propio color via
## `paint_prototype_material`.

func _ready() -> void:
	var target := get_parent() as Node3D
	if target == null:
		return
	var material := World.prototype_material_v3(World.colors_tuning.prototype_none)
	World.paint_all_surfaces(target, material)
