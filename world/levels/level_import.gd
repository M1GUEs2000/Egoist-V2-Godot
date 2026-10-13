@tool
extends EditorScenePostImport
## Import de niveles armados en Blender (el metodo completo: obsidian/Gameplay/Niveles/Niveles.md). Godot importa el `.blend` directo (Blender corre en segundo
## plano, ver Editor Settings > filesystem/import/blender), y este script convierte lo que llega en
## piezas del juego. Guardar el `.blend` y volver a Godot reimporta el nivel solo: Blender es la
## fuente, y lo que se toque a mano en el resultado del import se pierde en el proximo.
##
## Cada objeto de Blender se lee por sus Custom Properties (llegan como el metadata `extras`):
##
## - `egoist_tipo`: QUE es. Un objeto con tipo (Empty, o la malla con la forma de la pieza que se
##   usa en Blender para verla) se REEMPLAZA por la escena de la pieza:
##     `punto` ArmGrabPoint · `tubo` ArmSpinBar · `riel` ArmRailGrab (tambien las esquinas: el riel
##     de 90 grados reemplaza al prisma) ·
##     `plataforma` Platform · `zona_verde` GreenJumpZone (Helping Hand pull) · `mano_hold`
##     (Helping Hand hold, todavia sin mecanica: queda un marcador visible con su destino).
##   Una malla SIN tipo es geometria del nivel: se queda como esta y se le arma colision estatica.
##   Una malla con `muro_impulso` es geometria igual, y ademas su colision es una pared de Wall
##   Impulse (WallImpulseSurface; `tuning` = ruta a otro WallImpulseTuning, si no el default).
## - `egoist_mundo`: en que mundo existe (`vivo`, `muerto`, `ambos`, `alterna`). Vale para cualquier
##   cosa, malla o pieza. Sin la propiedad, la cosa es solida en los dos mundos.
## - Parametros por tipo (ver `_configure`). Ademas, cualquier propiedad con el nombre EXACTO de un
##   export de la pieza (`trip_duration`, `spin_speed_max`...) se aplica tal cual.
##
## Las medidas salen de la ESCALA del objeto, en metros: el largo de `tubo` es su escala X,
## el radio de `riel` su escala X, y el tamaño de `plataforma` y `zona_verde` la escala en los tres
## ejes. Los recorridos (`plataforma` que se mueve, `mano_hold`) se marcan con un Empty HIJO con
## `egoist_tipo = destino`: el glTF no exporta curvas, y un punto alcanza.

const PIECES := {
	"punto": "res://world/interactables/arm_grab_point.tscn",
	"tubo": "res://world/interactables/arm_spin_bar.tscn",
	"riel": "res://world/interactables/arm_rail_grab.tscn",
	"plataforma": "res://world/platform.tscn",
	"zona_verde": "res://world/green_jump_zone.tscn",
}

## Nombres en español de Blender -> export de la pieza. Lo que no esta aca se busca por su nombre.
const ALIASES := {
	"mover": "enable_move",
	"girar": "enable_spin",
	"caer": "enable_fall",
	"tiempo_viaje": "trip_duration",
	"tiempo_giro": "spin_duration",
}

## Propiedades que no son parametros de la pieza: el import las consume aparte.
const RESERVED := ["egoist_tipo", "egoist_mundo", "colision", "giro", "espejo", "velocidad"]

const WALL_IMPULSE_TUNING := "res://data/wall_impulse_default.tres"

const HOLD_COLOR := Color(0.35, 1.0, 0.45, 0.45)

var _root: Node


func _post_import(scene: Node) -> Object:
	_root = scene
	# Foto de la lista ANTES de tocar nada: los reemplazos cambian el arbol mientras se recorre.
	var nodes: Array[Node] = [scene]
	nodes.append_array(scene.find_children("*", "", true, false))
	for node in nodes:
		if not is_instance_valid(node):
			continue
		var extras := _extras(node)
		var tipo := str(extras.get("egoist_tipo", ""))
		if PIECES.has(tipo):
			_replace(node as Node3D, tipo, extras)
		elif tipo == "mano_hold":
			_hand_hold(node as Node3D, extras)
		elif tipo == "" and node is MeshInstance3D and not _under_marker(node):
			_solidify(node as MeshInstance3D, extras)
		elif tipo == "muro_impulso" and node is MeshInstance3D:
			# Sin colision no hay pared que deslizar: el muro de impulso la lleva siempre.
			var body := _solidify(node as MeshInstance3D, extras.merged({"colision": true}, true))
			_wall_impulse(body, extras)
	return scene


