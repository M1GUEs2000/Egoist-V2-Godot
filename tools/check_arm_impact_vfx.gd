extends SceneTree
## Verificacion enfocada del zarpazo del Brazo: son DOS tajos y se cruzan en X.
##
## Lo que se rompe en silencio aca es el cruce. Los dos tajos comparten shader, escena y vida; lo
## unico que los separa es el `roll` de cada material. Si alguien empareja los dos rolls —o le saca
## el uniform al shader— los quads quedan uno encima del otro y el efecto sigue funcionando: no hay
## error, solo un tajo unico que se ve mas brillante. Eso se confunde con "hay que tunear el color".
##
##   & $GODOT --headless --path . --script res://tools/check_arm_impact_vfx.gd

const IMPACT_SCENE := "res://visual/vfx_arm_impact.tscn"
const ARM_TUNING := "res://data/arm_tuning.tres"
const SLASH_SHADER := "res://visual/vfx_slash_impact.gdshader"

var _failures: PackedStringArray = []

func _initialize() -> void:
	_run()

## Corrutina por lo mismo que los otros checks de VFX: add_child dentro de _initialize todavia no
## dispara el _ready, y sin _ready el efecto no agarro sus materiales.
func _run() -> void:
	await process_frame
	_check_shader_roll()
	_check_tuning_wiring()
	_check_cross()
	if _failures.is_empty():
		print("CHECK arm_impact_vfx=OK")
	else:
		for failure in _failures:
			printerr("CHECK arm_impact_vfx=FAIL %s" % failure)
	quit(0 if _failures.is_empty() else 1)

## El roll gira el tajo dentro del plano de la pantalla. Sin el uniform los dos tajos se superponen.
func _check_shader_roll() -> void:
	var source := FileAccess.get_file_as_string(SLASH_SHADER)
	if not source.contains("uniform float roll"):
		_fail("%s perdio el uniform `roll`: los dos tajos del Brazo se superponen y no hay X."
				% SLASH_SHADER)

## Por texto: el .tres es la unica pieza que decide si el Brazo remata con su zarpazo o con el aura.
func _check_tuning_wiring() -> void:
	var source := FileAccess.get_file_as_string(ARM_TUNING)
	if source.is_empty():
		_fail("no se pudo leer %s." % ARM_TUNING)
		return
	if not source.contains("hit_vfx_scene = ExtResource"):
		_fail("arm_tuning.tres no tiene hit_vfx_scene: el impacto del Brazo vuelve al aura.")
	elif not source.contains(IMPACT_SCENE):
		_fail("arm_tuning.tres remata con otro efecto y no con %s." % IMPACT_SCENE)

## Dos capas de tajo, con roll distinto y de signo opuesto: eso ES la X.
func _check_cross() -> void:
	var packed := load(IMPACT_SCENE) as PackedScene
	if packed == null:
		_fail("no se pudo cargar %s." % IMPACT_SCENE)
		return
	var vfx := packed.instantiate()
	root.add_child(vfx)
	if not ("one_shot" in vfx) or not vfx.has_method("play") or not vfx.has_signal("finished"):
		_fail("el zarpazo no cumple el contrato VfxInjector (one_shot / play() / finished).")
	var rolls: Array[float] = []
	for child in vfx.get_children():
		var mesh_node := child as MeshInstance3D
		if mesh_node == null or not mesh_node.name.begins_with("Slash"):
			continue
		var mat := mesh_node.material_override as ShaderMaterial
		if mat == null:
			_fail("la capa `%s` no tiene ShaderMaterial: no puede llevar roll propio." % mesh_node.name)
			continue
		rolls.append(float(mat.get_shader_parameter(&"roll")))
	if rolls.size() < 2:
		_fail("el zarpazo tiene %d capa(s) de tajo: la X necesita dos." % rolls.size())
	elif is_equal_approx(rolls[0], rolls[1]):
		_fail("los dos tajos tienen el mismo roll (%s): se superponen en vez de cruzarse." % rolls[0])
	elif rolls[0] * rolls[1] >= 0.0:
		_fail("los dos tajos rolean para el mismo lado (%s / %s): queda una V, no una X."
				% [rolls[0], rolls[1]])
	vfx.free()

func _fail(message: String) -> void:
	_failures.append(message)
