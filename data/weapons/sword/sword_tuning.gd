@tool
class_name SwordTuning extends WeaponTuning
## Ataques de la Espada ordenados por botón y por tramo.

## Escenas fijas de los X direccionales. Su aspecto se ajusta en cada escena.
const EXTENSION_VFX := preload("res://visual/vfx_light_blade.tscn")
const THRUST_BURST_VFX := preload("res://visual/vfx_explosion_azul.tscn")
const BLOOD_VFX := preload("res://visual/vfx_blood_spray.tscn")

@export_category("X")

@export_group("Aéreo")
## Combo aéreo de X.
@export var air_combo: AttackSequence
## Multiplicador de alcance del hachazo aéreo.
@export var air_finisher_hitbox_v_scale := 1.5
## X cargado aéreo normal.
@export var charged_x_sequence: AttackSequence
## X cargado aéreo con sweet spot.
@export var charged_x_sweet_sequence: AttackSequence
@export var charged_x_air_options: Array[SwordMove] = []

@export_subgroup("Stab del sweet spot", "stab_")
## Activa el agarre del X cargado aéreo en sweet spot.
@export var stab_enabled := true
@export_range(0.0, 2.0, 0.05) var stab_float_duration := 0.3
@export_range(0.0, 1.0, 0.05) var stab_float_fall_scale := 0.1
@export_range(0.1, 5.0, 0.05) var stab_duration := 1.0
@export_range(0.0, 3.0, 0.05) var stab_gap := 0.9
@export_range(0.0, 40.0, 0.5) var stab_camera_distance := 10.0
@export_range(0.0, 3.0, 0.05) var stab_camera_focus_height := 1.0
## Alineación mínima del stick para leer adelante o atrás en el agarre.
@export_range(0.0, 1.0, 0.05) var stab_direction_dot := 0.5
@export_range(0.0, 200.0, 5.0) var stab_jump_power_percent := 100.0
@export_range(0.0, 90.0, 1.0) var stab_jump_angle := 45.0
@export_range(0.0, 90.0, 1.0) var stab_jump_neutral_angle := 90.0
@export var stab_jump_stun: StunSettings
@export var stab_jump_enemy_push: PushSettings
@export var stab_back_x_sequence: AttackSequence
@export var stab_forward_x_sequence: AttackSequence

@export_subgroup("Sweet spot de Dash", "dash_air_sweet_")
@export_range(1, 10, 1) var dash_air_sweet_passes := 4
@export_range(0.02, 0.5, 0.01, "suffix:s") var dash_air_sweet_pass_time := 0.08
## Metros que sobrepasa el centro del enemigo en cada pasada.
@export_range(0.5, 6.0, 0.1, "suffix:m") var dash_air_sweet_overshoot := 2.5
@export_range(0.0, 2.0, 0.05, "suffix:s") var dash_air_sweet_end_float := 0.3
@export_range(0.0, 1.0, 0.05) var dash_air_sweet_end_fall_scale := 0.1

@export_group("Terrestre")
## Combo terrestre de X.
@export var ground_combo: AttackSequence
## X cargado terrestre. Corte pasante.
@export var ground_charged_x_sequence: AttackSequence
@export_range(0.0, 2.0, 0.05) var ground_charged_x_sweet_launch_delay := 0.4
@export var ground_charged_x_sweet_launch: MoverSettings
@export var ground_charged_x_sweet_launch_stun: StunSettings
@export var charged_x_ground_options: Array[SwordMove] = []

@export_subgroup("X + Salto", "x_jump_")
@export var x_jump_sequence: AttackSequence
@export var x_jump_window := 0.15
@export_range(0.0, 5.0, 0.05) var x_jump_meter_cost := 0.5

@export_subgroup("Sweet spot de Dash", "dash_ground_sweet_")
@export_range(0.0, 2.0, 0.05, "suffix:s") var dash_ground_sweet_delay := 0.4
@export_range(1, 20, 1) var dash_ground_sweet_slashes := 5
## Daño de un tajo extra respecto al corte original.
@export_range(0.0, 2.0, 0.05) var dash_ground_sweet_slash_damage_scale := 0.2
@export_range(0.0, 0.3, 0.01, "suffix:s") var dash_ground_sweet_slash_interval := 0.03

@export_group("Aéreo y terrestre")
@export_range(0.0, 3.0, 0.05) var light_damage_scale := 0.8
@export_range(-80.0, 200.0, 1.0, "suffix:%") var light_speed_bonus := 20.0
## Radio de barrido de los cargados de X.
@export var charged_x_dash_hit_radius := 1.1
## Barras que consumen los taps direccionales de X con RT.
@export_range(0.0, 5.0, 0.05) var tap_x_meter_cost := 0.5
@export var tap_x_meter_flash_color := Color(1.0, 0.16, 0.015)
@export_range(0.0, 12.0, 0.1) var tap_x_meter_flash_energy := 5.0

## Tiempo entre el inicio de la estocada X direccional y la salida del efecto con Push.
@export_range(0.05, 1.0, 0.01, "suffix:s") var tap_x_effect_delay := 0.25
## El mismo tiempo cuando se paga Meter.
@export_range(0.05, 1.0, 0.01, "suffix:s") var tap_x_effect_delay_rt := 0.15

