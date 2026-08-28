extends SceneTree
## Contrato del checkpoint: area para Player, spawn configurable y VFX recoloreable.

const CHECKPOINT_SCENE := "res://world/checkpoint.tscn"
const TUNING_PATH := "res://data/checkpoint_tuning.tres"

var _failures: Array[String] = []

func _init() -> void:
	var tuning := load(TUNING_PATH) as Resource
	if tuning == null:
		_failures.append("no se pudo cargar CheckpointTuning")
	elif tuning.activate_vfx_scene == null:
		_failures.append("CheckpointTuning no declara activate_vfx_scene")
	elif tuning.activate_vfx_scene.resource_path != "res://visual/vfx_sweetspot_activate.tscn":
		_failures.append("el checkpoint no usa vfx_sweetspot_activate.tscn")
	var packed := load(CHECKPOINT_SCENE) as PackedScene
	var checkpoint := packed.instantiate() if packed != null else null
	if checkpoint == null:
		_failures.append("checkpoint.tscn no instancia una raiz Checkpoint")
	else:
		if checkpoint.get_node_or_null("CollisionShape3D") == null:
			_failures.append("Checkpoint no tiene CollisionShape3D")
		if checkpoint.get_node_or_null("SpawnPoint") == null:
			_failures.append("Checkpoint no tiene SpawnPoint")
		if checkpoint.get_node_or_null("VfxOrigin") == null:
			_failures.append("Checkpoint no tiene VfxOrigin")
		checkpoint.free()
	if _failures.is_empty():
		print("CHECK checkpoint=OK")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)
