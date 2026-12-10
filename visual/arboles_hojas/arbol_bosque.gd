@tool
class_name ArbolBosque extends Node3D
## Agrupa los arboles hijos (p. ej. instancias de `arbol_01.tscn`) en sectores espaciales con
## `MultiMeshInstance3D` por superficie/material, reutilizando las mallas del GLB y los mismos
## materiales `.tres`. Reduce drásticamente los draw calls en bosques grandes manteniendo el
## flujo de edicion normal: en el editor se colocan arboles como hijos directos y al jugar el
## bosque los compacta automaticamente.

## Parametros de sectores, distancia de visibilidad, margen de AABB y sombras.
@export var tuning: ArbolBosqueTuning = preload("res://data/arbol_bosque_tuning.tres"):
	set(value):
		if tuning != null and tuning.changed.is_connected(_queue_rebuild):
			tuning.changed.disconnect(_queue_rebuild)
		tuning = value
		if tuning != null and not tuning.changed.is_connected(_queue_rebuild):
			tuning.changed.connect(_queue_rebuild)
		_queue_rebuild()

## Solo editor: apagado deja los arboles individuales visibles y seleccionables para acomodarlos;
## prendido oculta los hijos y muestra la vista previa agrupada por sectores. En juego siempre agrupa.
@export var editor_preview := false:
	set(value):
		editor_preview = value
		_queue_rebuild()

@warning_ignore("unused_private_class_variable")
@export_tool_button("Reconstruir bosque") var _rebuild_button := func() -> void:
	rebuild()

const _SECTORS_CONTAINER_NAME := "_BosqueSectores"

var _container: Node3D
var _sector_entries: Array[Dictionary] = []
var _hidden_sources: Array[Node3D] = []
var _rebuild_pending := false
var _shadow_timer := 0.0
var _last_tree_count := 0
var _last_multimesh_count := 0

func _ready() -> void:
	if tuning != null and not tuning.changed.is_connected(_queue_rebuild):
		tuning.changed.connect(_queue_rebuild)
	if Engine.is_editor_hint():
		# Solo en el editor: las hojas a su LOD minimo para que no se arrastre (ver arbol_hojas.gdshader).
		# Es runtime del RenderingServer: no toca project.godot, el juego arranca con el 0 de alli.
		RenderingServer.global_shader_parameter_set(&"arboles_lod_editor", 1.0)
		if editor_preview:
			_queue_rebuild()
		return
	rebuild()

func _exit_tree() -> void:
	if Engine.is_editor_hint():
		_restore_hidden_sources()

func _notification(what: int) -> void:
	if not Engine.is_editor_hint():
		return
	# Nunca guardar arboles fuente ocultos en la escena si el usuario guarda con editor_preview ON.
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_restore_hidden_sources()
	elif what == NOTIFICATION_EDITOR_POST_SAVE and editor_preview and _container != null:
		for source: Node3D in _hidden_sources:
			if is_instance_valid(source):
				source.visible = false

func _process(delta: float) -> void:
	if _sector_entries.is_empty():
		return
	var active := _active_tuning()
	if not active.cast_shadows or active.shadow_distance <= 0.0:
		return
	_shadow_timer += delta
	if _shadow_timer < active.shadow_update_interval:
		return
	_shadow_timer = 0.0
	_update_sector_shadows(active.shadow_distance)

## Reconstruye todos los sectores MultiMesh a partir de los arboles hijos actuales.
func rebuild() -> void:
	_rebuild_pending = false
	_clear_generated()
	if Engine.is_editor_hint() and not editor_preview:
		return
	if not is_inside_tree():
		return

	var active := _active_tuning()
	var sector_size := maxf(active.sector_size, 1.0)
	var base_inv := global_transform.affine_inverse()
	var sectors: Dictionary = {}
	var source_nodes: Array[Node3D] = []
	var source_has_collider: Array[bool] = []
	var source_meshes: Array[Array] = []

	for child: Node in get_children():
		if child.name == _SECTORS_CONTAINER_NAME or not (child is Node3D):
			continue
		var tree_root := child as Node3D
		if not tree_root.visible and not (tree_root in _hidden_sources):
			continue
		var local_pos := tree_root.position
		var sector_key := Vector2i(
				floori(local_pos.x / sector_size),
				floori(local_pos.z / sector_size))
		var collected_meshes: Array[MeshInstance3D] = []
		var collider_flag: Array[bool] = [false]
		_collect_tree_meshes(tree_root, base_inv, sector_key, local_pos, sectors,
				collected_meshes, collider_flag)
		if collected_meshes.is_empty():
			continue
		source_nodes.append(tree_root)
		source_has_collider.append(collider_flag[0])
		source_meshes.append(collected_meshes)

	_last_tree_count = source_nodes.size()
	if sectors.is_empty():
		return

	_container = Node3D.new()
	_container.name = _SECTORS_CONTAINER_NAME
	add_child(_container)

	for sector_key: Vector2i in sectors.keys():
		var sector_data: Dictionary = sectors[sector_key]
		_build_sector(sector_key, sector_data, active)

	if Engine.is_editor_hint():
		_hidden_sources = source_nodes
		for source: Node3D in _hidden_sources:
			source.visible = false
	else:
		for i: int in range(source_nodes.size()):
			var source := source_nodes[i]
			if not source_has_collider[i]:
				source.queue_free()
			else:
				for mi: MeshInstance3D in source_meshes[i]:
					if is_instance_valid(mi):
						_rescue_colliders(mi, source)
						mi.queue_free()

	if active.cast_shadows and active.shadow_distance > 0.0:
		_update_sector_shadows(active.shadow_distance)