func _extras(node: Node) -> Dictionary:
	var extras: Variant = node.get_meta(&"extras", {})
	return extras if extras is Dictionary else {}


## Los hijos de un marcador (sus `destino`) no son geometria: los lee el marcador.
func _under_marker(node: Node) -> bool:
	var parent := node.get_parent()
	while parent != null and parent != _root:
		if _extras(parent).has("egoist_tipo"):
			return true
		parent = parent.get_parent()
	return false


func _replace(marker: Node3D, tipo: String, extras: Dictionary) -> void:
	var piece := (load(PIECES[tipo]) as PackedScene).instantiate() as Node3D
	var scale := marker.transform.basis.get_scale()
	piece.name = marker.name
	piece.transform = Transform3D(marker.transform.basis.orthonormalized(), marker.transform.origin)
	_configure(piece, tipo, extras, scale, _destination(marker))
	_swap(marker, piece)
	if tipo != "plataforma":  # Platform traduce su mundo sola, en su propio WorldMembership
		_add_membership(piece, extras)


func _configure(piece: Node3D, tipo: String, extras: Dictionary, scale: Vector3, destination: Variant) -> void:
	match tipo:
		"tubo":
			piece.set(&"bar_length", scale.x)
		"riel":
			piece.set(&"rail_radius", scale.x)
			piece.set(&"turn", 0 if int(extras.get("giro", 180)) == 90 else 1)  # ArmRailGrab.Turn
			piece.set(&"mirrored", bool(extras.get("espejo", false)))
		"plataforma":
			piece.set(&"size", scale)
			piece.set(&"world", _platform_world(str(extras.get("egoist_mundo", ""))))
			if destination != null:
				# `direction` es un eje LOCAL de la plataforma; la distancia sale del mismo vector.
				var offset: Vector3 = piece.transform.basis.inverse() * (destination - piece.transform.origin)
				piece.set(&"direction", offset.normalized())
				piece.set(&"distance", offset.length())
		"zona_verde":
			# La caja nace en el origen y crece hacia arriba: en Blender, la base de la forma.
			piece.set(&"width", scale.x)
			piece.set(&"height", scale.y)
			piece.set(&"length", scale.z)
	for key: String in extras:
		if key in RESERVED:
			continue
		var property: String = ALIASES.get(key, key)
		if not property in piece:
			push_warning("Nivel: '%s' no tiene la propiedad '%s' (de '%s')." % [piece.name, property, key])
			continue
		piece.set(property, extras[key])


## Posicion del hijo `destino` en el espacio del padre del marcador, o null si no tiene.
func _destination(marker: Node3D) -> Variant:
	for child in marker.get_children():
		if child is Node3D and str(_extras(child).get("egoist_tipo", "")) == "destino":
			return marker.transform * (child as Node3D).position
	return null


## La Helping Hand hold todavia no existe como mecanica. Queda un marcador que se ve en el juego —el
## cono verde y su destino— para leer el nivel; cuando exista la pieza, este caso pasa a `PIECES`.
func _hand_hold(marker: Node3D, extras: Dictionary) -> void:
	var hand := Node3D.new()
	hand.name = marker.name
	hand.transform = Transform3D(Basis(), marker.transform.origin)
	hand.set_meta(&"egoist_pendiente", "Helping Hand hold: sin mecanica todavia")
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = HOLD_COLOR
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.8
	cone.height = 1.6
	cone.material = material
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = cone
	body.rotation_degrees.x = 180.0
	hand.add_child(body)
	var destination: Variant = _destination(marker)
	if destination != null:
		var target := Marker3D.new()
		target.name = "Destino"
		target.position = destination - hand.position
		target.gizmo_extents = 1.5
		hand.add_child(target)
		var tip := MeshInstance3D.new()
		tip.name = "DestinoMesh"
		var sphere := SphereMesh.new()
		sphere.radius = 0.4
		sphere.height = 0.8
		sphere.material = material
		tip.mesh = sphere
		target.add_child(tip)
	_swap(marker, hand)
	_own(hand)
	_add_membership(hand, extras)


