class_name Hitbox extends Area3D
## Lo que golpea (unifica WeaponTraceHitbox / ConeLauncherHitbox / AirDiscHitbox de v1).
## Tonto a propósito: detecta Hurtboxes, deduplica por swing y entrega el golpe.
## Quién lo prende/apaga y qué pasa al conectar lo decide el dueño (arma/ataque) vía landed.

signal landed(hurtbox: Hurtbox, died: bool)
## Se emite ANTES de aplicar el daño de un golpe que sí va a conectar (no parriado). El dueño
## engancha reacciones que deben ocurrir primero: p.ej. el launcher lanza al enemigo aquí, así
## receive_hit ya lo ve en el aire y usa el stun aéreo (ex ConeLauncherHitbox: lanza y luego TakeHit).
signal about_to_hit(hurtbox: Hurtbox)
## El dueño del hurtbox parrió este golpe (melee mid-swing): no hubo daño (ex gizmo cyan de v1).
signal parried(hurtbox: Hurtbox)

@export var damage := 1.0
@export var stun: StunSettings
## Si el objetivo puede parriar (has_method try_parry) se le da la chance antes del daño.
## El launcher lo apaga: en v1 el cono nunca preguntaba parry (ver ConeLauncherHitbox).
@export var can_be_parried := true

## Menu F2 (ui/hitbox_debug_menu.gd): muestra los gizmos de los golpes del Player / de los
## enemigos. Se leen al abrir el swing y al cambiar los toggles del menú.
const DEBUG_GROUP := &"attack_hitbox_debug"
static var debug_show_player_attacks := true
static var debug_show_enemy_attacks := true

## Barrido entre frames (knobs en data/game_tuning.tres, grupo "Barrido de golpes").
static var _tuning: GameTuning = preload("res://data/game_tuning.tres")

## Quien ataca: su propia hurtbox se ignora (se setea al crear el arma/ataque).
var source: Node
## Filtro del ataque para contactos normales y barridos, antes del daño o el parry.
var contact_filter: Callable
## Proveedor opcional de poses cuando el arma conoce la trayectoria real de la hoja.
var sweep_path: Callable

var _already_hit: Array[Hurtbox] = []
## Cuenta los begin_swing: el remate diferido de uno viejo no pisa a uno nuevo.
var _swing_serial := 0
var _swing_active := false

## Gizmo de debug: dibuja el shape de la CollisionShape3D hija solo mientras el hitbox esta
## activo (begin_swing/end_swing), en vez de depender del "Visible Collision Shapes" del motor
## (ese es todo-o-nada, siempre prendido). Solo existe en builds de debug.
var _debug_gizmo: MeshInstance3D
## La CollisionShape3D que dibuja el gizmo. Un hitbox con varias shapes (la hoja light/heavy de la
## Espada) prende una sola a la vez: si cambio desde el ultimo swing, el gizmo se rearma.
var _debug_gizmo_shape: CollisionShape3D
## El dueño (arma) lo apaga con set_debug_enabled(false) si quiere ocultar sus gizmos sin
## tocar el resto de hitboxes. true por default: se ve mientras haya build de debug.
var _debug_enabled := true

## Barrido: la shape activa y su transform global en el tick de fisica anterior. Una hoja rapida
## (la Espada recorriendo su slash card, un golpe enemigo con attack_speed alto) puede saltar de un
## lado al otro de una Hurtbox entre dos ticks sin solaparla en ninguno, y area_entered no la ve.
var _sweep_shape: CollisionShape3D
var _sweep_prev := Transform3D.IDENTITY

func _ready() -> void:
	# Despues de todo lo que mueve la hoja en el tick (CardBlade, Pivot, el cuerpo): el barrido ve
	# la pose final del tick, no la del anterior.
	process_physics_priority = 100
	set_physics_process(false)
	monitoring = false
	monitorable = false
	collision_layer = 0
	# Hurtboxes, y las hojas enemigas en ventana de parry (solo cuentan si este hitbox parrea).
	collision_mask = World.LAYER_HURTBOX | World.LAYER_PARRY
	area_entered.connect(register_contact)
	if OS.is_debug_build():
		add_to_group(DEBUG_GROUP)
		_build_debug_gizmo()

## Varios hitboxes de la misma arma (hoja + disco aéreo) comparten el dedup:
## un enemigo cuenta una sola vez por swing aunque lo toquen los dos.
func share_already_hit(shared: Array[Hurtbox]) -> void:
	_already_hit = shared

## Prende/apaga el gizmo de este hitbox especifico. Si se apaga a mitad de un swing activo,
## se oculta al toque (no espera al end_swing).
func set_debug_enabled(enabled: bool) -> void:
	_debug_enabled = enabled
	refresh_debug_view()

