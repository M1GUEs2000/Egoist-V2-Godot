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

## Copiados de StylizedGrass, que es donde viven los originales:
##   CARD_SIZE  = el tamaño de celda con el que se horneó el atlas (160 px/m).
##   VARIANT_ROW = filas del atlas por variante (0=tall, 1=medium, 2=short, 3=flor).
##
## Se copian los VALORES en vez de referenciar la clase a propósito: nombrar a
## StylizedGrass acá arrastra todo lo que ese script precarga y rompía el
## parseo de este archivo, con lo cual el nodo entero dejaba de cargar. Si esos
## números cambian allá, hay que cambiarlos acá.
const CARD_SIZE := Vector2(0.40, 0.60)
const VARIANT_ROW: Array[int] = [2, 1, 0, 3]

## La marca de lo generado por este nodo, y lo único que `_clear()` barre.
##
## Antes la marca era `owner == null`, que es cierto de la malla generada pero TAMBIÉN de cualquier
## otra cosa que alguien le cuelgue por código — y AreaScatter3D le cuelga a cada isla su
## `WorldMembership`, que nace sin owner por la misma razón. Con aquella regla, tocar un export
## disparaba `rebuild()` y la isla se comía su propia membresía: volvía a existir en los dos
## mundos, sin una sola línea en la consola.
const GENERATED := &"area_shape_generated"

var _mesh_instance: MeshInstance3D
var _body: StaticBody3D
var _grass: MultiMeshInstance3D


func _ready() -> void:
	rebuild()


func rebuild() -> void:
	if not is_inside_tree():
		return
	_clear()
	if data == null or data.points.size() < data.min_points():
		return

	var mesh := AreaMeshBuilder.build(data)
	if mesh == null:
		return

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = mesh
	_adoptar(_mesh_instance)

	if generate_collision:
		_body = AreaMeshBuilder.build_collision(mesh)
		_adoptar(_body)

	_sow_grass()

	update_gizmos()


## Siembra las briznas de césped sobre la tapa del bloque.
##
## No pasa por AreaMeshBuilder a propósito: el builder devuelve mallas y nada
## más, y esto es un nodo con su MultiMesh. Mezclarlos obligaría al builder a
## saber de la escena.
##
## Las convenciones (carta, escala, fila del atlas, reparto de variantes) están
## copiadas de StylizedGrass._fill_sector(). Se copian y no se llaman porque
## aquel sistema siembra por sectores alrededor del jugador sobre un cuadrado
## infinito, y acá hace falta lo contrario: una sola tanda, fija, recortada a un
## polígono. Lo que sí se comparte es lo que define cómo se VE el pasto, que es
## el material.
func _sow_grass() -> void:
	if data == null or not data.grass_cap:
		return
	# A partir de acá el usuario YA pidió césped, así que cada motivo para no
	# sembrarlo se dice en voz alta. Un toggle prendido que no hace nada y no
	# explica por qué es la peor forma de fallar: parece un bug del generador
	# cuando es un campo sin llenar.
	if not data.closed or not data.solid:
		push_warning("AreaShape3D: grass_cap está prendido pero el área no es un sólido cerrado (closed=%s, solid=%s). El césped solo va arriba de un bloque." % [data.closed, data.solid])
		return
	if data.grass_material == null:
		push_warning("AreaShape3D: grass_cap está prendido pero grass_material está vacío. Asignale el material del césped del campo (res://world/stylized_3/cesped_campo.tres) o no hay briznas que sembrar.")
		return
	if data.grass_density <= 0.0:
		push_warning("AreaShape3D: grass_density es 0, no se siembra nada.")
		return

	var poly := data.tessellate().poly
	if poly.size() < 3:
		return

	var bb := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		bb = bb.expand(p)
	var area_m2 := absf(AreaMeshBuilder.signed_area(poly))
	var want: int = mini(int(area_m2 * data.grass_density), data.grass_max_blades)
	if want <= 0:
		return

	var card := _build_grass_card()
	var ancho: float = maxf(data.grass_blade_size.x, 0.01) / CARD_SIZE.x
	var alto: float = maxf(data.grass_blade_size.y, 0.01) / CARD_SIZE.y
	var escala := Vector3(ancho, alto, ancho)

	var rng := RandomNumberGenerator.new()
	rng.seed = data.grass_seed

	var xf: Array[Transform3D] = []
	var filas := PackedFloat32Array()
	# Muestreo por rechazo contra el polígono. El presupuesto de INTENTOS está
	# acotado aparte del de matas: una forma muy flaca dentro de su caja puede
	# rechazar casi todo, y sin este tope el editor se cuelga sin decir por qué.
	var intentos: int = 0
	var tope: int = want * 8 + 64
	while xf.size() < want and intentos < tope:
		intentos += 1
		var p := Vector2(
			rng.randf_range(bb.position.x, bb.end.x),
			rng.randf_range(bb.position.y, bb.end.y))
		if not Geometry2D.is_point_in_polygon(p, poly):
			continue
		var choice := rng.randf()
		var variante: int = 0 if choice < 0.40 else (1 if choice < 0.90 else 2)
		var factor: float = maxf(0.1, 1.0 + rng.randf_range(-data.grass_size_variation, data.grass_size_variation))
		var base := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(escala * factor)
		xf.append(Transform3D(base, Vector3(p.x, data.height, p.y)))
		filas.append(float(VARIANT_ROW[variante]))

	if xf.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# use_custom_data ANTES de instance_count: tocar el formato después resetea
	# el buffer. Es el mismo orden que respeta StylizedGrass, por el mismo motivo.
	mm.use_custom_data = true
	mm.mesh = card
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		# La fila del atlas va dividida por 255 y el shader la recupera con
		# round(). Mandar el offset v ya calculado se redondearía mal si el
		# buffer se guarda a 8 bits y el atlas sangraría la fila vecina.
		mm.set_instance_custom_data(i, Color(filas[i] / 255.0, 0.0, 0.0, 0.0))

	var alcance: float = data.grass_blade_size.length() * (1.0 + data.grass_size_variation) * 1.5
	mm.custom_aabb = AABB(
		Vector3(bb.position.x - alcance, data.height - alcance, bb.position.y - alcance),
		Vector3(bb.size.x + alcance * 2.0, alcance * 2.0 + data.grass_blade_size.y, bb.size.y + alcance * 2.0))

	_grass = MultiMeshInstance3D.new()
	_grass.multimesh = mm
	_grass.material_override = data.grass_material
	_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if data.grass_cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# El mismo corte por distancia que usa StylizedGrass en cada sector. Sin
	# esto el césped de una isla a 300 m se sigue mandando a dibujar, y el del
	# campo no: el mismo pasto se comportaría distinto según dónde esté.
	if data.grass_view_distance > 0.0:
		_grass.visibility_range_end = data.grass_view_distance
		_grass.visibility_range_end_margin = data.grass_view_fade
		_grass.visibility_range_fade_mode = (
			GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if data.grass_view_fade > 0.0
			else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED)
	_adoptar(_grass)