## Malla de nivel: colision estatica con la forma exacta de la malla. Si pertenece a un mundo se
## envuelve en un Node3D, porque WorldMembership vacia en cascara las mallas que cuelgan de su padre
## y no al padre mismo. Devuelve el cuerpo de colision, o null si la malla queda sin.
func _solidify(mesh: MeshInstance3D, extras: Dictionary) -> StaticBody3D:
	var owner_node: Node3D = mesh
	if extras.has("egoist_mundo"):
		var wrapper := Node3D.new()
		wrapper.name = mesh.name
		wrapper.transform = mesh.transform
		_swap(mesh, wrapper, false)
		mesh.name = "Mesh"
		mesh.transform = Transform3D()
		wrapper.add_child(mesh)
		_own(wrapper)
		owner_node = wrapper
	# world_burn lleva el recorte de CameraOcclusionFade: con el material de Blender el muro tapa al
	# jugador sin abrirse. Siempre AMBOS: el mundo lo sigue resolviendo el WorldMembership (cascara),
	# el shader no descarta nada por su cuenta.
	WorldBurnPaint.apply(owner_node, WorldBurnPaint.AFFILIATION_BOTH)
	var body: StaticBody3D = null
	if bool(extras.get("colision", true)) and mesh.mesh != null:
		body = StaticBody3D.new()
		body.name = "StaticBody3D"
		var shape := CollisionShape3D.new()
		shape.name = "CollisionShape3D"
		shape.shape = mesh.mesh.create_trimesh_shape()
		body.add_child(shape)
		mesh.add_child(body)
		_own(body)
	if owner_node != mesh:
		_add_membership(owner_node, extras)
	return body


## Muro de Wall Impulse: PlayerWallSlide busca la WallImpulseSurface entre los hijos del cuerpo
## que toca, y la superficie busca la malla (su abuelo) para sembrar las particulas.
func _wall_impulse(body: StaticBody3D, extras: Dictionary) -> void:
	if body == null:
		push_warning("Nivel: el muro de impulso no tiene malla para armarle colision.")
		return
	var surface := WallImpulseSurface.new()
	surface.name = "WallImpulseSurface"
	surface.tuning = load(str(extras.get("tuning", WALL_IMPULSE_TUNING))) as WallImpulseTuning
	if surface.tuning == null:
		push_warning("Nivel: '%s' no es un WallImpulseTuning; se usa el default." % extras["tuning"])
		surface.tuning = load(WALL_IMPULSE_TUNING) as WallImpulseTuning
	body.add_child(surface)
	_own(surface)


func _add_membership(target: Node3D, extras: Dictionary) -> void:
	var mundo := str(extras.get("egoist_mundo", ""))
	if mundo == "":
		return
	var membership := WorldMembership.new()
	membership.name = "WorldMembership"
	match mundo:
		"vivo":
			membership.mode = WorldMembership.Mode.FIXED
			membership.affiliation = World.Kind.LIVING
		"muerto":
			membership.mode = WorldMembership.Mode.FIXED
			membership.affiliation = World.Kind.DEAD
		"ambos":
			membership.mode = WorldMembership.Mode.BOTH
		"alterna":
			membership.mode = WorldMembership.Mode.TIMED
		_:
			push_warning("Nivel: '%s' tiene egoist_mundo = '%s', que no es vivo/muerto/ambos/alterna."
					% [target.name, mundo])
			membership.free()
			return
	target.add_child(membership)
	_own(membership)


## Platform.WorldMode: BOTH, LIVING, DEAD, TIMED. Sin mundo, la plataforma es de los dos.
func _platform_world(mundo: String) -> int:
	match mundo:
		"vivo":
			return 1
		"muerto":
			return 2
		"alterna":
			return 3
	return 0


## Pone `replacement` en el lugar de `old` (mismo padre, mismo orden) y libera `old` si se pide.
func _swap(old: Node, replacement: Node, free_old := true) -> void:
	var parent := old.get_parent()
	var index := old.get_index()
	parent.remove_child(old)
	parent.add_child(replacement)
	parent.move_child(replacement, index)
	replacement.owner = _root
	if free_old:
		old.free()


## Lo creado por codigo tiene que tener `owner` o no se guarda en el import. Las piezas instanciadas
## no pasan por aca: su raiz ya la marca `_swap` y sus hijos son de su propia escena.
func _own(node: Node) -> void:
	node.owner = _root
	for child in node.find_children("*", "", true, false):
		child.owner = _root
