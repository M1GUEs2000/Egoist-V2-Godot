@tool
## El nodo que ponés en la escena: un área editable con puntos de control.
##
## Regenera la malla cuando cambian los datos, no cada frame. Regenerar en
## _process vuelve el editor inusable y es la causa más común de "Godot se me
## traba" con scripts @tool.
class_name AreaShape3D
extends Node3D

@export var data: AreaData:
	set(value):
		if data and data.changed.is_connected(rebuild):
			data.changed.disconnect(rebuild)
		data = value
		if data and not data.changed.is_connected(rebuild):
			data.changed.connect(rebuild)
		rebuild()

## Los nodos generados se marcan como hijos internos y NO se les pone `owner`,
## así que no se guardan en el .tscn. Es deliberado: la verdad son los datos, y
## la malla es una proyección regenerable. Mantiene el diff de git chico y hace
## imposible que alguien edite la malla a mano y crea que eso sobrevive.
## Si preferís que se guarden, poné owner = get_tree().edited_scene_root acá.
@export var generate_collision: bool = true:
	set(value):
		generate_collision = value
		rebuild()

var _mesh_instance: MeshInstance3D
var _body: StaticBody3D


func _ready() -> void:
	rebuild()


func rebuild() -> void:
	if not is_inside_tree():
		return
	_clear()
	if data == null or data.points.size() < 3:
		return

	var mesh := AreaMeshBuilder.build(data)
	if mesh == null:
		return

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = mesh
	add_child(_mesh_instance, false, Node.INTERNAL_MODE_FRONT)

	if generate_collision:
		_body = AreaMeshBuilder.build_collision(mesh)
		add_child(_body, false, Node.INTERNAL_MODE_FRONT)

	update_gizmos()


func _clear() -> void:
	# Se barre por el ÁRBOL y no por las referencias guardadas, a propósito.
	# Cuando el editor recarga un script @tool —cosa que pasa cada vez que tocás
	# el .gd— el estado del script se reinicia: _mesh_instance vuelve a null,
	# pero el MeshInstance3D que había sigue colgando del nodo. Limpiar por
	# referencia deja ese huérfano vivo y la rebuild siguiente apila otra malla
	# encima, así que terminás con geometría vieja y nueva superpuestas sin
	# ninguna pista de por qué.
	#
	# Los hijos internos FRONT son siempre los primeros de get_children(true), y
	# son los únicos que crea este nodo, así que barrerlos es seguro: nada de lo
	# que ponga el usuario a mano vive ahí.
	var internal_count: int = get_child_count(true) - get_child_count(false)
	var kids := get_children(true)
	for i in internal_count:
		# free() y no queue_free(): queue_free() dentro del editor puede
		# crashearlo, y acá además necesitamos que el nodo se vaya ya mismo.
		if is_instance_valid(kids[i]):
			kids[i].free()
	_mesh_instance = null
	_body = null


func get_mesh() -> ArrayMesh:
	return _mesh_instance.mesh if is_instance_valid(_mesh_instance) else null