func refresh_debug_view() -> void:
	if _debug_gizmo != null:
		_debug_gizmo.visible = _swing_active and _debug_enabled and _debug_side_shown()

## Reconstruye el wireframe cuando el dueño cambia el tamaño del shape con el swing ya abierto.
func refresh_debug_gizmo() -> void:
	if not OS.is_debug_build() or not _swing_active or not _debug_enabled or not _debug_side_shown():
		return
	_build_debug_gizmo()
	if _debug_gizmo != null:
		_debug_gizmo.visible = true

## Expone esta hoja como blanco de parry mientras su ventana esta abierta: una hoja que parrea y la
## toca parrea a su dueño (ver _on_blade_clash). Lo maneja MeleeAttack con su ventana.
## Diferido: la ventana se cierra tambien desde señales de fisica (un golpe que stunea al dueño en
## pleno ataque), donde el motor no deja cambiar `monitorable` en el acto.
func set_parryable(open: bool) -> void:
	set_deferred(&"collision_layer", World.LAYER_PARRY if open else 0)
	set_deferred(&"monitorable", open)

## Este swing ya le entro a `hurtbox` (o lo parrio): el dedup del swing lo tiene anotado.
func has_hit(hurtbox: Hurtbox) -> bool:
	return hurtbox in _already_hit

## Este swing ya conecto con alguien.
func has_landed() -> bool:
	return not _already_hit.is_empty()

## El dueño llama esto al iniciar un swing: limpia dedup y prende detección.
func begin_swing(sample_between_ticks := true) -> void:
	_already_hit.clear()
	_swing_active = true
	monitoring = true
	_swing_serial += 1
	# Diferido: el dueño puede haber cambiado la shape activa con `set_deferred(disabled)` en este
	# mismo frame (la Espada cambia de hoja light/heavy al arrancar el paso). Corriendo ya, el gizmo
	# y el chequeo de lo solapado usaban la hoja ANTERIOR. Lo diferido corre en orden, despues del
	# cambio de shape.
	_finish_begin_swing.call_deferred(_swing_serial, sample_between_ticks)

func _finish_begin_swing(serial: int, sample_between_ticks: bool) -> void:
	if serial != _swing_serial or not monitoring:
		return  # se cerro (o se reabrio) antes de llegar
	# Se rearma en cada swing: el dueño puede cambiar la shape activa, su tamaño (la hoja enemiga
	# escala el radio por paso) o moverla entre golpes, y un gizmo viejo quedaba desfasado.
	if OS.is_debug_build():
		_build_debug_gizmo()
	refresh_debug_view()
	# El barrido arranca de la pose del solape inicial, no del primer tick: la carta
	# avanza con curva EXPO (sale rapido y frena), asi que en el primer tick la hoja ya recorrio
	# cerca de la mitad del arco. Arrancando del primer tick, ese tramo —el mas rapido del golpe—
	# nunca se probaba y los golpes aereos cortos pasaban por encima del enemigo sin registrarlo.
	var col := _find_collision_shape()
	_sweep_shape = col
	if col != null:
		_sweep_prev = col.global_transform
	set_physics_process(sample_between_ticks and _tuning.hitbox_sweep_enabled)
	_check_already_overlapping(serial)

func end_swing() -> void:
	_swing_active = false
	_swing_serial += 1
	_apply_monitoring_off.call_deferred(_swing_serial)
	set_physics_process(false)
	_sweep_shape = null
	if _debug_gizmo != null:
		_debug_gizmo.visible = false

func _apply_monitoring_off(serial: int) -> void:
	if serial == _swing_serial:
		monitoring = false

## area_entered solo dispara en la transicion "no solapado -> solapado". Pegado al enemigo la hoja
## puede arrancar el swing ya adentro de la Hurtbox (mas grande que la colision fisica) y esa
## transicion nunca ocurre, asi que el golpe nunca conecta. Se busca a mano lo que ya esta
## solapado en el instante en que se prende monitoring, igual que el sweep del dash cargado.
func _check_already_overlapping(serial: int) -> void:
	var col := _find_collision_shape()
	if col == null or col.shape == null:
		return
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = col.shape
	query.transform = col.global_transform
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for result in get_world_3d().direct_space_state.intersect_shape(query):
		if not _swing_active or serial != _swing_serial:
			return
		var area := result.get("collider") as Area3D
		if area != null:
			register_contact(area)

