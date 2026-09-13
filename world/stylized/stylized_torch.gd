@tool
class_name StylizedTorch extends Node3D
## Antorcha de pared: por ahora es LUZ, no fuego. Una OmniLight3D que late mas un puntito emisivo
## para que se vea de donde sale, sobre un soporte de pared. No hay particulas todavia: la idea es
## tener el latido y el color resueltos antes de gastar en llama.
##
## El latido no es un seno: son tres de periodo irracional entre si sumados (`_flicker`). Con uno
## solo se lee como un pulso de UI; con tres nunca repite y parece fuego. La luz ademas se mueve
## unos centimetros, porque una llama que late pero no se mueve se lee como una lampara.
##
## Vira de color con el mundo igual que las luciernagas, y por el mismo camino: se le pregunta al
## autoload WorldManager, NO al global `burn_world` del shader —
## `RenderingServer.global_shader_parameter_get()` es solo de editor y en runtime escupe un error
## por llamada. Como la onda del WorldScan barre por posicion, cada antorcha vira cuando el frente
## le llega a ELLA.

## Color de la llama en el mundo vivo.
@export var color_living: Color = Color(1.0, 0.62, 0.28):
	set(value):
		color_living = value
		_apply_static()
## Color en el mundo muerto. El fucsia es el mismo criterio que las luciernagas.
@export var color_dead: Color = Color(1.0, 0.3, 0.55):
	set(value):
		color_dead = value
		_apply_static()
## Cuanto viro al mundo muerto cuando NO sigue el barrido. Con follow_world_burn prendido no hace
## nada: ahi manda la onda del WorldScan.
@export_range(0.0, 1.0, 0.01) var dead_blend: float = 0.0
## Cada antorcha vira cuando la onda del cambio de mundo la alcanza, no todas de golpe.
@export var follow_world_burn: bool = true

@export_group("Luz")
@export_range(0.0, 24.0, 0.1) var light_energy: float = 3.2:
	set(value):
		light_energy = value
		_apply_static()
@export_range(0.5, 30.0, 0.1) var light_range: float = 9.0:
	set(value):
		light_range = value
		_apply_static()
## Sombra propia. No es decoracion: sin sombra la luz ATRAVIESA los muros y el pasto de afuera se
## baña de naranja, porque una omni sin sombra no sabe que hay una pared. MEDIDO: las cuatro
## antorchas con sombra cuestan ~4 ms del frame, la mitad de lo que cuesta todo lo demas junto.
@export var shadow_enabled: bool = true:
	set(value):
		shadow_enabled = value
		_apply_static()
## Sombra en paraboloide dual en vez de cubemap. El cubemap dibuja la escena SEIS veces por luz y el
## paraboloide dos; a cambio deforma un poco las lineas rectas de la sombra. A esta resolucion de
## pixel art esa deformacion no se lee y la diferencia de costo si.
@export var cheap_shadow: bool = true:
	set(value):
		cheap_shadow = value
		_apply_static()
## Cuanto se corre la muestra de la sombra a lo largo de la NORMAL de la superficie. El default de
## Godot es 1.0, o sea UN METRO, y ahi esta la razon por la que la luz atravesaba las paredes: si el
## corrimiento es mas grande que el espesor del muro, la muestra sale por el otro lado y el muro
## deja de tapar. Con muros de 0.9 m hay que bajarlo si o si. MEDIDO: en 1.0 la fachada entera
## quedaba naranja desde afuera; en 0.05 queda negra y la luz solo sale por los huecos.
##
## Si al bajarlo aparecen rayas de sombra sobre las propias paredes (acne), se sube `shadow_bias`,
## no este.
@export_range(0.0, 2.0, 0.01) var shadow_normal_bias: float = 0.05:
	set(value):
		shadow_normal_bias = value
		_apply_static()
## Corrimiento de la sombra en profundidad. Contra el acne. Subirlo de mas despega la sombra del
## objeto que la tira (peter panning).
@export_range(0.0, 1.0, 0.005) var shadow_bias: float = 0.02:
	set(value):
		shadow_bias = value
		_apply_static()
## Cuanto enciende la niebla volumetrica. Es lo que le pone el halo en el aire.
@export_range(0.0, 8.0, 0.05) var fog_energy: float = 1.0:
	set(value):
		fog_energy = value
		_apply_static()

@export_group("Latido")
## Velocidad del titileo. Alto = fuego nervioso, chisporroteando.
@export_range(0.0, 8.0, 0.05) var flicker_speed: float = 1.6
## Cuanto sube y baja la energia. 0 = luz fija.
@export_range(0.0, 1.0, 0.01) var flicker_depth: float = 0.28
## Cuantos metros se mueve la llama con el titileo.
@export_range(0.0, 0.5, 0.01) var flicker_sway: float = 0.06
## Desfase propio, en vueltas. Dos antorchas con la misma fase laten al unisono y se lee como un
## error de motor: por eso cada una en la escena lleva la suya.
@export_range(0.0, 1.0, 0.01) var phase: float = 0.0

@export_group("Geometria")
## Alto del soporte de pared, desde el pivote del nodo.
@export_range(0.0, 2.0, 0.05) var bracket_height: float = 0.5:
	set(value):
		bracket_height = value
		_queue_rebuild()
