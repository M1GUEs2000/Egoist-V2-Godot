@tool
class_name VfxBloodSpray extends Node3D
## Sangre de cada golpe que conecta: la Slash Card al reves. Abanicos que salen del enemigo hacia
## afuera, UNIDOS al inicio y abiertos en strands que terminan a largos distintos; de las puntas de
## esos strands nacen gotas que caen con gravedad y manchan el terreno real donde aterrizan.
## Look autorado en Blender: escena SangreSlash de tools/art_sources/slash_vfx_anatomy.blend.
##
## Procedural, sin glb (como VfxLightBlade): las mallas son abanicos planos que arma este script con
## las mismas medidas que Blender, y lo que alla eran propiedades animadas (`progress`, `erode`) son
## ventanas de tiempo aca. Forma, color y trama: visual/vfx_blood_spray.gdshader + vfx_blood_*.tres.
##
## Orientacion (ver `spawn`): el -Z del nodo es hacia donde sale el chorro (por donde iba la hoja) y su
## +Y la normal del plano del corte. Las gotas y la gravedad usan el ARRIBA del mundo.
##
## Las manchas no son hijas de este nodo: viven en la escena actual con su propio reloj, asi que
## sobreviven al enemigo (que puede morir y liberarse antes de que se sequen).
##
## Contrato VfxInjector: one_shot / play() / finished.

signal finished

@export var one_shot := true
## Escala de los abanicos del corte. Las gotas conservan su tamaño en metros.
@export_range(0.1, 4.0, 0.01) var spray_scale := 1.0

@export_group("Materiales")
@export var fan_material: ShaderMaterial = preload("res://visual/vfx_blood_fan.tres")
@export var fan_fine_material: ShaderMaterial = preload("res://visual/vfx_blood_fan_fine.tres")
@export var drop_material: ShaderMaterial = preload("res://visual/vfx_blood_drop.tres")
@export var stain_material: ShaderMaterial = preload("res://visual/vfx_blood_stain.tres")

@export_group("Gotas")
## Gotas por golpe. Cada una nace en la punta de un strand largo.
@export_range(0, 40, 1) var drop_count := 16
## Velocidad de salida en m/s (min, max), en la direccion de su strand.
@export var drop_speed := Vector2(2.0, 3.8)
## Impulso extra hacia arriba en m/s (min, max).
@export var drop_lift := Vector2(0.0, 1.2)
## Radio de la gota en metros (min, max). Se estira segun la velocidad.
@export var drop_size := Vector2(0.03, 0.055)
@export var gravity := 14.0
## Una gota que no toco nada en este tiempo desaparece.
@export var drop_max_life := 2.0

@export_group("Manchas")
## Tamano de la mancha relativo a la gota (min, max).
@export var stain_scale := Vector2(4.0, 6.0)
## Segundos que queda entera en el piso, y segundos en que el ruido se la come.
@export var stain_hold := 6.0
@export var stain_fade := 0.35
## Tope de manchas vivas en todo el mundo: la mas vieja se borra al pasarse.
@export var max_stains := 80

@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

const FPS := 30.0
## Abanicos de la escena SangreSlash, en frames de Blender (30 fps).
## [radio interno, radio, medio angulo, escala, giro, fino, p0, p1, e0, e1]
## El giro va de Blender a Godot: Z de Blender = Y de Godot; Y de Blender = -Z de Godot.
const FANS := [
	[0.1, 1.7, 70.0, 1.35, 0, false, 1, 7, 4, 16],    # Abanico
	[0.1, 1.3, 40.0, 1.35, 1, false, 2, 8, 5, 15],    # AbanicoCruz (vertical)
	[0.08, 1.1, 50.0, 1.35, 2, false, 1, 5, 3, 12],   # AbanicoCorto (-14 grados)
	[0.1, 2.9, 78.0, 1.0, 0, true, 1, 8, 5, 17],      # FinoA
	[0.1, 2.3, 45.0, 1.0, 1, true, 2, 9, 6, 17],      # FinoB (vertical)
]
## Los abanicos de los que salen gotas (como en Blender: el principal y los dos finos).
const DROP_FANS := [0, 3, 4]