## Anti-tunneling: con la ventana abierta, cada tick prueba la shape en poses intermedias entre la
## del tick anterior y la actual. Las poses salen de la rotacion alrededor de un punto fijo (tornillo)
## y no de un lerp de posiciones: la hoja que gira alrededor del Pivot recorre el arco, no la cuerda,
## y un golpe que solo traslada (proyectil, estocada) queda en linea recta. Todo lo que encuentra pasa
## por register_contact: el dedup del swing evita cobrar dos veces lo que area_entered tambien ve.
func _physics_process(_delta: float) -> void:
	sample_sweep()

## La última muestra también se puede tomar al cerrar una ventana por su duración.
func sample_sweep() -> void:
	if not _swing_active or not is_physics_processing():
		return
	var col := _find_collision_shape()
	if col == null or col.shape == null:
		_sweep_shape = null
		return
	var current := col.global_transform
	if col != _sweep_shape:
		# El dueño cambio de shape a mitad de ventana (hoja light/heavy): no hay recorrido valido
		# desde la anterior, se arranca de aca. El primer tick ya trae la pose de begin_swing.
		_sweep_shape = col
		_sweep_prev = current
		return
	var prev := _sweep_prev
	_sweep_prev = current
	if sweep_path.is_valid():
		var poses: Array[Transform3D] = sweep_path.call(col, _tuning.hitbox_sweep_max_substeps)
		if not poses.is_empty():
			_sweep_prev = poses.back()
			_check_sweep_poses(col.shape, poses)
			return
	_sweep_between(col.shape, prev, current)

func _sweep_between(shape: Shape3D, from: Transform3D, to: Transform3D) -> void:
	# Movimiento del tick como rotacion `angle` sobre `axis` por un centro `center`, mas un avance
	# `along` sobre el eje (la parte que no es giro).
	var rot := to.basis.orthonormalized() * from.basis.orthonormalized().inverse()
	var q := rot.get_rotation_quaternion()
	var angle := q.get_angle()
	var translation := to.origin - rot * from.origin
	var axis := Vector3.UP
	var center := Vector3.ZERO
	var along := translation
	var rotates := angle > 0.001
	if rotates:
		axis = q.get_axis().normalized()
		along = axis * translation.dot(axis)
		var planar := translation - along
		center = 0.5 * (planar + axis.cross(planar) / tan(angle * 0.5))
	# Cuantas poses: lo que recorre la punta de la shape contra su grosor.
	var thickness := _shape_thickness(shape)
	if thickness <= 0.0:
		return
	var reach := _shape_reach(shape)
	var travel := from.origin.distance_to(to.origin) + angle * reach
	var step := thickness * _tuning.hitbox_sweep_step
	if step <= 0.0 or travel <= step:
		return  # se movio menos que su grosor: area_entered ya cubre el tick
	var substeps := mini(ceili(travel / step), _tuning.hitbox_sweep_max_substeps)
	var poses: Array[Transform3D] = []
	for i in range(1, substeps + 1):
		var s := float(i) / substeps
		if rotates:
			var rot_s := Basis(axis, angle * s)
			poses.append(Transform3D(rot_s * from.basis,
					rot_s * from.origin + center - rot_s * center + along * s))
		else:
			poses.append(Transform3D(from.basis, from.origin + translation * s))
	_check_sweep_poses(shape, poses)

func _check_sweep_poses(shape: Shape3D, poses: Array[Transform3D]) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var space := get_world_3d().direct_space_state
	var serial := _swing_serial
	for pose in poses:
		if not _swing_active or serial != _swing_serial:
			return
		query.transform = pose
		for result in space.intersect_shape(query):
			if not _swing_active or serial != _swing_serial:
				return
			var area := result.get("collider") as Area3D
			if area != null:
				register_contact(area)

## La medida mas fina de la shape: lo que una pose puede avanzar sin dejar huecos.
static func _shape_thickness(shape: Shape3D) -> float:
	if shape is BoxShape3D:
		var size := (shape as BoxShape3D).size
		return minf(size.x, minf(size.y, size.z))
	if shape is SphereShape3D:
		return (shape as SphereShape3D).radius * 2.0
	if shape is CapsuleShape3D:
		return (shape as CapsuleShape3D).radius * 2.0
	return 0.0

## Distancia del centro de la shape a su punto mas lejano: cuanto suma el giro en la punta.
static func _shape_reach(shape: Shape3D) -> float:
	if shape is BoxShape3D:
		return (shape as BoxShape3D).size.length() * 0.5
	if shape is SphereShape3D:
		return (shape as SphereShape3D).radius
	if shape is CapsuleShape3D:
		return maxf((shape as CapsuleShape3D).height * 0.5, (shape as CapsuleShape3D).radius)
	return 0.0

