@tool
class_name PlantadorArboles extends Node3D
## Planta arboles al azar sobre Terrain3D en un circulo alrededor de este nodo, como hijos de
## `destino` (normalmente un ArbolBosque, que despues los agrupa en MultiMesh). Solo editor:
## boton "Plantar" (reemplaza lo plantado antes) y "Borrar plantados". Los arboles quedan como
## instancias normales en la escena: se pueden mover o borrar a mano despues.

const _META := &"plantado_por_plantador"
## La meta no sobrevive a guardar y reabrir la escena: lo plantado se reconoce tambien por nombre.
const _PREFIJO := "ArbolP"

## Vacio = el primer Terrain3D hermano.
@export var terrain: Terrain3D
## Vacio = el primer ArbolBosque hermano.
@export var destino: Node3D
@export var escena_arbol: PackedScene = preload("res://assets/models/arboles_hojas/arbol_01.tscn")
## Si tiene escenas, cada arbol elige una al azar de esta lista (con la semilla) y se ignora
## `escena_arbol`. Repetir una escena la hace mas frecuente.
@export var escenas_arbol: Array[PackedScene] = []

@export_group("Reparto")
@export var semilla := 1
@export var radio := 150.0
@export var cantidad := 300
## Distancia minima entre arboles (m). Si no entran todos, planta los que quepan.
@export var separacion_min := 9.0
@export var escala_min := 0.8
@export var escala_max := 1.25

@export_group("Donde no")
## Pendiente maxima del terreno en grados.
@export var pendiente_max := 30.0
## Altura minima del suelo (m globales): deja la costa y el agua sin arboles.
@export var altura_min := 4.0
## Nodos que hay que dejar despejados (dummy, spawn, caminos...), cada uno con `radio_despeje`.
@export var despejar: Array[NodePath] = []
@export var radio_despeje := 12.0

@warning_ignore("unused_private_class_variable")
@export_tool_button("Plantar") var _plantar_button: Callable:
	get:
		return plantar
@warning_ignore("unused_private_class_variable")
@export_tool_button("Borrar plantados") var _borrar_button: Callable:
	get:
		return borrar

## Para el MCP / scripts: ponerlo en true planta y vuelve solo a false.
@export var plantar_ahora := false:
	set(value):
		plantar_ahora = false
		if value and is_inside_tree():
			plantar()


func _resolver() -> void:
	if get_parent() == null:
		return
	for sib: Node in get_parent().get_children():
		if terrain == null and sib is Terrain3D:
			terrain = sib as Terrain3D
		if destino == null and sib is Node3D and sib.has_method("rebuild"):
			destino = sib as Node3D


func borrar() -> int:
	_resolver()
	if destino == null:
		return 0
	var n := 0
	for child: Node in destino.get_children():
		if child.has_meta(_META) or String(child.name).begins_with(_PREFIJO):
			destino.remove_child(child)
			child.queue_free()
			n += 1
	return n


func plantar() -> int:
	_resolver()
	var escenas: Array[PackedScene] = []
	if escenas_arbol != null:
		for e: PackedScene in escenas_arbol:
			if e != null:
				escenas.append(e)
	if escenas.is_empty() and escena_arbol != null:
		escenas.append(escena_arbol)
	if terrain == null or terrain.data == null or destino == null or escenas.is_empty():
		push_warning("PlantadorArboles: falta terrain, destino o escena_arbol")
		return 0
	borrar()
	var rng := RandomNumberGenerator.new()
	rng.seed = semilla
	var centro := global_position
	var min_up: float = cos(deg_to_rad(pendiente_max))
	var puestos: Array[Vector2] = []
	var owner_root: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else owner
	var intentos := cantidad * 30
	while puestos.size() < cantidad and intentos > 0:
		intentos -= 1
		# Uniforme en el disco.
		var r := radio * sqrt(rng.randf())
		var a := rng.randf() * TAU
		var p := Vector2(centro.x + cos(a) * r, centro.z + sin(a) * r)
		if not _libre(p, puestos):
			continue
		var probe := Vector3(p.x, 0.0, p.y)
		var h: float = terrain.data.get_height(probe)
		if is_nan(h) or h < altura_min or terrain.data.get_control_hole(probe):
			continue
		if terrain.data.get_normal(probe).y < min_up:
			continue
		puestos.append(p)
		var arbol := escenas[rng.randi() % escenas.size()].instantiate() as Node3D
		arbol.name = "%s%03d" % [_PREFIJO, puestos.size()]
		arbol.set_meta(_META, true)
		destino.add_child(arbol)
		if owner_root != null:
			arbol.owner = owner_root
		var s := rng.randf_range(escala_min, escala_max)
		arbol.global_transform = Transform3D(
				Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s),
				Vector3(p.x, h, p.y))
	if destino.has_method("rebuild"):
		destino.call("rebuild")
	print("PlantadorArboles: %d arboles plantados (pedidos %d)" % [puestos.size(), cantidad])
	return puestos.size()


func _libre(p: Vector2, puestos: Array[Vector2]) -> bool:
	var sep2 := separacion_min * separacion_min
	for q: Vector2 in puestos:
		if p.distance_squared_to(q) < sep2:
			return false
	var rd2 := radio_despeje * radio_despeje
	for ruta: NodePath in despejar:
		var n := get_node_or_null(ruta) as Node3D
		if n != null and p.distance_squared_to(Vector2(n.global_position.x, n.global_position.z)) < rd2:
			return false
	return true