static var _stains: Array[Node3D] = []
static var _stain_mesh: ArrayMesh
static var _drop_mesh: SphereMesh

var _fans: Array[MeshInstance3D] = []
var _drops: Array[Dictionary] = []
var _t := 0.0
var _playing := false
var _rng := RandomNumberGenerator.new()

## Instancia, ubica y dispara la sangre. `direction` = por donde iba la hoja al conectar; `plane_normal`
## = normal del plano del corte (la Y de la Slash Card). Sin normal usa la del plano que contiene a la
## direccion y al arriba del mundo.
static func spawn(scene: PackedScene, parent: Node, at: Vector3, direction: Vector3,
		plane_normal := Vector3.ZERO) -> VfxBloodSpray:
	if scene == null or parent == null or direction.length_squared() < 0.000001:
		return null
	var vfx := scene.instantiate() as VfxBloodSpray
	if vfx == null:
		return null
	parent.add_child(vfx)
	var back := -direction.normalized()
	var up := plane_normal - back * plane_normal.dot(back)
	if up.length_squared() < 0.0001:
		var side := back.cross(Vector3.UP)
		if side.length_squared() < 0.0001:
			side = back.cross(Vector3.RIGHT)
		up = side.cross(back)
	up = up.normalized()
	vfx.global_transform = Transform3D(Basis(up.cross(back), up, back), at)
	vfx.finished.connect(vfx.queue_free, CONNECT_ONE_SHOT)
	vfx.play()
	return vfx

## Por donde barre la cabeza de una Slash Card en este instante, en mundo. ZERO si no se puede medir.
static func arc_sweep_direction(arc: VfxSlashArc) -> Vector3:
	if arc == null:
		return Vector3.ZERO
	var p := arc.head_progress()
	var now := arc.head_edges(p)
	var before := arc.head_edges(maxf(p - 0.05, 0.0))
	if now.size() < 2 or before.size() < 2:
		return Vector3.ZERO
	var gt := arc.global_transform
	var d := gt * ((now[0] + now[1]) * 0.5) - gt * ((before[0] + before[1]) * 0.5)
	return d.normalized() if d.length_squared() > 0.000001 else Vector3.ZERO

func _ready() -> void:
	_build()
	_apply_fans(10.0 / FPS if Engine.is_editor_hint() else 0.0)
	if not Engine.is_editor_hint():
		_set_fans_visible(false)

func play() -> void:
	_build()
	top_level = true
	_rng.randomize()
	_t = 0.0
	_playing = true
	_clear_drops()
	_plan_drops()
	_set_fans_visible(true)
	_apply_fans(0.0)

func _physics_process(delta: float) -> void:
	if not _playing:
		return
	_t += delta
	_apply_fans(_t)
	_step_drops(delta)
	var fans_done := _t > (_last_frame() - 1.0) / FPS
	if fans_done and _drops.is_empty():
		_playing = false
		_set_fans_visible(false)
		finished.emit()

# ---- Abanicos ----

func _build() -> void:
	if not _fans.is_empty():
		return
	for i in FANS.size():
		var f: Array = FANS[i]
		var mesh := MeshInstance3D.new()
		mesh.name = "Abanico%d" % i
		mesh.mesh = _fan_mesh(f[0], f[1], f[2])
		mesh.material_override = fan_fine_material if f[5] else fan_material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.transform = Transform3D(_fan_basis(f).scaled(Vector3.ONE * spray_scale), Vector3.ZERO)
		add_child(mesh, false, Node.INTERNAL_MODE_FRONT)
		_fans.append(mesh)

static func _fan_basis(f: Array) -> Basis:
	var rot := Basis.IDENTITY
	match int(f[4]):
		1: rot = Basis(Vector3.FORWARD, PI * 0.5)
		2: rot = Basis(Vector3.UP, deg_to_rad(-14.0))
	return rot.scaled(Vector3.ONE * float(f[3]))

