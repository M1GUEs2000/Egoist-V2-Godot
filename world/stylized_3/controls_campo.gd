@tool
class_name ControlsCampo extends ControlsCombinadoV2
## El panel de COLOR del campo: exactamente [ControlsCombinadoV2] (zonas, manchon, puntas, brillo
## tramado), sin un solo knob de mas. Lo unico que cambia es a que materiales le escribe.
##
## El tamano del campo NO esta aca: vive en el nodo hermano `Campo/Area` ([ControlsAreaCampo]).
## Estan separados porque metidos en el mismo nodo el area quedaba al final de setenta propiedades
## heredadas y no habia forma de encontrarla en el inspector.

const CAMPO_GRASS_MEDIUM: ShaderMaterial = preload("res://world/stylized_3/cesped_campo.tres")
const CAMPO_GRASS_TALL: ShaderMaterial = preload("res://world/stylized_3/campo_grass_tall.tres")
const CAMPO_GROUND: ShaderMaterial = preload("res://world/stylized_3/campo_ground.tres")

## El padre cae a los materiales de `combinacion_v2/` cuando los arrays estan vacios, y eso
## escribiria sobre la escena 2. Aca el respaldo son los materiales propios del campo.
func _resolved_grass() -> Array[ShaderMaterial]:
	if grass_materials.is_empty():
		return [CAMPO_GRASS_MEDIUM, CAMPO_GRASS_TALL] as Array[ShaderMaterial]
	return grass_materials

func _resolved_ground() -> Array[ShaderMaterial]:
	if ground_materials.is_empty():
		return [CAMPO_GROUND] as Array[ShaderMaterial]
	return ground_materials
