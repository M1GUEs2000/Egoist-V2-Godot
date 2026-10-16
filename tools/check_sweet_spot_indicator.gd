extends SceneTree
## Check del feedback que no falla en voz alta: el reloj de Blender (SweetSpotRing, cinco clips)
## montado en cada arma, WeaponBase alimentandolo con el reloj real y resolviendo al soltar, y freeze
## global al confirmar la ventana.

const INDICATOR := "res://visual/sweet_spot_ring.tscn"
## Un clip que falte no rompe nada en voz alta: AnimationPlayer.play avisa y el reloj se queda quieto.
const CLIPS := [&"Previo", &"Unido", &"UnidoRevienta", &"PulsaRevienta", &"PulsaApaga"]
## Las piezas animadas del glb. Si el import vuelve a borrar los tracks constantes
## (remove_immutable_tracks), un clip deja de fijar el estado de las piezas que no mueve y hereda
## lo que dejo el clip anterior: el anillo del Unido aparece en medio del Previo.
const ANIMATED_NODES := 118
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
	var root := packed.instantiate() as SweetSpotRing
	if root == null:
		_failures.append("la raiz del reloj no es SweetSpotRing")
		return
	var players := root.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		_failures.append("el reloj no trae AnimationPlayer: el glb se importo sin animaciones")
		root.free()
		return
	var anim := players[0] as AnimationPlayer
	for clip: StringName in CLIPS:
		if not anim.has_animation(clip):
			_failures.append("al reloj le falta el clip `%s`" % clip)
			continue
		var targets := {}
		var animation := anim.get_animation(clip)
		for track in animation.get_track_count():
			targets[String(animation.track_get_path(track)).get_slice(":", 0)] = true
		if targets.size() < ANIMATED_NODES:
			_failures.append("`%s` anima %d piezas de %d: el import borro tracks constantes"
					% [clip, targets.size(), ANIMATED_NODES])
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var material := mesh.get_active_material(0) as ShaderMaterial
		if material == null or material.shader == null \
				or material.shader.resource_path != "res://visual/vfx_hit_linea.gdshader":
			_failures.append("%s no usa vfx_hit_linea.gdshader (mapeo de materiales del .import)"
					% mesh.name)
	root.free()

func _check_weapon(path: String) -> void:
	var source := FileAccess.get_file_as_string(path)
	if source.is_empty():
		_failures.append("no lee %s" % path)
		return
	if not source.contains(INDICATOR) \
			or not source.contains("[node name=\"SweetSpotRing\" parent=\"Hand/Pivot\""):
		_failures.append("%s no monta SweetSpotRing bajo Hand/Pivot" % path.get_file())
	if not source.contains("groups=[\"hand_attachment_payload\"] instance=ExtResource"):
		_failures.append("%s no moveria el indicador al hueso de la mano" % path.get_file())

func _check_source_contract() -> void:
	var combat := FileAccess.get_file_as_string("res://player/player_combat.gd")
	var weapon := FileAccess.get_file_as_string("res://combat/weapons/weapon_base.gd")
	if not combat.contains("set_sweet_spot_charge(buffer.held_duration()"):
		_failures.append("PlayerCombat no alimenta el indicador con buffer.held_duration()")
	if not weapon.contains("tuning.sweet_spot_start") or not weapon.contains("tuning.sweet_spot_duration"):
		_failures.append("WeaponBase no comparte los limites reales de la ventana con el indicador")
	if not weapon.contains("_sweet_spot_indicator.resolve(sweet_spot)"):
		_failures.append("WeaponBase no le avisa al reloj si el cargado acerto: no saldria ni"
				+ " UnidoRevienta ni PulsaRevienta, solo PulsaApaga")
	var indicator := FileAccess.get_file_as_string("res://visual/sweet_spot_ring.gd")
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
	if not weapon.contains("GameManager.freeze_world(pause, _sweet_spot_indicator)"):
		_failures.append("WeaponBase no congela todo salvo el reloj al acertar")
	if not tuning.contains("sweet_spot_freeze_duration := 0.4") \
			or not tuning.contains("sweet_spot_release_at := 0.9"):
		_failures.append("WeaponTuning perdio la pausa tuneable (0.4 s, cargado al 90%)")
	var combat := FileAccess.get_file_as_string("res://player/player_combat.gd")
	if not combat.contains("await get_tree().create_timer(wait, true, false, true).timeout") \
			or not combat.contains("GameManager.exempt_from_world_freeze(_body)"):
		_failures.append("PlayerCombat no suelta al Player al sweet_spot_release_at de la pausa")
	if not manager.contains("create_timer(duration, true, false, true)"):
		_failures.append("GameManager no reanuda con un timer que ignore pausa y time scale")
	# La camara sigue procesando para que se dibuje el reloj; el Player ya no es excepcion.
	for group: String in ["camera_rig", "camera_output"]:
		if not manager.contains("&\"%s\"" % group):
			_failures.append("GameManager no mantiene activo el grupo `%s` durante el freeze" % group)
	for frozen_group: String in ["enemy", "platform", "arm_interactable", "projectile"]:
		if manager.contains("&\"%s\"" % frozen_group):
			_failures.append("GameManager deja activo `%s`: deberia congelarse" % frozen_group)
	if not manager.contains("node.process_mode = Node.PROCESS_MODE_ALWAYS") \
			or not manager.contains("_restore_world_freeze_exempts()"):
		_failures.append("GameManager no mantiene activos o no restaura los nodos gameplay")
	if not manager.contains("PhysicsServer3D.set_active(true)"):
		_failures.append("GameManager apaga la fisica que conecta al Player con los otros actores")
	var camera_output := FileAccess.get_file_as_string(
			"res://visual/pixel_art/pixel_art_viewport.gd")
	if not camera_output.contains("add_to_group(\"camera_output\")"):
		_failures.append("PixelArtViewport no copia el CameraRig durante el freeze")
