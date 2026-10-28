@tool
class_name VfxSlashArc extends Node3D
## Arco de slash autorado en Blender (colecciones SlashBasico / SlashCargado de
## tools/art_sources/slash_vfx_anatomy.blend): una media luna plana de 300 grados con cuatro capas
## coplanares — Wind, Base, Highlight y Specks — que barre de una punta a la otra y se erosiona.
##
## Division de trabajo Blender <-> Godot (la misma que VfxHitLinea):
##   - Blender pone la GEOMETRIA: el glb trae las mallas con UV "Arc" (UV) y "Local" (UV2).
##     Re-exportar el glb actualiza la forma sin tocar nada aca.
##   - Godot pone la FORMA del corte, el COLOR y el TIEMPO: visual/vfx_slash_arc.gdshader, un .tres
##     por capa (asignado por nombre de nodo) y los tiempos de abajo. Los drivers de Blender
##     (slash_progress / slash_erode) son aca `progress` / `erode` por instancia.
##
## Marco: el arco queda acostado en el plano XZ, centrado en este nodo. Arranca atras a la DERECHA
## (+X, +Z), pasa por el frente (-Z) y termina atras a la IZQUIERDA: barre de derecha a izquierda.
## Para barrer al reves se espeja X (SlashPlacement.mirror). Lo ubica y orienta quien lo instancia.
##
## Contrato VfxInjector: one_shot / play() / finished + tint_color / brightness (apply_look).

signal finished

## Sufijo de nombre de nodo (el de Blender) -> capa.
const LAYERS := ["Wind", "Base", "Highlight", "Specks"]
## Lo que el glb trae y el arco no usa: el impacto lo pone el VFX de golpe del enemigo.
const IGNORED_PREFIX := "Impact"

## Contrato VfxInjector. El arco es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true

@export_group("Tiempo")
## Segundos en que la cabeza recorre el arco entero. Quien lo instancia lo pisa con el largo del
## golpe (la ventana de dano) para que el corte no se adelante ni se atrase a la hoja.
@export_range(0.03, 2.0, 0.01, "suffix:s") var sweep_time := 0.27
## La erosion arranca a esta fraccion del barrido. Blender: frame 7 de un barrido de 8.
@export_range(0.0, 2.0, 0.01) var erode_start := 0.75
## Segundos que tarda la erosion en comerse el arco entero.
@export_range(0.05, 2.0, 0.01, "suffix:s") var erode_time := 0.5
## Erosion final. >1 asegura que no quede ni una mota.
@export_range(0.5, 2.0, 0.01) var erode_end := 1.3

@export_group("Color")
## Tinte sobre el color de cada capa. Contrato apply_look: RT, cargado, etc.
@export var tint_color := Color.WHITE:
	set(v):
		tint_color = v
		_apply_look()
## Brillo sobre la fuerza de cada capa; >1 empuja el bloom.
@export_range(0.0, 4.0, 0.01) var brightness := 1.0:
	set(v):
		brightness = v
		_apply_look()
## Opacidad de la carta entera (0 invisible, 1 opaca). La del Player sale en 1; el golpe de un
## enemigo la baja (MeleeAttack.slash_opacity).
@export_range(0.0, 1.0, 0.01) var opacity := 1.0:
	set(v):
		opacity = v
		_apply_look()
## Tamano del pixel de la trama para las cuatro capas. 0 = el de cada material (3 hoy); mas chico
## = dither mas fino.
@export_range(0.0, 6.0, 1.0, "suffix:px") var dither_pixel_size := 0.0:
	set(v):
		dither_pixel_size = v
		_apply_look()
## 0 = cada pixel que pasa el dither sale con la opacidad entera; 1 = el alpha sigue a la mascara
## y la carta se desvanece hacia los bordes y la cola, como en Blender.
@export_range(0.0, 1.0, 0.01) var mask_alpha := 0.0:
	set(v):
		mask_alpha = v
		_apply_look()

@export_group("Capas")
@export var wind_material: ShaderMaterial
@export var base_material: ShaderMaterial
@export var highlight_material: ShaderMaterial
@export var specks_material: ShaderMaterial

@export_tool_button("Play") var _play_button := func() -> void: play()

## Tramos en que se parte el largo de la carta para ubicar su cabeza (ver `head_edges`).
const SPINE_BINS := 32

var _meshes: Array[MeshInstance3D] = []
var _time := 0.0
var _playing := false
## La capa Base: su UV dice donde esta la cabeza del corte en cada `progress`.
var _base_mesh: MeshInstance3D
## Donde esta la cabeza del corte: el `progress` que ve el shader ahora mismo.
var _progress := -0.02
## Bordes interno/externo por tramo del largo, en el espacio de este nodo. Se mide una vez por
## escena (las mallas no cambian entre instancias).
var _spine: Array = []
static var _spine_by_scene := {}

func _ready() -> void:
	_bind_layers()
	_set_time(-0.02, 0.0)
	_apply_look()
	set_process(false)
	if not Engine.is_editor_hint() and one_shot:
		play()

func play() -> void:
	if _meshes.is_empty():
		_bind_layers()
	_time = 0.0
	_playing = true
	set_process(true)