@export_subgroup("Adelante + X")
## Adelante + X en aire y tierra. Estocada anclada con hoja de luz.
@export var tap_extension_sequence: AttackSequence
## Largo normal de la extensión de X desde la punta.
@export_range(0.1, 15.0, 0.1, "suffix:m") var extension_reach := 3.0
## Largo de la extensión de X con RT desde la punta.
@export_range(0.1, 15.0, 0.1, "suffix:m") var extension_x_rt_reach := 5.0
## Ancho y alto de la zona que golpea con la extensión.
@export_range(0.1, 3.0, 0.05, "suffix:m") var extension_hit_width := 0.7
@export var tap_forward_x_window := 0.15

@export_subgroup("Atrás + X")
## Atrás + X. Estallido con perfiles normal y RT.
@export var tap_back_x_burst_sequence: AttackSequence
## Altura del estallido desde los pies.
@export_range(0.0, 3.0, 0.05, "suffix:m") var thrust_height := 1.0
## Distancia frontal al centro del estallido.
@export_range(0.1, 5.0, 0.05, "suffix:m") var thrust_burst_offset := 1.45
@export_range(0.1, 3.0, 0.05, "suffix:m") var thrust_burst_radius := 1.1
@export var tap_back_x_window := 0.15

@export_category("Y")

@export_group("Aéreo")
## Y neutro. Push especial horizontal y Floater parcial.
@export var tap_neutral_y_air_sequence: AttackSequence
## Atrás + Y sin Meter. Plunge incluso en whiff.
@export var tap_back_y_air_plunge_sequence: AttackSequence
## Atrás + Y + RT.
@export var tap_back_y_air_sequence: AttackSequence
@export var tap_back_y_air_options: Array[SwordMove] = []

@export_group("Terrestre")
## Combo terrestre de Y.
@export var heavy_ground_combo: AttackSequence
@export var tap_back_y_ground_sequence: AttackSequence
@export var tap_back_y_ground_options: Array[SwordMove] = []
## Adelante + Y. El RT conserva este swing.
@export var tap_forward_y_ground_sequence: AttackSequence
@export var tap_forward_y_ground_options: Array[SwordMove] = []
@export var tap_forward_y_window := 0.15
## Barras que cuesta Adelante + Y con RT.
@export_range(0.0, 5.0, 0.05) var tap_forward_y_meter_cost := 0.5
## Alcance extra de la hitbox y la detección en Dash con RT.
@export_range(0.1, 15.0, 0.1, "suffix:m") var tap_forward_y_rt_extra_reach := 3.0

@export_subgroup("Onda circular del slam", "ring_wave_")
@export var ring_wave_scene: PackedScene
## Radio final de la onda circular del slam.
@export_range(0.5, 30.0, 0.5, "suffix:m") var ring_wave_slam_radius := 3.5
@export_range(0.05, 3.0, 0.05, "suffix:s") var ring_wave_duration := 0.45
@export var ring_wave_damage := 4.0
@export var ring_wave_height := 1.0

@export_group("Aéreo y terrestre")
@export_range(0.0, 3.0, 0.05) var heavy_damage_scale := 1.4
@export_range(-80.0, 200.0, 1.0, "suffix:%") var heavy_speed_bonus := -40.0
@export var heavy_slash_tint := Color(1.0, 0.3, 0.3)
@export_range(0.0, 1.0, 0.01) var heavy_slash_opacity := 0.18
@export_range(0.0, 5.0, 0.05) var heavy_push_hitstop_scale := 2.0
## Y cargado en aire y tierra. Un tajo normal, dos en sweet spot.
@export var charged_y_projectile_sequence: AttackSequence
@export var tap_back_y_window := 0.15
## Barras que cuesta Atrás + Y con RT en aire y tierra.
@export_range(0.0, 5.0, 0.05) var tap_back_y_meter_cost := 0.5

@export_category("Compartido")

@export_group("Proyectil de corte", "tap_x_meter_projectile_")
## Tajo de los cargados de X Proyectil y de Y.
@export var tap_x_meter_projectile_scene: PackedScene
@export var tap_x_meter_projectile_speed := 22.0
## Velocidad de giro hacia el objetivo. 0 = recto.
@export var tap_x_meter_projectile_turn_rate := 0.0
@export var tap_x_meter_projectile_damage := 3.0
@export var tap_x_meter_projectile_lifetime := 1.5
@export_range(0.1, 4.0, 0.05) var tap_x_meter_projectile_scale := 1.0
@export var tap_x_meter_projectile_forward_offset := 1.1
@export var tap_x_meter_projectile_height := 1.0

@export_group("Impacto")
## Activa el daño de la hitbox vertical de los launchers.
@export var vertical_hitbox_deals_damage := true
## Floater del enemigo al recibir un golpe normal.
@export var air_hit_enemy_floater: FloaterSettings

@export_group("Aviso de rama de espera", "wait_branch_vfx_")
@export var wait_branch_vfx_scene: PackedScene = preload("res://visual/vfx_sweetspot_activate.tscn")
@export var wait_branch_vfx_offset := Vector3(0.0, 1.0, 0.0)
@export_range(0.1, 5.0, 0.05) var wait_branch_vfx_scale := 2.0
@export_range(0.0, 10.0, 0.1) var wait_branch_vfx_emission := 6.0
@export var wait_branch_vfx_x_color := Color.WHITE
@export var wait_branch_vfx_y_color := Color.RED

## La Espada usa AttackSequence. Los campos del runner aéreo legado quedan fuera del Inspector.
func _validate_property(property: Dictionary) -> void:
	match property.name:
		&"air_combo_window", &"air_wait_branch_threshold", &"air_spike_down_speed", &"air_wait_spin_hop", &"push", &"push_at":
			property.usage = int(property.usage) & ~PROPERTY_USAGE_EDITOR
