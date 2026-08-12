@tool
class_name VfxSwordImpact extends Node3D
## Impacto del golpe de la Espada (WeaponTuning.hit_vfx_scene). Tres capas, disenadas para leer
## CORTE (el Mazo lee PESO con las suyas, ver VfxMaceImpact):
##
##   Slash* - el tajo: SDF procedural que se abre en la tangente del swing y se cierra a un hilo
##            (visual/vfx_slash_impact.gdshader). Es la capa que manda. Son TODOS los hijos que
##            empiecen con `Slash`, porque el mismo efecto lo reusa el Brazo con dos cruzados en X
##            (visual/vfx_arm_impact.tscn): una capa por tajo, cada una con su `roll`.
##   Flash  - el frame del contacto: blob billboard aditivo, corto y chico. Solo acompana.
##   Sparks - motas que salen DISPARADAS hacia donde iba la punta, no radiales.
##
## Contrato VfxInjector: one_shot / play() / finished (+ tint_color/brightness para apply_look).
##
## El nodo llega ya orientado: quien lo spawnea le pasa la tangente del swing y VfxInjector hace el
## look_at, asi que su -Z ES la direccion del corte. Todas las capas cuelgan de esa orientacion.
## Sale en CADA golpe conectado, asi que es barato a proposito: dos quads + un burst chico, sin
## luces ni colision.

signal finished

## Contrato VfxInjector. Un impacto es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true
## Segundos de tajo + flash. Corto a proposito: el tajo tiene que SALIR, no aparecer. Las curvas
## aguantan el alpha casi hasta el final y cortan, en vez de fundir desde el frame uno — un fade
## largo se lee como que el efecto llego tarde al golpe. Las motas usan su lifetime propio.
@export var duration := 0.16

@export_group("Color")
## Nucleo del corte: el filo del tajo y el flash. Amarillo (contrato apply_look).
@export var tint_color := Color(1.0, 0.86, 0.28):
	set(v):
		tint_color = v
		_apply_look()
## Panza del tajo. Tomate: el degrade amarillo -> tomate es lo que le da temperatura al corte.
@export var fringe_color := Color(1.0, 0.38, 0.12):
	set(v):
		fringe_color = v
		_apply_look()
## Brillo; >1 empuja el bloom del proyecto.
@export var brightness := 2.6:
	set(v):
		brightness = v
		_apply_look()

@export_group("Tajo")
## Escala del tajo sobre su vida: nace corto y se ABRE. Un tajo que solo se apaga no lee como corte.
@export var slash_scale: Curve
## Tamano del tajo cuando la curva vale 1 (escala local, antes del hit_vfx_scale del arma).
@export var slash_size := 1.15
## Cuanto se estira el tajo A LO ANCHO (perpendicular a la tangente). Es la forma de hacerlo mas
## RECTO sin tocar la geometria: el SDF vive en UV, asi que estirar el quad aplana la curvatura y
## ensancha el corte de una vez. Subir el radio del arco en cambio le sacaria las puntas fuera del
## quad y el tajo quedaria cortado en seco a los costados.
@export var slash_width := 2.2

@export_group("Flash")
## Escala del flash sobre su vida (punch: pico inmediato, caida seca).
@export var flash_scale: Curve
## Alpha del flash sobre su vida.
@export var flash_alpha: Curve
## Tamano del flash en el pico. Chico a proposito: el protagonista es el tajo.
@export var flash_size := 0.7

## Boton de tuning en editor, mismo patron que VfxMaceImpact.
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

@onready var _flash: MeshInstance3D = get_node_or_null("Flash")
@onready var _sparks: GPUParticles3D = get_node_or_null("Sparks")

## TODAS las capas de tajo, no una: el zarpazo del Brazo (VfxArmImpact) son dos tajos cruzados en X
## y comparten vida, color y escala. Se toman por prefijo `Slash` para que agregar o sacar uno sea
## duplicar un nodo en la escena, sin tocar este script.
var _slashes: Array[MeshInstance3D] = []
var _slash_mats: Array[ShaderMaterial] = []
var _flash_mat: StandardMaterial3D
var _tween: Tween

func _ready() -> void:
	_grab_materials()
	_apply_look()

func play() -> void:
	_grab_materials()
	if _tween != null:
		_tween.kill()
	if _sparks != null:
		_sparks.restart()
	for slash in _slashes:
		slash.visible = true
	if _flash != null:
		_flash.visible = true
	_apply_progress(0.0)
	_tween = create_tween()
	_tween.tween_method(_apply_progress, 0.0, 1.0, duration)
	_tween.finished.connect(_on_core_done, CONNECT_ONE_SHOT)

## Vida del tajo y el flash, 0->1. Las curvas deciden la forma; esto solo las muestrea.
func _apply_progress(t: float) -> void:
	if not _slashes.is_empty():
		var s := maxf(0.001, slash_size * (slash_scale.sample_baked(t) if slash_scale != null else 1.0))
		for slash in _slashes:
			# Escala NO uniforme: Y es el ancho del tajo (el shader lo lee de MODEL_MATRIX[1]).
			slash.scale = Vector3(s, s * slash_width, s)
		for mat in _slash_mats:
			mat.set_shader_parameter(&"progress", t)
	if _flash != null:
		var fs := flash_size * (flash_scale.sample_baked(t) if flash_scale != null else 1.0 - t)
		_flash.scale = Vector3.ONE * maxf(0.001, fs)
		if _flash_mat != null:
			var a := flash_alpha.sample_baked(t) if flash_alpha != null else 1.0 - t
			_flash_mat.albedo_color = Color(tint_color.r, tint_color.g, tint_color.b,
					a * tint_color.a)

## El nucleo termino; las motas pueden seguir volando. `finished` (que VfxInjector conecta a
## queue_free) espera a la ultima capa viva para no cortar particulas en el aire.
func _on_core_done() -> void:
	for slash in _slashes:
		slash.visible = false
	if _flash != null:
		_flash.visible = false
	if _sparks != null and _sparks.emitting:
		_sparks.finished.connect(func() -> void: finished.emit(), CONNECT_ONE_SHOT)
	else:
		finished.emit()

func _grab_materials() -> void:
	if _slashes.is_empty():
		for child in get_children():
			var mesh_node := child as MeshInstance3D
			if mesh_node == null or not mesh_node.name.begins_with("Slash"):
				continue
			_slashes.append(mesh_node)
			# Los materiales son resource_local_to_scene y cada tajo trae el suyo (distinto `roll`):
			# compartir uno solo dejaria la X con los dos brazos pisados en el mismo angulo.
			var mat := mesh_node.material_override as ShaderMaterial
			if mat != null:
				_slash_mats.append(mat)
	if _flash_mat == null and _flash != null:
		_flash_mat = _flash.material_override as StandardMaterial3D

func _apply_look() -> void:
	for mat in _slash_mats:
		mat.set_shader_parameter(&"tint", tint_color)
		mat.set_shader_parameter(&"fringe_tint", fringe_color)
		mat.set_shader_parameter(&"brightness", brightness)
	if _flash_mat != null:
		_flash_mat.emission = Color(tint_color.r, tint_color.g, tint_color.b)
		_flash_mat.emission_energy_multiplier = brightness
