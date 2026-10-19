class_name PlayerBlood extends GPUParticles3D
## Sangre del golpe recibido: una rafaga de gotas que sale del pecho hacia donde pego el golpe.
## One-shot y `top_level`, asi las gotas viven en el mundo y el giro del player no se las lleva.
## Se instancia por codigo en Player._ready; los numeros viven en PlayerTuning ("Golpe recibido").

var _tuning: PlayerTuning
var _process_material: ParticleProcessMaterial

func setup(tuning: PlayerTuning) -> void:
	_tuning = tuning
	top_level = true
	one_shot = true
	emitting = false
	explosiveness = 1.0
	local_coords = false
	_process_material = ParticleProcessMaterial.new()
	_process_material.gravity = Vector3(0.0, -14.0, 0.0)
	_process_material.spread = 40.0
	_process_material.damping_min = 1.0
	_process_material.damping_max = 3.0
	process_material = _process_material
	var quad := QuadMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	quad.material = material
	draw_pass_1 = quad
	_apply_tuning()

## Escupe sangre desde `at` hacia `direction` (la del golpe; cero = hacia arriba).
func burst(at: Vector3, direction: Vector3) -> void:
	if _tuning == null or _tuning.blood_amount <= 0:
		return
	_apply_tuning()
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.UP
	dir.y = maxf(dir.y, 0.25)
	_process_material.direction = dir.normalized()
	global_position = at
	restart()
	emitting = true

func _apply_tuning() -> void:
	amount = maxi(1, _tuning.blood_amount)
	lifetime = maxf(0.05, _tuning.blood_lifetime)
	_process_material.initial_velocity_min = _tuning.blood_speed * 0.5
	_process_material.initial_velocity_max = _tuning.blood_speed
	_process_material.color = _tuning.blood_color
	_process_material.scale_min = 0.6
	_process_material.scale_max = 1.2
	(draw_pass_1 as QuadMesh).size = Vector2.ONE * _tuning.blood_size