## Cuelga un hijo generado: sin `owner` (por eso no se guarda en el .tscn) y con la marca que lo
## hace elegible para el próximo `_clear()`.
func _adoptar(kid: Node) -> void:
	kid.set_meta(GENERATED, true)
	add_child(kid)


## La carta del atlas, idéntica a la de StylizedGrass._build_card().
##
## El orden de los índices se respeta tal cual: esta carta tiene el winding
## invertido, y el material del campo cuenta con eso. "Corregirlo" acá dejaría
## el pasto del bloque invisible mientras el del suelo se ve bien.
func _build_grass_card() -> ArrayMesh:
	var half: float = CARD_SIZE.x * 0.5
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-half, 0.0, 0.0), Vector3(half, 0.0, 0.0),
		Vector3(half, CARD_SIZE.y, 0.0), Vector3(-half, CARD_SIZE.y, 0.0),
	])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var card := ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return card


func _clear() -> void:
	# Se barre por el ÁRBOL y no por las referencias guardadas, a propósito.
	# Cuando el editor recarga un script @tool —cosa que pasa cada vez que tocás
	# el .gd— el estado del script se reinicia: _mesh_instance vuelve a null,
	# pero el MeshInstance3D que había sigue colgando del nodo. Limpiar por
	# referencia deja ese huérfano vivo y la rebuild siguiente apila otra malla
	# encima, así que terminás con geometría vieja y nueva superpuestas sin
	# ninguna pista de por qué.
	#
	# Se barre por la meta GENERATED y no por `owner == null`: ver el comentario
	# de esa constante. Lo que ponga alguien a mano (que tiene owner) y lo que le
	# cuelgue otro script por código (que no lo tiene, como el WorldMembership de
	# AreaScatter3D) quedan los dos afuera.
	#
	# Antes estos hijos eran INTERNAL_MODE_FRONT. Se dejó de usar porque los
	# hijos internos no aparecen en `get_children()` ni en `find_children()`, y
	# WorldMembership junta las mallas del dueño justamente con find_children:
	# una isla con hijos internos no tenía ni cáscara ni humo del otro mundo.
	# De regalo, los internos tampoco aportan AABB, así que el editor encuadraba
	# este nodo como una caja de 1x1x1 y no había forma de mirarlo de cerca.
	for kid in get_children():
		if kid.has_meta(GENERATED) and is_instance_valid(kid):
			# free() y no queue_free(): queue_free() dentro del editor puede
			# crashearlo, y acá además necesitamos que el nodo se vaya ya mismo.
			kid.free()
	_mesh_instance = null
	_body = null
	_grass = null


func get_mesh() -> ArrayMesh:
	return _mesh_instance.mesh if is_instance_valid(_mesh_instance) else null
