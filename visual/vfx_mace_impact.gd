@tool
class_name VfxMaceImpact extends Node3D
## Impacto del golpe del Mazo (WeaponTuning.hit_vfx_scene). Tres capas, disenadas para leer PESO:
##
##   Flash  - el frame del contacto: blob billboard aditivo con punch de escala (sube y muere).
##   Ring   - la onda de choque: anillo elipse aplastado (visual/vfx_impact_ring.gdshader).
##   Debris - escombros: burst de particulas con gravedad, salen hacia afuera-arriba y CAEN.
##
## Contrato VfxInjector: one_shot / play() / finished (+ tint_color/brightness para apply_look).
## Sale en CADA golpe conectado, asi que es barato a proposito: dos quads + un burst chico, sin
## luces ni colision. El timing entero corre sobre `duration` con curvas tuneables en el
## inspector; los escombros viven su propio lifetime nativo.

signal finished

## Contrato VfxInjector. Un impacto es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true
## Segundos de flash + anillo. Los escombros usan su lifetime propio (inspector de Debris).
@export var duration := 0.35
## Tinte de flash y anillo (contrato apply_look). Ambar terroso: golpe fisico, no magia.
@export var tint_color := Color(1.0, 0.85, 0.55):
	set(v):
		tint_color = v
		_apply_look()
## Brillo; >1 empuja el bloom del proyecto.
@export var brightness := 2.2:
	set(v):
		brightness = v
		_apply_look()

@export_group("Flash")
## Escala del flash sobre su vida (punch: pico temprano, caida seca).
@export var flash_scale: Curve
## Alpha del flash sobre su vida.
@export var flash_alpha: Curve
## Tamano del flash en el pico (escala local del quad, antes del hit_vfx_scale del tuning).
@export var flash_size := 1.4

## Botones de tuning en editor, mismo patron que ParticleBurstVFX.
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

@onready var _flash: MeshInstance3D = get_node_or_null("Flash")
@onready var _ring: MeshInstance3D = get_node_or_null("Ring")
@onready var _debris: GPUParticles3D = get_node_or_null("Debris")

var _flash_mat: StandardMaterial3D
var _ring_mat: ShaderMaterial
var _tween: Tween

func _ready() -> void:
	_grab_materials()
	_apply_look()

func play() -> void:
	_grab_materials()
	if _tween != null:
		_tween.kill()
	if _debris != null:
		_debris.restart()
	if _flash != null:
		_flash.visible = true
	if _ring != null:
		_ring.visible = true
	_apply_progress(0.0)
	_tween = create_tween()
	_tween.tween_method(_apply_progress, 0.0, 1.0, duration)
	_tween.finished.connect(_on_core_done, CONNECT_ONE_SHOT)

## Vida del flash y el anillo, 0->1. Las curvas deciden la forma; esto solo las muestrea.
func _apply_progress(t: float) -> void:
	if _flash != null:
		var s := flash_size * (flash_scale.sample_baked(t) if flash_scale != null else 1.0 - t)
		_flash.scale = Vector3.ONE * maxf(0.001, s)
		if _flash_mat != null:
			var a := flash_alpha.sample_baked(t) if flash_alpha != null else 1.0 - t
			_flash_mat.albedo_color = Color(tint_color.r, tint_color.g, tint_color.b,
					a * tint_color.a)
	if _ring_mat != null:
		_ring_mat.set_shader_parameter("progress", t)

## El nucleo termino; los escombros pueden seguir cayendo. `finished` (que VfxInjector conecta a
## queue_free) espera a la ultima capa viva para no cortar particulas en el aire.
func _on_core_done() -> void:
	if _flash != null:
		_flash.visible = false
	if _ring != null:
		_ring.visible = false
	if _debris != null and _debris.emitting:
		_debris.finished.connect(func() -> void: finished.emit(), CONNECT_ONE_SHOT)
	else:
		finished.emit()

func _grab_materials() -> void:
	if _flash_mat == null and _flash != null:
		_flash_mat = _flash.material_override as StandardMaterial3D
	if _ring_mat == null and _ring != null:
		_ring_mat = _ring.material_override as ShaderMaterial

func _apply_look() -> void:
	if _flash_mat != null:
		_flash_mat.emission = Color(tint_color.r, tint_color.g, tint_color.b)
		_flash_mat.emission_energy_multiplier = brightness
	if _ring_mat != null:
		_ring_mat.set_shader_parameter("tint", tint_color)
		_ring_mat.set_shader_parameter("brightness", brightness)
