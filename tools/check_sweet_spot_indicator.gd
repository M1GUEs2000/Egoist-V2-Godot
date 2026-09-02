extends SceneTree
## Check del feedback que no falla en voz alta: escena de dos aros montada en cada arma,
## WeaponBase alimentandola con el reloj real y freeze global al confirmar la ventana.

const INDICATOR := "res://visual/sweet_spot_indicator.tscn"
const WEAPON_SCENES := [
	"res://combat/weapons/sword/sword.tscn",
	"res://combat/weapons/mace/mace.tscn",
]

var _failures: Array[String] = []

func _init() -> void:
	_check_indicator_scene()
	for path: String in WEAPON_SCENES:
		_check_weapon(path)
	_check_source_contract()
	_check_world_freeze_contract()
	if _failures.is_empty():
		print("CHECK sweet_spot_indicator=OK")
		quit(0)
		return
	for failure: String in _failures:
		push_error(failure)
	quit(1)

func _check_indicator_scene() -> void:
	var packed := load(INDICATOR) as PackedScene
	if packed == null:
		_failures.append("no carga %s" % INDICATOR)
		return
	var root := packed.instantiate() as SweetSpotIndicator
	if root == null:
		_failures.append("la raiz del indicador no es SweetSpotIndicator")
		return
	var rings := 0
	for child: Node in root.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null:
			continue
		var material := mesh.material_override as ShaderMaterial
		if material == null or mesh.mesh == null:
			_failures.append("%s no tiene mesh + ShaderMaterial" % child.name)
			continue
		if not material.resource_local_to_scene:
			_failures.append("%s comparte material entre instancias" % child.name)
		rings += 1
	if rings != 2:
		_failures.append("el indicador tiene %d aros; el contrato exige exactamente 2" % rings)
	root.free()

func _check_weapon(path: String) -> void:
	var source := FileAccess.get_file_as_string(path)
	if source.is_empty():
		_failures.append("no lee %s" % path)
		return
	if not source.contains("res://visual/sweet_spot_indicator.tscn") \
			or not source.contains("[node name=\"SweetSpotIndicator\" parent=\"Hand/Pivot\""):
		_failures.append("%s no monta SweetSpotIndicator bajo Hand/Pivot" % path.get_file())
	if not source.contains("groups=[\"hand_attachment_payload\"] instance=ExtResource"):
		_failures.append("%s no moveria el indicador al hueso de la mano" % path.get_file())

func _check_source_contract() -> void:
	var combat := FileAccess.get_file_as_string("res://player/player_combat.gd")
	var weapon := FileAccess.get_file_as_string("res://combat/weapons/weapon_base.gd")
	if not combat.contains("set_sweet_spot_charge(buffer.held_duration()"):
		_failures.append("PlayerCombat no alimenta el indicador con buffer.held_duration()")
	if not weapon.contains("tuning.sweet_spot_start") or not weapon.contains("tuning.sweet_spot_duration"):
		_failures.append("WeaponBase no comparte los limites reales de la ventana con el indicador")
	if not weapon.contains("if sweet_spot:") or not weapon.contains("_spawn_sweet_spot_vfx()"):
		_failures.append("WeaponBase no conserva el estallido de confirmacion al acertar")
	var indicator := FileAccess.get_file_as_string("res://visual/sweet_spot_indicator.gd")
	if not indicator.contains("reveal_delay := 0.15") \
			or not indicator.contains("held_time <= reveal_delay"):
		_failures.append("el indicador volveria a aparecer con taps de 0.15 s o menos")
	for legacy: String in ["set_charge_glow", "set_sweet_spot_window"]:
		if weapon.contains(legacy):
			_failures.append("WeaponBase conserva el efecto reemplazado `%s`" % legacy)

func _check_world_freeze_contract() -> void:
	var weapon := FileAccess.get_file_as_string("res://combat/weapons/weapon_base.gd")
	var tuning := FileAccess.get_file_as_string("res://data/weapon_tuning.gd")
	var manager := FileAccess.get_file_as_string("res://autoload/game_manager.gd")
	if not weapon.contains(
			"GameManager.freeze_world(tuning.sweet_spot_world_freeze_duration, _player)"):
		_failures.append("WeaponBase no congela el mundo dejando activo al Player")
	if not tuning.contains("sweet_spot_world_freeze_duration := 0.2"):
		_failures.append("WeaponTuning perdio los 0.2 s tuneables del freeze")
	if not manager.contains("create_timer(duration, true, false, true)"):
		_failures.append("GameManager no reanuda con un timer que ignore pausa y time scale")
	for group: String in ["camera_rig", "camera_output", "enemy", "platform", "arm_interactable",
			"projectile"]:
		if not manager.contains("&\"%s\"" % group):
			_failures.append("GameManager no mantiene activo el grupo `%s` durante el freeze" % group)
	if not manager.contains("node.process_mode = Node.PROCESS_MODE_ALWAYS") \
			or not manager.contains("_restore_world_freeze_exempts()"):
		_failures.append("GameManager no mantiene activos o no restaura los nodos gameplay")
	if not manager.contains("PhysicsServer3D.set_active(true)"):
		_failures.append("GameManager apaga la fisica que conecta al Player con los otros actores")
	var platform := FileAccess.get_file_as_string("res://world/platform.gd")
	if not platform.contains("add_to_group(\"platform\")"):
		_failures.append("Platform no entra en la burbuja activa del freeze")
	var projectile := FileAccess.get_file_as_string("res://enemies/attacks/projectile.gd")
	if not projectile.contains("add_to_group(\"projectile\")"):
		_failures.append("Projectile no entra en la burbuja activa del freeze")
	var camera_output := FileAccess.get_file_as_string(
			"res://visual/pixel_art/pixel_art_viewport.gd")
	if not camera_output.contains("add_to_group(\"camera_output\")"):
		_failures.append("PixelArtViewport no copia el CameraRig durante el freeze")