## Abanico plano en XZ que abre hacia -Z. UV.x radial, UV.y a traves (contrato del shader).
static func _fan_mesh(r0: float, r1: float, half_deg: float) -> ArrayMesh:
	var nr := 24
	var na := 48
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in nr + 1:
		for j in na + 1:
			var r := lerpf(r0, r1, float(i) / nr)
			var ang := deg_to_rad(-half_deg + 2.0 * half_deg * j / na)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(i) / nr, float(j) / na))
			st.add_vertex(Vector3(r * sin(ang), 0.0, -r * cos(ang)))
	for i in nr:
		for j in na:
			var a := i * (na + 1) + j
			var b := a + na + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(b + 1)
			st.add_index(a)
			st.add_index(b + 1)
			st.add_index(a + 1)
	return st.commit()

func _apply_fans(t: float) -> void:
	for i in _fans.size():
		var f: Array = FANS[i]
		var p := lerpf(-0.02, 1.0, smoothstep(_ft(f[6]), _ft(f[7]), t))
		var e := 1.3 * smoothstep(_ft(f[8]), _ft(f[9]), t)
		_fans[i].set_instance_shader_parameter(&"progress", p)
		_fans[i].set_instance_shader_parameter(&"erode", e)

func _set_fans_visible(on: bool) -> void:
	for mesh in _fans:
		mesh.visible = on

static func _ft(frame: float) -> float:
	return (frame - 1.0) / FPS

static func _last_frame() -> float:
	var last := 0.0
	for f: Array in FANS:
		last = maxf(last, float(f[9]))
	return last

# ---- Gotas ----

## Mismo hash que el shader (strand_hash): asi la gota sale justo de la punta que se dibuja.
static func _strand_hash(w: float) -> float:
	var x := sin(w * 12.9898) * 43758.5453
	return x - floor(x)

## Una gota por punta de strand largo, como en Blender: carriles no pegados al costado del abanico
## (donde el shader los afina hasta borrarlos) y con largo >= 0.6.
func _plan_drops() -> void:
	var tips: Array[Dictionary] = []
	for i: int in DROP_FANS:
		var f: Array = FANS[i]
		var mat := fan_fine_material if f[5] else fan_material
		var lanes := float(mat.get_shader_parameter(&"strands"))
		var len_base := float(mat.get_shader_parameter(&"strand_len_base"))
		var len_var := float(mat.get_shader_parameter(&"strand_len_var"))
		var to_world := global_transform * _fans[i].transform
		for k in int(lanes):
			var a := (k + 0.5) / lanes
			if 1.0 - absf(2.0 * a - 1.0) < 0.3:
				continue
			var len_k := len_base + _strand_hash(k) * len_var
			if len_k < 0.6:
				continue
			var ang := deg_to_rad(-f[2] + 2.0 * f[2] * a)
			var r := lerpf(f[0], f[1], len_k)
			var local := Vector3(sin(ang), 0.0, -cos(ang))
			var f_tip := lerpf(f[6], f[7], len_k)
			tips.append({
				pos = to_world * (local * r),
				dir = (to_world.basis * local).normalized(),
				spawn = _ft(clampf(roundf(f_tip), 6.0, 8.0)),
			})
	for i in range(tips.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp := tips[i]
		tips[i] = tips[j]
		tips[j] = tmp
	for tip in tips.slice(0, drop_count):
		tip.vel = tip.dir * _rng.randf_range(drop_speed.x, drop_speed.y) \
				+ Vector3.UP * _rng.randf_range(drop_lift.x, drop_lift.y)
		tip.size = _rng.randf_range(drop_size.x, drop_size.y)
		tip.node = null
		_drops.append(tip)

func _step_drops(delta: float) -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	for i in range(_drops.size() - 1, -1, -1):
		var d: Dictionary = _drops[i]
		if _t < d.spawn:
			continue
		if d.node == null:
			d.node = _make_drop()
		if _t > d.spawn + drop_max_life:
			_kill_drop(i)
			continue
		var from: Vector3 = d.pos
		var to: Vector3 = from + d.vel * delta
		if space != null:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD))
			if not hit.is_empty():
				_spawn_stain(hit.position, hit.normal, d.vel, d.size)
				_kill_drop(i)
				continue
		d.pos = to
		d.vel += Vector3.DOWN * gravity * delta
		_place_drop(d)