func register_contact(area: Area3D) -> void:
	if not _swing_active:
		return
	var blade := area as Hitbox
	if blade != null:
		_on_blade_clash(blade)
		return
	var hurtbox := area as Hurtbox
	if hurtbox == null or hurtbox in _already_hit:
		return
	if source != null and hurtbox.owner_node == source:
		return
	# Un hurtbox que no puede recibir el golpe NO es un impacto: no se anota en el dedup, no emite
	# `landed` y por lo tanto no dibuja VFX, no sacude la camara ni alimenta combo/meter/push.
	#
	# El caso que lo destapo es el enemigo del OTRO mundo: sigue visible como cascara pero es
	# intangible, y `receive_hit` ya le negaba el daño... pero `landed` salia igual y el arma le
	# pintaba el tajo encima. La puerta no es `area_entered` —ahi el motor respeta el
	# `monitorable = false` que le pone EnemyBase—, sino el shape query de
	# `_check_already_overlapping`, que solo mira `collision_layer`. Mismo agujero para un cuerpo
	# ya muerto, que apaga su hurtbox por la misma via.
	if not hurtbox.can_receive_hit():
		return
	if contact_filter.is_valid() and not contact_filter.call(hurtbox):
		return
	var direction := (hurtbox.global_position - global_position).normalized()
	var target := hurtbox.owner_node
	var attacker_enemy := source as EnemyBase
	var target_enemy := target as EnemyBase
	if attacker_enemy != null and target_enemy != null \
			and not EnemyBase.can_damage_enemy(attacker_enemy, target_enemy):
		return
	# Choque con un parry: el dueño del hurtbox tiene su propio golpe ya encima de este atacante y
	# el atacante esta en su ventana, asi que ese golpe lo parrea (este frame o el siguiente). Este
	# no cuenta: no se anota en el dedup ni hace daño, gane quien gane el orden de las señales.
	if target != null and target.has_method("wins_parry_clash") 			and target.call("wins_parry_clash", source):
		return
	_already_hit.append(hurtbox)
	# Parry ofensivo: si el dueño puede parriar ESTE golpe ahora mismo (melee mid-swing en su ventana),
	# se auto-stunea y el golpe NO hace daño (ex WeaponTraceHitbox: TryParry antes de TakeHit).
	if can_be_parried and target != null and target.has_method("try_parry") \
			and target.call("try_parry", source, direction):
		parried.emit(hurtbox)
		return
	# Parry defensivo: el objetivo (Player con ventana RT abierta) parrea el golpe entrante sin
	# recibir daño ni stun, y el atacante pierde el mismo poise que en un parry ofensivo.
	if target != null and target.has_method("try_defensive_parry") \
			and target.call("try_defensive_parry", source, direction):
		return
	about_to_hit.emit(hurtbox)  # reacciones pre-daño (ej: el launcher lanza primero)
	var died := hurtbox.receive_hit(source, damage, direction, stun)
	landed.emit(hurtbox, died)

## Choque de armas: esta hoja toco la hoja de un enemigo en su ventana de parry. Es el mismo parry
## que pegarle al cuerpo en ventana (`try_parry` del dueño de la otra hoja, y `parried` con su
## Hurtbox), solo que el contacto es entre armas. Solo parrea quien tiene `current_parry_poise` (el
## Player): un enemigo que roce la hoja de otro no hace nada.
func _on_blade_clash(blade: Hitbox) -> void:
	if not can_be_parried or source == null or not source.has_method("current_parry_poise"):
		return
	var enemy := blade.source
	if enemy == null or not enemy.has_method("try_parry"):
		return
	var hurtbox := enemy.get("hurtbox") as Hurtbox
	if hurtbox == null or hurtbox in _already_hit or not hurtbox.can_receive_hit():
		return
	if contact_filter.is_valid() and not contact_filter.call(hurtbox):
		return
	var direction := (blade.global_position - global_position).normalized()
	if enemy.call("try_parry", source, direction):
		_already_hit.append(hurtbox)
		parried.emit(hurtbox)

## El menu F2 deja ver los golpes de este lado (enemigo o Player)?
func _debug_side_shown() -> bool:
	return debug_show_enemy_attacks if source is EnemyBase else debug_show_player_attacks

## Wireframe liviano (aristas o tres circulos) de `shape` en su espacio local; null si el tipo de
## shape no se dibuja. Lo usa tambien el menu F2 para las hurtboxes.
static func wireframe_mesh(shape: Shape3D) -> ArrayMesh:
	var verts := PackedVector3Array()
	_append_shape_wireframe(shape, verts)
	if verts.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh

