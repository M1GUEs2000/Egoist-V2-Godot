@tool
class_name ArbolDemoToggle
extends Node3D

## Nodo individual de demostracion (fuera de ArbolBosque y del generador) que alterna
## con dos bools entre la geometria cruda sin shader ni texturas, los materiales finales
## de hojas/corteza y el viento solo para este arbol (sin tocar el material compartido).

## Apagado: tronco, raices y hojas quedan sin textura ni shader. Prendido: activa los
## shaders y texturas finales del arbol en vivo (editor y juego).
@export var activar_shader_y_texturas: bool = false:
	set(value):
		activar_shader_y_texturas = value
		_apply_materials()

## Prende o apaga el viento solo en las hojas de este arbol (usa una copia local del
## ShaderMaterial para no afectar al resto del bosque).
@export var activar_viento: bool = false:
	set(value):
		activar_viento = value
		_apply_materials()

## Material de hojas base a clonar cuando `activar_shader_y_texturas` esta prendido.
@export var material_hojas: Material = preload("res://assets/models/arboles_hojas/M_Arbol_Hojas_Musgo.tres"):
	set(value):
		material_hojas = value
		_leaves_material_instance = null
		_apply_materials()

## Material de tronco y raices a usar cuando `activar_shader_y_texturas` esta prendido.
@export var material_tronco: Material = preload("res://assets/models/arboles_hojas/M_Arbol_Corteza_Sauce.tres"):
	set(value):
		material_tronco = value
		_apply_materials()

var _plain_trunk_material: StandardMaterial3D = null
var _plain_leaves_material: StandardMaterial3D = null
var _leaves_material_instance: Material = null


func _ready() -> void:
	_apply_materials()


func _ensure_plain_materials() -> void:
	if _plain_trunk_material == null:
		_plain_trunk_material = StandardMaterial3D.new()
		_plain_trunk_material.roughness = 1.0
	if _plain_leaves_material == null:
		_plain_leaves_material = StandardMaterial3D.new()
		_plain_leaves_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_plain_leaves_material.roughness = 1.0


func _resolve_leaves_material() -> Material:
	if material_hojas == null:
		return null
	if _leaves_material_instance == null:
		_leaves_material_instance = material_hojas.duplicate() as Material
	var src_shader := material_hojas as ShaderMaterial
	var dst_shader := _leaves_material_instance as ShaderMaterial
	if src_shader != null and dst_shader != null:
		var base_wind: Variant = src_shader.get_shader_parameter(&"wind_strength")
		var wind_val: float = float(base_wind) if base_wind != null else 0.4
		dst_shader.set_shader_parameter(&"wind_strength", wind_val if activar_viento else 0.0)
	return _leaves_material_instance


func _apply_materials() -> void:
	if not is_inside_tree():
		return
	_ensure_plain_materials()
	var active_leaves_mat: Material = _resolve_leaves_material() if activar_shader_y_texturas else _plain_leaves_material

	for n: Node in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var lower_name: String = String(mi.name).to_lower()
		var is_leaves: bool = lower_name.contains("hoja")
		var is_roots: bool = lower_name.contains("raic")

		if activar_shader_y_texturas:
			mi.material_override = active_leaves_mat if is_leaves else material_tronco
			mi.extra_cull_margin = 3.0 if is_leaves else 2.0
			mi.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if is_roots
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			)
		else:
			mi.material_override = _plain_leaves_material if is_leaves else _plain_trunk_material
			mi.extra_cull_margin = 0.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