@export_range(0.0, 0.6, 0.01) var bracket_size: float = 0.14:
	set(value):
		bracket_size = value
		_queue_rebuild()
@export var bracket_material: Material:
	set(value):
		bracket_material = value
		_queue_rebuild()
## Lado del quad emisivo de la llama. Es un billboard chico, no una malla de fuego.
@export_range(0.05, 1.5, 0.01) var flame_size: float = 0.34:
	set(value):
		flame_size = value
		_queue_rebuild()

var _light: OmniLight3D = null
var _flame: MeshInstance3D = null
var _flame_material: StandardMaterial3D = null
var _base_position: Vector3 = Vector3.ZERO
var _rebuild_pending: bool = false

func _ready() -> void:
	_rebuild()

func _queue_rebuild() -> void:
	if not is_node_ready() or _rebuild_pending:
		return
	_rebuild_pending = true
	_rebuild.call_deferred()

func _rebuild() -> void:
	_rebuild_pending = false
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	if bracket_size > 0.0 and bracket_height > 0.0:
		var bracket_mesh: BoxMesh = BoxMesh.new()
		bracket_mesh.size = Vector3(bracket_size, bracket_height, bracket_size)
		var bracket: MeshInstance3D = MeshInstance3D.new()
		bracket.name = "Soporte"
		bracket.mesh = bracket_mesh
		bracket.material_override = bracket_material
		bracket.position = Vector3(0.0, bracket_height * 0.5, 0.0)
		add_child(bracket)

	_base_position = Vector3(0.0, bracket_height + flame_size * 0.5, 0.0)

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(flame_size, flame_size)
	_flame_material = StandardMaterial3D.new()
	_flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flame_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	quad.material = _flame_material
	_flame = MeshInstance3D.new()
	_flame.name = "Llama"
	_flame.mesh = quad
	_flame.position = _base_position
	# El billboard mueve el quad fuera del AABB que calcula Godot: sin margen parpadea de costado.
	_flame.extra_cull_margin = flame_size + flicker_sway
	add_child(_flame)

	_light = OmniLight3D.new()
	_light.name = "Luz"
	_light.position = _base_position
	add_child(_light)
	# En el editor la antorcha se ve pero no late: un titileo en el viewport solo gasta CPU mientras
	# se acomodan los nodos, y ademas mueve la luz de donde uno la esta plantando.
	set_process(not Engine.is_editor_hint())
	_apply_static()

## Lo que no depende del frame. Los setters de los exports llaman aca durante la carga de la escena,
## cuando todavia no hay nodos: de ahi los is_instance_valid.
func _apply_static() -> void:
	if not is_instance_valid(_light):
		return
	_light.light_energy = light_energy
	_light.omni_range = light_range
	_light.shadow_enabled = shadow_enabled
	_light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID if cheap_shadow else OmniLight3D.SHADOW_CUBE
	_light.shadow_normal_bias = shadow_normal_bias
	_light.shadow_bias = shadow_bias
	_light.light_volumetric_fog_energy = fog_energy
	_light.light_color = _tint()
	# El color tambien va al quad: sin esto el preview del editor, que no corre _process, mostraria
	# la llama del color con el que nace el material.
	if _flame_material != null:
		_flame_material.albedo_color = _tint()

## 0 = mundo vivo, 1 = muerto. Mismo contrato que StylizedFireflies._world_blend.
func _world_blend() -> float:
	if follow_world_burn and is_inside_tree():
		var manager: Node = get_node_or_null(^"/root/WorldManager")
		if manager != null:
			var target: int = int(manager.current)
			var shown: int = target if float(manager.scan_delay_for(global_position)) <= 0.0 else 1 - target
			return 1.0 if shown == 1 else 0.0
	return dead_blend

func _tint() -> Color:
	return color_living.lerp(color_dead, _world_blend())

## Tres senos de periodo que no encaja entre si: la suma no vuelve a repetirse en un ciclo corto, y
## eso es lo que separa "fuego" de "pulso de UI". Devuelve mas o menos -1..1.
func _flicker(time: float) -> float:
	var t: float = time * flicker_speed + phase * TAU
	return sin(t) * 0.6 + sin(t * 2.37 + 1.3) * 0.3 + sin(t * 5.11 + 2.7) * 0.1

func _process(_delta: float) -> void:
	if not is_instance_valid(_light) or not is_instance_valid(_flame):
		return
	var time: float = Time.get_ticks_msec() / 1000.0
	var flicker: float = _flicker(time)
	var pulse: float = clampf(1.0 + flicker * flicker_depth, 0.0, 2.0)
	var sway: Vector3 = Vector3(
		flicker * flicker_sway,
		sin(time * flicker_speed * 1.7 + phase * TAU) * flicker_sway * 0.5,
		cos(time * flicker_speed * 1.3 + phase * TAU) * flicker_sway
	)
	# El color se refresca por frame y no solo en _apply_static(): esa corre una vez por rebuild, y
	# al pasar el barrido del mundo la antorcha se quedaba con el color del mundo viejo.
	var tint: Color = _tint()
	_light.position = _base_position + sway
	_light.light_energy = light_energy * pulse
	_light.light_color = tint
	_flame.position = _base_position + sway
	if _flame_material != null:
		_flame_material.albedo_color = tint * pulse