func _process(delta: float) -> void:
	if not _playing:
		return
	_time += delta
	var u := clampf(_time / maxf(sweep_time, 0.001), 0.0, 1.0)
	# Blender: interpolacion EXPO (sale rapido y frena) de -0.02 a 1 en el barrido.
	var progress := lerpf(-0.02, 1.0, 1.0 - pow(2.0, -10.0 * u))
	_progress = progress
	var erode_at := sweep_time * erode_start
	var v := clampf((_time - erode_at) / maxf(erode_time, 0.001), 0.0, 1.0)
	var erode := smoothstep(0.0, 1.0, v) * erode_end
	_set_time(progress, erode)
	if v >= 1.0:
		_playing = false
		set_process(false)
		finished.emit()
		if not Engine.is_editor_hint():
			queue_free()

## Junta las capas del glb, les pone su material y las centra: en Blender cada carta esta corrida
## a un costado de la escena de trabajo, y ese corrimiento viaja en el glb.
func _bind_layers() -> void:
	_meshes.clear()
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if IGNORED_PREFIX in String(mesh.name):
			mesh.visible = false
			continue
		var mat := _material_for(String(mesh.name))
		if mat == null:
			continue
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.position = Vector3.ZERO
		_meshes.append(mesh)
		if mat == base_material:
			_base_mesh = mesh

## Cabeza del corte, 0-1 a lo largo de la carta (el `progress` del shader). Con `head_edges` es lo
## que sigue la hoja del Player (CardBlade): el golpe pega donde la carta dibuja el corte.
func head_progress() -> float:
	return _progress

## Bordes interno y externo de la carta a la altura `progress` de su largo, en el espacio de este
## nodo (escala y espejo incluidos via su transform). Vacio si la escena no trae capa Base.
##
## Sale de la UV de la Base y no de una formula del arco: asi sirve igual para la media luna, el
## circulo, el recto y la elipse blanca, y para cualquier glb que se re-exporte.
func head_edges(progress: float) -> PackedVector3Array:
	if _spine.is_empty():
		_spine = _measure_spine()
	if _spine.is_empty():
		return PackedVector3Array()
	var inner: PackedVector3Array = _spine[0]
	var outer: PackedVector3Array = _spine[1]
	var at := clampf(progress, 0.0, 1.0) * (SPINE_BINS - 1)
	var i := mini(int(at), SPINE_BINS - 2)
	var f := at - i
	return PackedVector3Array([inner[i].lerp(inner[i + 1], f), outer[i].lerp(outer[i + 1], f)])

## Por cada tramo de UV.x, el vertice de UV.y minima (borde interno) y maxima (externo).
func _measure_spine() -> Array:
	if _spine_by_scene.has(scene_file_path):
		return _spine_by_scene[scene_file_path]
	if _base_mesh == null or _base_mesh.mesh == null:
		return []
	var to_arc := _transform_to_self(_base_mesh)
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	inner.resize(SPINE_BINS)
	outer.resize(SPINE_BINS)
	var inner_v := PackedFloat32Array()
	var outer_v := PackedFloat32Array()
	inner_v.resize(SPINE_BINS)
	outer_v.resize(SPINE_BINS)
	inner_v.fill(INF)
	outer_v.fill(-INF)
	for surface in _base_mesh.mesh.get_surface_count():
		var arrays := _base_mesh.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for k in mini(verts.size(), uvs.size()):
			var bin := clampi(roundi(uvs[k].x * (SPINE_BINS - 1)), 0, SPINE_BINS - 1)
			if uvs[k].y < inner_v[bin]:
				inner_v[bin] = uvs[k].y
				inner[bin] = to_arc * verts[k]
			if uvs[k].y > outer_v[bin]:
				outer_v[bin] = uvs[k].y
				outer[bin] = to_arc * verts[k]
	# Tramos sin vertices (malla mas gruesa que SPINE_BINS): copian al vecino mas cercano.
	var last := -1
	for bin in SPINE_BINS:
		if is_inf(inner_v[bin]):
			continue
		for gap in range(last + 1, bin):
			var from := last if last >= 0 and gap - last <= bin - gap else bin
			inner[gap] = inner[from]
			outer[gap] = outer[from]
		last = bin
	if last < 0:
		return []
	for gap in range(last + 1, SPINE_BINS):
		inner[gap] = inner[last]
		outer[gap] = outer[last]
	var spine := [inner, outer]
	_spine_by_scene[scene_file_path] = spine
	return spine

func _transform_to_self(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != self:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

func _material_for(node_name: String) -> ShaderMaterial:
	for i in LAYERS.size():
		if node_name.ends_with("_" + LAYERS[i]):
			return [wind_material, base_material, highlight_material, specks_material][i]
	return null

func _set_time(progress: float, erode: float) -> void:
	for mesh in _meshes:
		mesh.set_instance_shader_parameter(&"progress", progress)
		mesh.set_instance_shader_parameter(&"erode", erode)

func _apply_look() -> void:
	for mesh in _meshes:
		mesh.set_instance_shader_parameter(&"tint_color",
				Color(tint_color, tint_color.a * opacity))
		mesh.set_instance_shader_parameter(&"brightness", brightness)
		mesh.set_instance_shader_parameter(&"dither_override", dither_pixel_size)
		mesh.set_instance_shader_parameter(&"mask_alpha", mask_alpha)