func _make_drop() -> MeshInstance3D:
	if _drop_mesh == null:
		_drop_mesh = SphereMesh.new()
		_drop_mesh.radius = 1.0
		_drop_mesh.height = 2.0
		_drop_mesh.radial_segments = 12
		_drop_mesh.rings = 6
	var node := MeshInstance3D.new()
	node.mesh = _drop_mesh
	node.material_override = drop_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.top_level = true
	add_child(node, false, Node.INTERNAL_MODE_FRONT)
	return node

## Gota estirada sobre su velocidad: el Z local apunta hacia donde va.
func _place_drop(d: Dictionary) -> void:
	var node: MeshInstance3D = d.node
	var vel: Vector3 = d.vel
	var size: float = d.size
	var basis := Basis.IDENTITY
	if vel.length_squared() > 0.0001:
		var up := Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT
		basis = Basis.looking_at(-vel, up)
	node.global_transform = Transform3D(
			basis.scaled_local(Vector3(size, size, size * (1.0 + vel.length() * 0.45))), d.pos)

func _kill_drop(i: int) -> void:
	var node: Node = _drops[i].node
	if node != null:
		node.queue_free()
	_drops.remove_at(i)

func _clear_drops() -> void:
	for i in range(_drops.size() - 1, -1, -1):
		_kill_drop(i)

# ---- Manchas ----

## Mancha plana sobre la superficie que toco la gota, alargada hacia donde venia. Vive en la escena
## actual con su propio Tween: crece en dos frames, queda `stain_hold` y el ruido se la come.
func _spawn_stain(at: Vector3, normal: Vector3, vel: Vector3, drop: float) -> void:
	var host := get_tree().current_scene if is_inside_tree() else null
	if host == null:
		return
	for i in range(_stains.size() - 1, -1, -1):
		if not is_instance_valid(_stains[i]):
			_stains.remove_at(i)
	while _stains.size() >= max_stains and not _stains.is_empty():
		_stains.pop_front().queue_free()
	var n := normal.normalized()
	var along := vel - n * vel.dot(n)
	if along.length_squared() < 0.0001:
		along = n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.FORWARD)
	along = along.normalized()
	var size := drop * _rng.randf_range(stain_scale.x, stain_scale.y)
	var stretch := 1.0 + minf(Vector2(vel.x, vel.z).length() * 0.12, 0.8)
	var basis := Basis(along, n, along.cross(n))
	var full := basis.scaled_local(Vector3(size * stretch, 1.0, size))
	var start := basis.scaled_local(Vector3(size * stretch * 0.7, 1.0, size * 0.7))
	var stain := MeshInstance3D.new()
	stain.mesh = _get_stain_mesh()
	stain.material_override = stain_material
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(stain)
	var pos := at + n * 0.02
	stain.global_transform = Transform3D(start, pos)
	stain.set_instance_shader_parameter(&"fade", 1.0)
	_stains.append(stain)
	var tween := stain.create_tween()
	tween.tween_property(stain, "global_transform", Transform3D(full, pos), 2.0 / FPS)
	tween.tween_interval(stain_hold)
	tween.tween_method(func(v: float) -> void: stain.set_instance_shader_parameter(&"fade", v),
			1.0, 0.0, stain_fade)
	tween.tween_callback(stain.queue_free)

## Mancha de Blender (SangreSlash_ManchaMesh): blob de 32 lados, radio ~0.5, en XZ con UV 0..1.
static func _get_stain_mesh() -> ArrayMesh:
	if _stain_mesh != null:
		return _stain_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 32
	var ring: Array[Vector3] = []
	for k in n:
		var a := TAU * k / n
		var r := 0.5 * (0.85 + 0.08 * sin(2.0 * a + 1.3) + 0.05 * sin(3.0 * a + 4.1)
				+ 0.03 * sin(5.0 * a + 2.2))
		ring.append(Vector3(r * cos(a), 0.0, r * sin(a)))
	for k in n:
		for v: Vector3 in [Vector3.ZERO, ring[(k + 1) % n], ring[k]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x + 0.5, v.z + 0.5))
			st.add_vertex(v)
	_stain_mesh = st.commit()
	return _stain_mesh
