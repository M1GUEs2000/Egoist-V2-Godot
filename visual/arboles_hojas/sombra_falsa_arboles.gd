@tool
class_name SombraFalsaArboles extends Node
## Sombra falsa de los arboles de un ArbolBosque: hornea un mapa visto desde arriba con una mancha
## por copa y lo publica en las globales tree_shadow_* (ver sombra_falsa_arboles.gdshaderinc).
## El suelo y el cesped lo proyectan segun el sol, como la sombra de nubes, y solo desde donde
## el bosque apaga las sombras reales (su shadow_distance) hacia afuera.
##
## Mide cada arbol en _ready (tambien en editor). En juego lee los arboles en el mismo frame en que
## ArbolBosque los manda a queue_free, asi que da igual el orden entre hermanos.

## Vacio = el primer hermano con `rebuild()` (el ArbolBosque).
@export var bosque: Node3D
@export var tuning: SombraFalsaArbolesTuning = preload("res://data/sombra_falsa_arboles_tuning.tres"):
	set(value):
		if tuning != null and tuning.changed.is_connected(_on_tuning_changed):
			tuning.changed.disconnect(_on_tuning_changed)
		tuning = value
		if tuning != null and not tuning.changed.is_connected(_on_tuning_changed):
			tuning.changed.connect(_on_tuning_changed)
		_on_tuning_changed()

@warning_ignore("unused_private_class_variable")
@export_tool_button("Hornear") var _hornear_button := func() -> void:
	hornear()

var _texture: ImageTexture


func _ready() -> void:
	if tuning != null and not tuning.changed.is_connected(_on_tuning_changed):
		tuning.changed.connect(_on_tuning_changed)
	# El fundido termina en el shadow_distance del bosque: si cambia, hay que volver a publicarlo.
	_resolver()
	var bt: Variant = bosque.get(&"tuning") if bosque != null else null
	if bt is Resource and not (bt as Resource).changed.is_connected(_on_tuning_changed):
		(bt as Resource).changed.connect(_on_tuning_changed)
	hornear()


func _exit_tree() -> void:
	# Que otra escena no herede la sombra de este bosque.
	RenderingServer.global_shader_parameter_set(&"tree_shadow_strength", 0.0)


func _on_tuning_changed() -> void:
	if is_inside_tree():
		hornear()


func _resolver() -> void:
	if bosque != null or get_parent() == null:
		return
	for sib: Node in get_parent().get_children():
		if sib is Node3D and sib.has_method("rebuild"):
			bosque = sib as Node3D
			return


## Mide las copas, pinta el mapa y empuja las globales. Devuelve cuantas copas pinto (0 = sin sombra).
func hornear() -> int:
	_resolver()
	if bosque == null or tuning == null:
		RenderingServer.global_shader_parameter_set(&"tree_shadow_strength", 0.0)
		return 0
	# Cada copa: Vector4(centro x, centro z, radio, altura sobre la raiz).
	var copas: Array[Vector4] = []
	for child: Node in bosque.get_children():
		if not (child is Node3D) or child is MultiMeshInstance3D or child.name.begins_with("_"):
			continue
		var raiz := child as Node3D
		var caja := _caja_copa(raiz)
		if caja.size == Vector3.ZERO:
			continue
		var c := caja.get_center()
		var r := maxf(caja.size.x, caja.size.z) * 0.5 * tuning.escala_radio
		copas.append(Vector4(c.x, c.z, r, c.y - raiz.global_position.y))
	if copas.is_empty():
		RenderingServer.global_shader_parameter_set(&"tree_shadow_strength", 0.0)
		return 0

	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var altura := 0.0
	for k: Vector4 in copas:
		lo = lo.min(Vector2(k.x - k.z, k.y - k.z))
		hi = hi.max(Vector2(k.x + k.z, k.y + k.z))
		altura += k.w
	altura /= copas.size()
	var mpp := maxf(tuning.metros_por_pixel, 0.05)
	lo -= Vector2.ONE * mpp * 2.0  # borde vacio: fuera del mapa no hay sombra
	hi += Vector2.ONE * mpp * 2.0
	var w := clampi(ceili((hi.x - lo.x) / mpp), 4, 4096)
	var h := clampi(ceili((hi.y - lo.y) / mpp), 4, 4096)
	var size := Vector2(w, h) * mpp

	var img := Image.create_empty(w, h, false, Image.FORMAT_R8)
	for k: Vector4 in copas:
		var cx := (k.x - lo.x) / mpp
		var cz := (k.y - lo.y) / mpp
		var rp := k.z / mpp
		var core := rp * clampf(tuning.nucleo, 0.0, 0.99)
		for py: int in range(maxi(0, floori(cz - rp)), mini(h, ceili(cz + rp) + 1)):
			for px: int in range(maxi(0, floori(cx - rp)), mini(w, ceili(cx + rp) + 1)):
				var d := Vector2(px + 0.5 - cx, py + 0.5 - cz).length()
				if d >= rp:
					continue
				var v := 1.0 - smoothstep(core, rp, d)
				if v > img.get_pixel(px, py).r:
					img.set_pixel(px, py, Color(v, 0.0, 0.0))
	img.generate_mipmaps()
	_texture = ImageTexture.create_from_image(img)

	var fin := 45.0
	var bt: Variant = bosque.get(&"tuning")
	if bt is Resource and (bt as Resource).get(&"shadow_distance") != null:
		fin = float((bt as Resource).get(&"shadow_distance"))
		if fin <= 0.0:
			fin = 1.0e6  # sombras reales sin limite: la falsa no hace falta
	RenderingServer.global_shader_parameter_set(&"tree_shadow_map", _texture)
	RenderingServer.global_shader_parameter_set(&"tree_shadow_rect", Vector4(lo.x, lo.y, size.x, size.y))
	RenderingServer.global_shader_parameter_set(&"tree_shadow_height", altura)
	RenderingServer.global_shader_parameter_set(&"tree_shadow_fade", Vector2(maxf(fin - tuning.transicion, 0.0), fin))
	RenderingServer.global_shader_parameter_set(&"tree_shadow_strength", tuning.fuerza)
	return copas.size()


func _caja_copa(raiz: Node3D) -> AABB:
	var caja := AABB()
	var hay := false
	for n: Node in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not (tuning.filtro_malla.is_empty() or tuning.filtro_malla in String(mi.name)):
			continue
		var b := mi.global_transform * mi.get_aabb()
		caja = b if not hay else caja.merge(b)
		hay = true
	return caja
