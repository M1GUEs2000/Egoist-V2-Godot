class_name VfxTraversalBounce extends Node3D
## Estallido de traversal: fragmentos con volumen que salen del punto de contacto. A diferencia de
## VfxRadialBurst, la silueta principal no es una corona plana: cada cono apunta a una profundidad
## distinta para que se lea desde la camara isometrica y contra una pared.

signal finished

@export var one_shot := true
## Vida total del flash y de los fragmentos. Las motas terminan apenas despues.
@export_range(0.05, 1.0, 0.01) var duration := 0.16
## Cantidad de fragmentos 3D. Diez mantiene la silueta agresiva sin convertirse en ruido.
@export_range(4, 20, 1) var streak_count := 10
## Longitud minima y maxima de los picos, en metros.
@export var streak_min_length := 0.38
@export var streak_max_length := 1.15
## Brillo HDR del blanco; el WorldEnvironment se encarga del bloom.
@export_range(1.0, 12.0, 0.1) var brightness := 4.5
## Blanco conserva el impacto común; VfxInjector lo reemplaza para variantes como sprint_boost.
@export var tint_color := Color.WHITE

@onready var _core: MeshInstance3D = $Core
@onready var _sparks: GPUParticles3D = $Sparks

var _streaks: Array[Node3D] = []
var _streak_material: StandardMaterial3D
var _core_material: StandardMaterial3D
var _tween: Tween

const DIRECTIONS: Array[Vector3] = [
	Vector3(0.95, 0.10, 0.28), Vector3(-0.83, 0.42, 0.36),
	Vector3(0.18, 0.96, -0.28), Vector3(-0.24, -0.78, 0.58),
	Vector3(0.51, -0.18, -0.84), Vector3(-0.62, 0.12, -0.77),
	Vector3(0.32, 0.60, 0.74), Vector3(-0.12, -0.97, -0.20),
	Vector3(0.78, -0.49, 0.37), Vector3(-0.55, 0.70, -0.45),
]

func _ready() -> void:
	_core_material = _core.material_override as StandardMaterial3D
	_build_streaks()
	_core.visible = false

func play() -> void:
	if _tween != null:
		_tween.kill()
	_build_streaks()
	_apply_tint()
	_core.visible = true
	_core.scale = Vector3.ONE * 0.12
	if _sparks != null:
		_sparks.restart()
	for streak in _streaks:
		streak.visible = true
		streak.scale = Vector3(1.0, 0.08, 1.0)
	_apply_progress(0.0)
	_tween = create_tween()
	_tween.tween_method(_apply_progress, 0.0, 1.0, duration)
	_tween.finished.connect(_finish, CONNECT_ONE_SHOT)

func _build_streaks() -> void:
	if not _streaks.is_empty():
		return
	_streak_material = StandardMaterial3D.new()
	_streak_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_streak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_streak_material.albedo_color = tint_color
	_streak_material.emission_enabled = true
	_streak_material.emission = tint_color
	_streak_material.emission_energy_multiplier = brightness
	_streak_material.disable_receive_shadows = true
	for index in streak_count:
		var direction := DIRECTIONS[index % DIRECTIONS.size()].normalized()
		var length := lerpf(streak_min_length, streak_max_length,
				float(index % 7) / 6.0)
		var pivot := Node3D.new()
		pivot.name = "Streak%d" % index
		pivot.basis = Basis(Quaternion(Vector3.UP, direction))
		add_child(pivot)
		var cone := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = 0.055 if index % 3 else 0.085
		mesh.height = length
		mesh.radial_segments = 4
		mesh.rings = 1
		cone.mesh = mesh
		cone.material_override = _streak_material
		cone.position = Vector3.UP * length * 0.5
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(cone)
		_streaks.append(pivot)

func _apply_tint() -> void:
	if _streak_material != null:
		_streak_material.emission = tint_color
	if _core_material != null:
		_core_material.emission_enabled = true
		_core_material.emission = tint_color
	if _sparks != null:
		var quad := _sparks.draw_pass_1 as QuadMesh
		var spark_material: StandardMaterial3D
		if quad != null:
			spark_material = quad.material as StandardMaterial3D
		if spark_material != null:
			spark_material.albedo_color = tint_color
			spark_material.emission_enabled = true
			spark_material.emission = tint_color
			spark_material.emission_energy_multiplier = brightness

func _apply_progress(progress: float) -> void:
	var expand := lerpf(0.08, 1.0, sin(progress * PI * 0.5))
	for streak in _streaks:
		streak.scale = Vector3(1.0, expand, 1.0)
	if _core != null:
		_core.scale = Vector3.ONE * lerpf(0.12, 0.62, sin(progress * PI))
	var alpha := pow(1.0 - progress, 1.8)
	if _streak_material != null:
		_streak_material.albedo_color = Color(tint_color, alpha)
		_streak_material.emission_energy_multiplier = brightness * alpha
	if _core_material != null:
		_core_material.albedo_color = Color(tint_color, alpha)
		_core_material.emission_energy_multiplier = brightness * alpha

func _finish() -> void:
	_core.visible = false
	for streak in _streaks:
		streak.visible = false
	if _sparks != null and _sparks.emitting:
		_sparks.finished.connect(func() -> void: finished.emit(), CONNECT_ONE_SHOT)
	else:
		finished.emit()
