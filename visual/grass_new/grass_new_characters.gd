@tool
class_name GrassNewCharacters extends Node
## Empuja las posiciones de los personajes al shader del cesped nuevo, para que las briznas se
## aparten al pasar. Port de CharacterManager.gd del demo 3D Pixel Art Grass de Dylearn (MIT).
##
## GDShader no soporta arrays dinamicos: el array del shader es de largo fijo (MAX_CHARACTERS) y
## las entradas sobrantes van en cero. Como el radio de esas entradas es 0, no desplazan nada --
## ese es el truco del original para simular un array de tamano variable.
##
## Dos desviaciones del original, ambas necesarias:
##  - Grupos: Egoist no tiene grupo "characters". El player entra a "player" y los enemigos a
##    "enemy", los dos en runtime (player.gd, enemy_base.gd), asi que los grupos son un export.
##  - Destino: el demo escribia en el material_override de UN MultiMeshInstance3D. Aca escribe
##    directo en los ShaderMaterial, para que N parches que comparten material se actualicen con
##    una sola pasada.

## Materiales del cesped nuevo que reciben las posiciones.
@export var grass_materials: Array[ShaderMaterial] = []
## Grupos de los que salen los personajes que aplastan el cesped.
@export var character_groups: Array[StringName] = [&"player", &"enemy"]
## Radio de desplazamiento, en metros, para los nodos que no declaran grass_displacement_size.
@export var default_displacement_size := 1.0
## Cada cuanto se refrescan las posiciones. Conviene un poco mas alto que el `framerate` del
## material (5.0): con personajes rapidos, si van iguales el desplazamiento deja estela escalonada.
@export var update_framerate := 10.0

## Largo del array `character_positions` del shader. Cambiarlo obliga a cambiar
## `const int character_count` en grass_new.gdshader.
const MAX_CHARACTERS := 64

var _positions: Array[Vector4] = []
var _timer := 0.0

func _ready() -> void:
	_positions.resize(MAX_CHARACTERS)
	_positions.fill(Vector4.ZERO)
	# Solo en juego: escribir parametros sobre un .tres desde el editor lo ensucia y Godot puede
	# terminar guardandolo. Ademas los grupos "player"/"enemy" se pueblan recien en runtime.
	set_process(not Engine.is_editor_hint())

func _process(delta: float) -> void:
	var frametime := 1.0 / maxf(update_framerate, 0.001)
	_timer += delta
	if _timer < frametime:
		return
	_timer -= frametime

	_positions.fill(Vector4.ZERO)
	var slot := 0
	for group in character_groups:
		for node in get_tree().get_nodes_in_group(group):
			if slot >= MAX_CHARACTERS:
				break
			var body := node as Node3D
			if body == null:
				continue
			# Duck typing: el que quiera su propio radio declara grass_displacement_size; el resto
			# usa el default. get() sobre una propiedad inexistente devuelve null, no revienta.
			var declared_size: Variant = body.get(&"grass_displacement_size")
			var size: float = declared_size if declared_size is float else default_displacement_size
			var pos: Vector3 = body.global_position
			_positions[slot] = Vector4(pos.x, pos.y, pos.z, size)
			slot += 1

	for material in grass_materials:
		if material != null:
			material.set_shader_parameter(&"character_positions", _positions)
