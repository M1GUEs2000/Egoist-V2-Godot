class_name SpikeWall extends StaticBody3D

enum WorldMode { BOTH, LIVING, DEAD, TIMED }

## Pared de pinchos: al tocarla hace daÃ±o, aplica stun PUSH rojo y rebota perpendicularmente.
## La misma escena sirve para los dos mundos: `world` decide en cuál aparece y de qué color
## se pinta (naranja = vivo, morado = muerto — la convención vive en World.world_color).
## Se instancia una vez por mundo en test_scene; no hay dos .tscn.

## En qué mundo existe esta pared. Manda sobre el `affiliation` del WorldMembership hijo:
## se setea acá para que una instancia pueda cambiar de mundo con UNA línea en el .tscn
## (override de propiedad raíz), sin tener que hacer editable el nodo hijo.
@export_group("Mundo")
## En que mundo existe la pared. Ambos no se quema ni cambia de colision. Intermitente alterna
## entre vivo y muerto sola, sin tocar el mundo de nadie: cada vuelta se barre con su propia onda
## de world burn (ver los exports de abajo y WorldMembership.local_burn_enabled).
@export_enum("Ambos", "Vivo", "Muerto", "Intermitente") var world: int = 1
## Solo Intermitente: en que mundo arranca. Desde ahi alterna sola.
@export_enum("Vivo", "Muerto") var blink_start_world: int = 0
## Solo Intermitente: segundos que pasa en cada mundo. Es un unico intervalo, parejo en los dos
## lados — la pared esta presente tanto tiempo como ausente.
@export_range(0.1, 30.0, 0.05) var blink_interval := 3.0
## Solo Intermitente: velocidad del frente de SU onda de burn, en m/s. Mas alto = aparece de
## golpe; mas bajo = el fuego la cruza despacio y se ve venir.
@export_range(0.5, 80.0, 0.5) var blink_burn_speed := 12.0

@export_group("Hazard")
@export var stun_duration := 0.45
## Poise que come el pinche. Alto: un hazard debe quebrar en pocos toques, no solo raspar.
@export var stun_poise_damage := 6.0
@export var damage := 10.0
@export var push_horizontal_speed := 9.0
@export var push_vertical_speed := 5.5
@export var enemy_push_initial_speed := 7.268509
@export var enemy_push_acceleration := -25.0
## Inclinacion del arco del pinche, en grados. Cambia la forma, no donde cae.
@export var enemy_push_angle := 15.0
@export var hit_cooldown := 0.35
@export var hazard_stun_color := Color(1.0, 0.08, 0.12, 1.0)

## Cuánto más oscuros son los pinchos traseros respecto de los delanteros.
const BURN_SHADER: Shader = preload("res://visual/world_burn.gdshader")
const BURN_AFFILIATION_BOTH := 2
## Los GLB de pinchos comparten este contrato: superficie 0 = Contorno_Rojo, 1 = Interior_Pinchos.
const RED_OUTLINE_SURFACE := 0
const RED_OUTLINE_COLOR := Color(1.0, 0.0, 0.0, 1.0)
const BURN_FINISH_MARGIN := 1.4

var _last_hit_times: Dictionary[int, float] = {}
## Materiales de burn que llevan el color del mundo (todos menos el contorno rojo). Se guardan para
## poder RE-COLOREARLOS cuando la pared intermitente voltea: recrearlos dejaría a WorldMembership
## apuntando a materiales viejos y su onda local no barrería nada.
var _world_colored_materials: Array[ShaderMaterial] = []

@onready var _trigger: Area3D = $Trigger
@onready var _membership: WorldMembership = $WorldMembership

func _ready() -> void:
	collision_layer = World.LAYER_WORLD
	collision_mask = 0
	for collider: StaticBody3D in find_children("*", "StaticBody3D", true, false):
		collider.collision_layer = World.LAYER_WORLD
		collider.collision_mask = 0
	_trigger.collision_layer = 0
	_trigger.collision_mask = World.LAYER_PLAYER | World.LAYER_ENEMY
	_trigger.body_entered.connect(_on_body_entered)
	_apply_world_burn_materials()
	if _membership != null:
		_membership.mode = _membership_mode()
		_membership.affiliation = _membership_affiliation()
		_membership.hide_when_inactive = false
		_membership.other_world_echo_enabled = true
		# La distancia se traduce con la velocidad de CADA switch (el bloque de
		# esta sala usa 10, no necesariamente la velocidad global del tuning).
		_membership.other_world_echo_tail_distance = _world_burn_tail_distance()
		if world == WorldMode.TIMED:
			# La pared se voltea sola, así que la onda global del switch no la barre nunca: se
			# barre con la suya. Sin esto aparecería y desaparecería de golpe.
			_membership.shift_interval = blink_interval
			_membership.local_burn_enabled = true
			_membership.local_burn_speed = blink_burn_speed
		_membership.changed.connect(_on_membership_changed)
		_membership.refresh()  # el _ready del módulo ya corrió con la afiliación vieja

