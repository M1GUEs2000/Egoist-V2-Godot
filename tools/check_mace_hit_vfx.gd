extends SceneTree
## Verificacion enfocada del VFX de impacto del Mazo (visual/vfx_mace_impact.tscn) recien
## enchufado a mace_tuning.tres.
##
## Valida lo que un typo en el .tscn o un rename rompen en silencio: que el tuning realmente
## apunte a la escena, que la instancia cumpla el contrato duck typing de VfxInjector
## (one_shot / play() / finished) y que el nucleo del efecto corra y se apague solo (flash y
## anillo ocultos al terminar su tween). No espera el `finished` completo a proposito: los
## GPUParticles de los escombros no simulan en el renderer dummy del headless, asi que esa
## senal solo es observable con render real.
##
##   & $GODOT --headless --path . --script res://tools/check_mace_hit_vfx.gd

const TUNING_PATH := "res://data/mace_tuning.tres"
## Margen sobre `duration` del efecto para que el tween cierre con holgura de frames.
const CORE_WAIT := 0.6

var _vfx: Node
var _elapsed := 0.0
var _failures: Array[String] = []

func _initialize() -> void:
	var tuning: Resource = load(TUNING_PATH)
	if tuning == null:
		_die("%s no carga" % TUNING_PATH)
		return
	var scene: PackedScene = tuning.get("hit_vfx_scene")
	if scene == null:
		_die("%s no declara hit_vfx_scene" % TUNING_PATH)
		return
	_vfx = scene.instantiate()
	if _vfx == null:
		_die("hit_vfx_scene no instancia")
		return
	# El contrato que VfxInjector.spawn_impact/play/apply_look van a tocar a ciegas.
	if not ("one_shot" in _vfx):
		_failures.append("la instancia no expone one_shot")
	if not _vfx.has_method("play"):
		_failures.append("la instancia no expone play()")
	if not _vfx.has_signal("finished"):
		_failures.append("la instancia no expone la senal finished")
	if not ("tint_color" in _vfx) or not ("brightness" in _vfx):
		_failures.append("la instancia no expone tint_color/brightness (apply_look no pinta)")
	if not _failures.is_empty():
		_report()
		return
	root.add_child(_vfx)
	_vfx.call("play")

func _process(delta: float) -> bool:
	if _vfx == null:
		return true
	_elapsed += delta
	if _elapsed < CORE_WAIT:
		return false
	for part in ["Flash", "Ring"]:
		var node := _vfx.get_node_or_null(part) as Node3D
		if node == null:
			_failures.append("falta el nodo %s en la escena" % part)
		elif node.visible:
			_failures.append("%s sigue visible tras duration (el tween no cerro)" % part)
	if _vfx.get_node_or_null("Debris") == null:
		_failures.append("falta el nodo Debris en la escena")
	_report()
	return true

func _report() -> void:
	if _failures.is_empty():
		print("MACE HIT VFX OK")
		quit()
		return
	for failure in _failures:
		printerr("  FAIL: %s" % failure)
	printerr("MACE HIT VFX FAIL (%d)" % _failures.size())
	quit(1)

func _die(message: String) -> void:
	_failures.append(message)
	_report()