## Cantidad de sectores MultiMesh activos.
func sector_count() -> int:
	return _sector_entries.size()

## Cantidad de arboles agrupados en la ultima reconstruccion.
func tree_count() -> int:
	return _last_tree_count

## Cantidad total de MultiMeshInstance3D generados entre todos los sectores.
func multimesh_count() -> int:
	return _last_multimesh_count

func _active_tuning() -> ArbolBosqueTuning:
	return tuning if tuning != null else ArbolBosqueTuning.new()

func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_pending:
		return
	_rebuild_pending = true
	rebuild.call_deferred()

func _clear_generated() -> void:
	_restore_hidden_sources()
	_hidden_sources.clear()
	_sector_entries.clear()
	_last_tree_count = 0
	_last_multimesh_count = 0
	if is_instance_valid(_container):
		remove_child(_container)
		_container.queue_free()
	_container = null
	var orphan := get_node_or_null(_SECTORS_CONTAINER_NAME)
	if orphan != null:
		remove_child(orphan)
		orphan.queue_free()

func _restore_hidden_sources() -> void:
	for source: Node3D in _hidden_sources:
		if is_instance_valid(source):
			source.visible = true

func _collect_tree_meshes(node: Node, base_inv: Transform3D, sector_key: Vector2i,
		tree_local_pos: Vector3, sectors: Dictionary,
		collected_meshes: Array[MeshInstance3D], collider_flag: Array[bool]) -> void:
	if node is CollisionObject3D:
		collider_flag[0] = true
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null:
			collected_meshes.append(mi)
			var sector_data: Dictionary = sectors.get(sector_key, {})
			if sector_data.is_empty():
				sector_data = {
					"pos_sum": Vector3.ZERO,
					"pos_count": 0,
					"buckets": {},
				}
				sectors[sector_key] = sector_data
			sector_data["pos_sum"] = (sector_data["pos_sum"] as Vector3) + tree_local_pos
			sector_data["pos_count"] = int(sector_data["pos_count"]) + 1
			var mat: Material = mi.material_override if mi.material_override != null \
					else mi.get_active_material(0)
			var mat_id := mat.get_instance_id() if mat != null else 0
			var vis_end := mi.visibility_range_end
			var bucket_key := "%d:%d:%d:%d" % [
				mi.mesh.get_instance_id(),
				mat_id,
				int(mi.cast_shadow),
				roundi(vis_end * 10.0),
			]
			var buckets: Dictionary = sector_data["buckets"]
			var bucket: Dictionary = buckets.get(bucket_key, {})
			if bucket.is_empty():
				bucket = {
					"mesh": mi.mesh,
					"material": mat,
					"cast_shadow": mi.cast_shadow,
					"visibility_range_end": vis_end,
					"extra_margin": mi.extra_cull_margin,
					"transforms": [] as Array[Transform3D],
					"label": mi.name,
				}
				buckets[bucket_key] = bucket
			else:
				bucket["extra_margin"] = maxf(float(bucket["extra_margin"]), mi.extra_cull_margin)
			var rel_xform := base_inv * mi.global_transform
			(bucket["transforms"] as Array[Transform3D]).append(rel_xform)

	for child: Node in node.get_children():
		_collect_tree_meshes(child, base_inv, sector_key, tree_local_pos, sectors,
				collected_meshes, collider_flag)