## Rayas y pinchos toman el color del mundo: la pared se lee de un vistazo como "esta es
## del mundo vivo/muerto". Los materiales se generan por código (los del .tscn son solo
## preview de editor) para que el color no quede duplicado en la escena.
func _apply_world_burn_materials() -> void:
	var affiliation := _shader_affiliation()
	var color := World.colors_tuning.prototype_both if affiliation == BURN_AFFILIATION_BOTH else World.world_color(_membership_affiliation())
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var is_outline := surface == RED_OUTLINE_SURFACE
			var surface_color := RED_OUTLINE_COLOR if is_outline else color
			var material := _burn_material(mesh.get_active_material(surface), affiliation, surface_color)
			mesh.set_surface_override_material(surface, material)
			if not is_outline:
				_world_colored_materials.append(material)

## Repinta al color del mundo nuevo sin tocar el contorno rojo ni recrear materiales. Sólo la
## pared intermitente lo necesita: el resto tiene afiliación fija y su color no cambia nunca.
func _refresh_world_color() -> void:
	var color := World.world_color(_membership.affiliation)
	for material in _world_colored_materials:
		material.set_shader_parameter(&"albedo_color", color)

func _burn_material(source: Material, affiliation: int, color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BURN_SHADER
	if source is StandardMaterial3D:
		var standard := source as StandardMaterial3D
		material.set_shader_parameter(&"albedo_texture", standard.albedo_texture)
	material.set_shader_parameter(&"affiliation", affiliation)
	material.set_shader_parameter(&"use_flat_color", true)
	material.set_shader_parameter(&"albedo_color", color)
	return material

func _shader_affiliation() -> int:
	return BURN_AFFILIATION_BOTH if world == WorldMode.BOTH else int(_membership_affiliation())

func _membership_mode() -> WorldMembership.Mode:
	match world:
		WorldMode.BOTH:
			return WorldMembership.Mode.BOTH
		WorldMode.TIMED:
			return WorldMembership.Mode.TIMED
		_:
			return WorldMembership.Mode.FIXED

func _membership_affiliation() -> World.Kind:
	if world == WorldMode.TIMED:
		return World.Kind.DEAD if blink_start_world == 1 else World.Kind.LIVING
	return World.Kind.DEAD if world == WorldMode.DEAD else World.Kind.LIVING

## WorldMembership recibe el switch al cruzar el centro; el eco espera el borde trasero del burn.
func _world_burn_tail_distance() -> float:
	var radius := 0.0
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var scale := mesh.global_transform.basis.get_scale()
		var bounds := mesh.get_aabb().size
		var scaled_size := Vector3(bounds.x * absf(scale.x), bounds.y * absf(scale.y), bounds.z * absf(scale.z))
		radius = maxf(radius, scaled_size.length() * 0.5)
	return radius + BURN_FINISH_MARGIN

func _on_body_entered(body: Node3D) -> void:
	if _membership != null and not _membership.is_active:
		return
	var player := body as Player
	var enemy := body as EnemyBase
	if player == null and enemy == null:
		return
	var body_id := body.get_instance_id()
	var last_hit := float(_last_hit_times.get(body_id, -999.0))
	if World.now() - last_hit < hit_cooldown:
		return
	_last_hit_times[body_id] = World.now()

	var push_dir := _normal_away_from(body.global_position)
	if player != null:
		player.take_damage(damage)
		player.try_apply_stun(
				stun_duration,
				stun_poise_damage,
				PlayerStun.Mode.PUSH,
				push_dir,
				push_horizontal_speed,
				push_vertical_speed,
				hazard_stun_color)
		player.restore_double_jump()
		player.restore_airdash()
		return
	var hazard_stun := StunSettings.new()
	hazard_stun.poise_damage = stun_poise_damage
	hazard_stun.grounded = stun_duration
	hazard_stun.airborne = stun_duration
	var enemy_push := PushSettings.new()
	enemy_push.angle_degrees = enemy_push_angle
	enemy_push.initial_speed = enemy_push_initial_speed
	enemy_push.acceleration = enemy_push_acceleration
	enemy.apply_spike_hit(damage, push_dir, hazard_stun, enemy_push, hazard_stun_color)

func _normal_away_from(world_position: Vector3) -> Vector3:
	var normal := global_basis.z.normalized()
	var to_player := world_position - global_position
	to_player.y = 0.0
	if to_player.length_squared() < 0.0001:
		return normal
	return normal if normal.dot(to_player) >= 0.0 else -normal

func _on_membership_changed(active: bool) -> void:
	if world == WorldMode.TIMED:
		_refresh_world_color()
	# WorldMembership puede refrescarse en medio de señales/flush de física (por ejemplo,
	# un hit que cambia de mundo). Godot bloquea cambiar Area3D.monitorable en ese punto.
	_trigger.set_deferred("monitoring", active)
	_trigger.set_deferred("monitorable", active)
	for shape in _trigger.find_children("*", "CollisionShape3D", true, false):
		(shape as CollisionShape3D).set_deferred("disabled", not active)
	# Algunas variantes envuelven un GLB que trae su propio StaticBody3D y colisión.
	# También se apaga al cambiar de mundo, sin reemplazar ni modificar esa colisión.
	for shape in find_children("*", "CollisionShape3D", true, false):
		(shape as CollisionShape3D).set_deferred("disabled", not active)