## Arma un wireframe rojo del shape de la CollisionShape3D activa (misma transform local:
## sigue al hitbox si este se mueve/orbita) y lo deja oculto hasta el primer begin_swing().
func _build_debug_gizmo() -> void:
	if _debug_gizmo != null:
		_debug_gizmo.queue_free()
		_debug_gizmo = null
	var col := _find_collision_shape()
	_debug_gizmo_shape = col
	if col == null or col.shape == null:
		return
	var mesh := wireframe_mesh(col.shape)
	if mesh == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.0, 0.0)
	mat.no_depth_test = true
	_debug_gizmo = MeshInstance3D.new()
	_debug_gizmo.mesh = mesh
	_debug_gizmo.material_override = mat
	_debug_gizmo.visible = false
	# Hijo de la shape y no del hitbox: la sigue si el dueño la mueve a mitad del golpe.
	col.add_child(_debug_gizmo)

## La primera CollisionShape3D prendida: un hitbox con varias shapes usa la que este activa.
func _find_collision_shape() -> CollisionShape3D:
	for child in get_children():
		if child is CollisionShape3D and not (child as CollisionShape3D).disabled:
			return child
	return null

static func _append_shape_wireframe(shape: Shape3D, verts: PackedVector3Array) -> void:
	if shape is BoxShape3D:
		_append_box_wireframe((shape as BoxShape3D).size * 0.5, verts)
	elif shape is SphereShape3D:
		_append_sphere_wireframe((shape as SphereShape3D).radius, verts)
	elif shape is CapsuleShape3D:
		_append_capsule_wireframe(shape as CapsuleShape3D, verts)
	# Otros Shape3D (no usados hoy por ninguna arma) quedan sin gizmo en vez de romper.

static func _append_box_wireframe(half: Vector3, verts: PackedVector3Array) -> void:
	var c := [
		Vector3(-half.x, -half.y, -half.z), Vector3(half.x, -half.y, -half.z),
		Vector3(half.x, -half.y, half.z), Vector3(-half.x, -half.y, half.z),
		Vector3(-half.x, half.y, -half.z), Vector3(half.x, half.y, -half.z),
		Vector3(half.x, half.y, half.z), Vector3(-half.x, half.y, half.z),
	]
	var edges := [
		[0, 1], [1, 2], [2, 3], [3, 0],
		[4, 5], [5, 6], [6, 7], [7, 4],
		[0, 4], [1, 5], [2, 6], [3, 7],
	]
	for e in edges:
		verts.append(c[e[0]])
		verts.append(c[e[1]])

## axis 0 = circulo en YZ, 1 = XZ, 2 = XY.
static func _append_circle(radius: float, axis: int, verts: PackedVector3Array, segments := 24) -> void:
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		verts.append(_circle_point(radius, axis, a0))
		verts.append(_circle_point(radius, axis, a1))

static func _circle_point(radius: float, axis: int, angle: float) -> Vector3:
	var x := cos(angle) * radius
	var y := sin(angle) * radius
	match axis:
		0: return Vector3(0.0, x, y)
		1: return Vector3(x, 0.0, y)
		_: return Vector3(x, y, 0.0)

static func _append_sphere_wireframe(radius: float, verts: PackedVector3Array) -> void:
	_append_circle(radius, 0, verts)
	_append_circle(radius, 1, verts)
	_append_circle(radius, 2, verts)

static func _append_capsule_wireframe(shape: CapsuleShape3D, verts: PackedVector3Array) -> void:
	# Contorno de la capsula (eje Y): un anillo arriba y otro abajo del tramo recto, y dos perfiles
	# (planos XY y YZ) hechos de dos semicirculos unidos por rectas.
	var half_seg := maxf(shape.height * 0.5 - shape.radius, 0.0)
	var r := shape.radius
	for y in [half_seg, -half_seg]:
		var ring_start := verts.size()
		_append_circle(r, 1, verts)
		for v in range(ring_start, verts.size()):
			verts[v] += Vector3(0.0, y, 0.0)
	for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var segments := 12
		for i in segments:
			for cap in [1.0, -1.0]:
				var a0 := PI * i / segments
				var a1 := PI * (i + 1) / segments
				verts.append(side * cos(a0) * r + Vector3.UP * (sin(a0) * r * cap + half_seg * cap))
				verts.append(side * cos(a1) * r + Vector3.UP * (sin(a1) * r * cap + half_seg * cap))
		for x in [r, -r]:
			verts.append(side * x + Vector3.UP * half_seg)
			verts.append(side * x + Vector3.UP * -half_seg)