func _build_sector(sector_key: Vector2i, sector_data: Dictionary, active: ArbolBosqueTuning) -> void:
	var count := maxi(int(sector_data["pos_count"]), 1)
	var sector_origin := (sector_data["pos_sum"] as Vector3) / float(count)
	var sector_node := Node3D.new()
	sector_node.name = "Sector_%d_%d" % [sector_key.x, sector_key.y]
	sector_node.position = sector_origin
	_container.add_child(sector_node)

	var sector_inv := Transform3D(Basis.IDENTITY, sector_origin).affine_inverse()
	var buckets: Dictionary = sector_data["buckets"]
	var renders: Array[MultiMeshInstance3D] = []
	var base_shadows: Array[GeometryInstance3D.ShadowCastingSetting] = []
	var combined_aabb := AABB()
	var has_aabb := false

	for bucket_key: String in buckets.keys():
		var bucket: Dictionary = buckets[bucket_key]
		var mesh: Mesh = bucket["mesh"]
		var mat: Material = bucket["material"]
		var transforms: Array[Transform3D] = bucket["transforms"]
		var margin := maxf(float(bucket["extra_margin"]), active.aabb_margin)
		var base_shadow: GeometryInstance3D.ShadowCastingSetting = bucket["cast_shadow"]
		var mesh_vis_end := float(bucket["visibility_range_end"])

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = transforms.size()

		var mesh_aabb := mesh.get_aabb()
		var bucket_aabb := AABB()
		for i: int in range(transforms.size()):
			var local_xform := sector_inv * transforms[i]
			mm.set_instance_transform(i, local_xform)
			var inst_aabb := local_xform * mesh_aabb
			bucket_aabb = inst_aabb if i == 0 else bucket_aabb.merge(inst_aabb)

		bucket_aabb = bucket_aabb.grow(margin)
		mm.custom_aabb = bucket_aabb
		combined_aabb = bucket_aabb if not has_aabb else combined_aabb.merge(bucket_aabb)
		has_aabb = true

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_%s" % str(bucket["label"])
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.extra_cull_margin = margin
		mmi.cast_shadow = base_shadow if active.cast_shadows \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# El shader maneja el fade de distancia; no se usa FADE_SELF del motor.
		var effective_dist := _resolve_visibility_distance(mesh_vis_end, active.view_distance)
		mmi.visibility_range_end = effective_dist + bucket_aabb.size.length() * 0.5 \
				if effective_dist > 0.0 else 0.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		sector_node.add_child(mmi)

		renders.append(mmi)
		base_shadows.append(base_shadow)
		_last_multimesh_count += 1

	_sector_entries.append({
		"node": sector_node,
		"aabb": combined_aabb,
		"renders": renders,
		"base_shadows": base_shadows,
	})

func _update_sector_shadows(max_dist: float) -> void:
	var camera := _active_camera()
	if camera == null:
		return
	var cam_pos := camera.global_position
	for entry: Dictionary in _sector_entries:
		var sector_node: Node3D = entry["node"]
		if not is_instance_valid(sector_node):
			continue
		var bounds: AABB = entry["aabb"]
		var cam_local := sector_node.to_local(cam_pos)
		var nearest := cam_local.clamp(bounds.position, bounds.end)
		var in_range := cam_local.distance_to(nearest) <= max_dist
		var renders: Array[MultiMeshInstance3D] = entry["renders"]
		var base_shadows: Array[GeometryInstance3D.ShadowCastingSetting] = entry["base_shadows"]
		for i: int in range(renders.size()):
			var mmi := renders[i]
			if not is_instance_valid(mmi):
				continue
			var desired := base_shadows[i] if in_range \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mmi.cast_shadow != desired:
				mmi.cast_shadow = desired

func _active_camera() -> Camera3D:
	if not is_inside_tree():
		return null
	var camera := get_viewport().get_camera_3d()
	# Con PixelArtViewport la camara del viewport raiz puede estar desactivada; consultar camera_output.
	if camera == null:
		for output: Node in get_tree().get_nodes_in_group("camera_output"):
			if output is SubViewport:
				camera = (output as SubViewport).get_camera_3d()
				if camera != null:
					break
	return camera

static func _resolve_visibility_distance(mesh_vis_end: float, tuning_view_distance: float) -> float:
	if mesh_vis_end > 0.0 and tuning_view_distance > 0.0:
		return minf(mesh_vis_end, tuning_view_distance)
	return maxf(mesh_vis_end, tuning_view_distance)

static func _rescue_colliders(node: Node, target_parent: Node3D) -> void:
	for child: Node in node.get_children().duplicate():
		if child is CollisionObject3D:
			var col := child as Node3D
			var saved := col.global_transform
			node.remove_child(col)
			target_parent.add_child(col)
			col.global_transform = saved
		else:
			_rescue_colliders(child, target_parent)
