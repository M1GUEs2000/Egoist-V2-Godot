class_name EnemyBounceHitbox extends Area3D
## Volumen desde el que se puede pedir el rebote sobre un enemigo. Es una esfera centrada en la
## capsula del cuerpo (la ubica EnemyBase), cuyo radio se edita desde la escena del enemigo
## (bounce_hitbox_radius en EnemyBase).
##
## No bloquea movimiento ni participa en daño: solo avisa contacto. Basta con que la capsula del
## jugador TOQUE la esfera (solape de shapes del Area3D), no hace falta tener el cuerpo adentro. La
## reaccion (impulso del jugador, stun y push del enemigo) la decide PlayerEnemyBounce.

## Menu F2 (ui/hitbox_debug_menu.gd): muestra u oculta el wireframe de todas las esferas. Solo
## dibujo: la esfera sigue funcionando igual. Tras cambiarlo, `refresh_debug_view` en cada una
## (grupo GROUP).
static var debug_show := true

const GROUP := &"enemy_bounce_hitbox"

var _enemy: EnemyBase
## La esfera esta prendida (set_active). El wireframe se ve si esta prendida y `debug_show`.
var _active := true
var _shape: CollisionShape3D
var _radius := 1.0
## Cuerpos del jugador dentro de la esfera ahora mismo. El contacto se refresca cada frame mientras
## haya alguno: avisando solo en `body_entered` la gracia vencia con el jugador todavia adentro,
## que es justo el caso de caer pegado al enemigo.
var _inside: Array[Node3D] = []
var _debug_mesh: MeshInstance3D
var _debug_material: StandardMaterial3D

const _COLOR_IDLE := Color(0.15, 0.75, 1.0, 0.55)     # cian: la esfera existe, nadie adentro
const _COLOR_CONTACT := Color(0.25, 1.0, 0.35, 0.95)  # verde: hay contacto, el rebote es pedible

func setup(enemy: EnemyBase, radius: float, debug_draw := false) -> void:
	_enemy = enemy
	_radius = maxf(0.01, radius)
	name = "BounceHitbox"
	add_to_group(GROUP)
	collision_layer = 0
	collision_mask = World.LAYER_PLAYER
	monitorable = false
	monitoring = true
	_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = _radius
	_shape.shape = sphere
	add_child(_shape)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if debug_draw:
		_build_debug_view()
	set_physics_process(false)

## Wireframe de la esfera real (misma forma y mismo transform que el CollisionShape3D, no una copia
## aparte que pueda desincronizarse). Sin sombreado y sin depth test: se ve a traves del enemigo,
## que es justamente para lo que sirve. Es ayuda de tuning, no toca ninguna colision.
func _build_debug_view() -> void:
	_debug_material = StandardMaterial3D.new()
	_debug_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_debug_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_debug_material.no_depth_test = true
	_debug_material.albedo_color = _COLOR_IDLE
	_debug_mesh = MeshInstance3D.new()
	_debug_mesh.name = "DebugSphere"
	_debug_mesh.mesh = ImmediateMesh.new()
	_debug_mesh.material_override = _debug_material
	_debug_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debug_mesh.visible = debug_show
	add_child(_debug_mesh)
	var mesh := _debug_mesh.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	const SEGMENTS := 24
	# Circulo en YZ (eje X)
	for i in SEGMENTS:
		var a0 := TAU * i / SEGMENTS
		var a1 := TAU * (i + 1) / SEGMENTS
		mesh.surface_add_vertex(Vector3(0.0, cos(a0) * _radius, sin(a0) * _radius))
		mesh.surface_add_vertex(Vector3(0.0, cos(a1) * _radius, sin(a1) * _radius))
	# Circulo en XZ (eje Y)
	for i in SEGMENTS:
		var a0 := TAU * i / SEGMENTS
		var a1 := TAU * (i + 1) / SEGMENTS
		mesh.surface_add_vertex(Vector3(cos(a0) * _radius, 0.0, sin(a0) * _radius))
		mesh.surface_add_vertex(Vector3(cos(a1) * _radius, 0.0, sin(a1) * _radius))
	# Circulo en XY (eje Z)
	for i in SEGMENTS:
		var a0 := TAU * i / SEGMENTS
		var a1 := TAU * (i + 1) / SEGMENTS
		mesh.surface_add_vertex(Vector3(cos(a0) * _radius, sin(a0) * _radius, 0.0))
		mesh.surface_add_vertex(Vector3(cos(a1) * _radius, sin(a1) * _radius, 0.0))
	mesh.surface_end()

## Sigue la actividad por mundo y la muerte del enemigo: un enemigo apagado no es plataforma.
func set_active(active: bool) -> void:
	set_deferred("monitoring", active)
	if not active:
		_inside.clear()
		set_physics_process(false)
	# El wireframe sigue el estado REAL de la esfera: si desaparece es porque el enemigo dejo de ser
	# plataforma (muerto o fuera del mundo activo), no porque el dibujo se haya perdido.
	_active = active
	refresh_debug_view()

## Aplica `debug_show` y el estado de la esfera al wireframe (si la escena del enemigo lo pidio).
func refresh_debug_view() -> void:
	if _debug_mesh != null:
		_debug_mesh.visible = _active and debug_show
		_paint_debug()

func _on_body_entered(body: Node3D) -> void:
	if _bounce_of(body) == null:
		return
	if not _inside.has(body):
		_inside.append(body)
	set_physics_process(true)
	_paint_debug()
	_report(body)

func _on_body_exited(body: Node3D) -> void:
	_inside.erase(body)
	if _inside.is_empty():
		set_physics_process(false)
	_paint_debug()

func _paint_debug() -> void:
	if _debug_material != null:
		_debug_material.albedo_color = _COLOR_CONTACT if not _inside.is_empty() else _COLOR_IDLE

func _physics_process(_delta: float) -> void:
	for body in _inside:
		if is_instance_valid(body):
			_report(body)

func _report(body: Node3D) -> void:
	if _enemy == null or not is_instance_valid(_enemy):
		return
	var bounce := _bounce_of(body)
	if bounce != null:
		bounce.remember_contact(_enemy, _normal_for(_center_of(body)))

func _bounce_of(body: Node3D) -> PlayerEnemyBounce:
	return body.get_node_or_null("EnemyBounce") as PlayerEnemyBounce

## El origen del Player esta en los pies. Medir desde ahi clasifica un contacto lateral bajo como
## cara inferior, y el rebote lateral se degrada a stomp (normal sin componente horizontal). La
## cara se decide desde el centro del cuerpo.
func _center_of(body: Node3D) -> Vector3:
	var shape := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	return shape.global_position if shape != null else body.global_position

## Normal de la esfera en el punto de contacto: direccion desde el centro hacia el punto.
func _normal_for(point: Vector3) -> Vector3:
	var local := _shape.global_position.direction_to(point)
	if local == Vector3.ZERO:
		local = Vector3.UP
	return local.normalized()
