@tool
class_name VfxRadialBurst extends Node3D
## Estallido radial: una corona de puas alrededor de un centro VACIO + chispas disparadas hacia
## afuera. Es el efecto de una habilidad que ARRANCA (doble salto, push del Player), no el impacto
## de un arma: la energia sale del centro en todas las direcciones, sin direccion privilegiada.
##
##   Core   - la corona y sus puas: SDF radial en visual/vfx_radial_burst.gdshader. Manda. El
##            centro queda hueco a proposito (ver el shader): relleno se lee como una pelota.
##   Sparks - motas estiradas que nacen SOBRE la corona (emision en anillo alrededor del eje Z
##            local, que es el eje del quad) y salen hacia afuera en su plano por radial_velocity.
##            Van en el plano y no en domo justamente para que sigan la orientacion del efecto:
##            emitidas hacia el Y del mundo se escaparian siempre para arriba, dijera lo que
##            dijera el aim. Toman el color del EXTREMO del gradiente de la corona, asi que
##            cambiar el gradiente recolorea el efecto entero.
##
## NADA de esto es billboard: el plano del estallido lo fija quien lo spawnea con el `aim` de
## VfxInjector.spawn_impact — arriba en un doble salto, la direccion del empujon en un push.
##
## Contrato VfxInjector: one_shot / play() / finished (+ tint_color/brightness para apply_look).
## Radial a proposito: VfxInjector.spawn_impact lo spawnea con aim = Vector3.ZERO (sin orientar).
##
## Sale en cada doble salto y en cada push, asi que es barato: un quad + un burst chico, sin
## luces ni colision.

signal finished

## Contrato VfxInjector. Un estallido es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true
## Segundos que dura la corona. Corto: el estallido tiene que SALIR con la habilidad, no llegar
## despues. Las chispas usan su lifetime propio y pueden seguir volando.
@export var duration := 0.22

@export_group("Color")
## A lo ancho de la corona: 0 pegado al vacio, 1 en la punta de las puas. El extremo (offset 1.0)
## es el color de las puntas Y de las chispas.
@export var gradient: Gradient:
	set(v):
		gradient = v
		_apply_look()
## Tinte multiplicado sobre el gradiente (contrato apply_look). Blanco = gradiente puro.
@export var tint_color := Color.WHITE:
	set(v):
		tint_color = v
		_apply_look()
## Brillo; >1 empuja el bloom del proyecto.
@export var brightness := 2.2:
	set(v):
		brightness = v
		_apply_look()

@export_group("Corona")
## Escala sobre su vida: nace chica y se ABRE. Una corona que solo se apaga no estalla.
@export var core_scale: Curve
## Tamano de la corona cuando la curva vale 1 (escala local, antes de la escala del spawner).
@export var core_size := 1.0

@export_group("Pinchos del borde")
## Cantidad de conos 3D pegados a la corona. 0 mantiene el burst plano para variantes que no los usen.
@export_range(0, 20, 1) var rim_spike_count := 0
## Radio local donde se fija la BASE de cada pincho; debe coincidir con el borde exterior de la corona.
@export_range(0.1, 1.5, 0.01) var rim_spike_radius := 0.46
## Cuanto se inclinan hacia el fondo del plano local (+Z). En un salto ese fondo es hacia abajo;
## contra una pared entra en ella, asi el anillo conserva su lectura de superficie.
@export_range(0.0, 2.0, 0.05) var rim_spike_depth := 0.75
## Cuanto conservan la salida radial. Menor que 1 hace que caigan hacia el fondo como los pinchos
## gruesos del wall bounce, en vez de leer como agujas planas saliendo del anillo.
@export_range(0.1, 1.5, 0.05) var rim_spike_radial_bias := 0.72
## Largo de los pinchos: la variacion rompe la silueta perfectamente circular sin romper la corona.
@export_range(0.05, 2.0, 0.01) var rim_spike_min_length := 0.25
@export_range(0.05, 3.0, 0.01) var rim_spike_max_length := 0.85

@export_group("Chispas")
## Cuantas chispas salen. La minima que lee: subirla encarece sin agregar lectura.
@export_range(0, 64, 1) var spark_amount := 14:
	set(v):
		spark_amount = v
		if _sparks != null:
			_sparks.amount = maxi(1, v)

## Boton de tuning en editor, mismo patron que VfxSwordImpact/VfxMaceImpact.
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

@onready var _core: MeshInstance3D = get_node_or_null("Core")
@onready var _sparks: GPUParticles3D = get_node_or_null("Sparks")

var _core_mat: ShaderMaterial
var _spark_mat: StandardMaterial3D
var _gradient_texture: GradientTexture1D
var _tween: Tween
var _rim_spikes: Array[Node3D] = []
var _rim_spike_material: StandardMaterial3D

func _ready() -> void:
	_grab_materials()
	_build_rim_spikes()
	_apply_look()

func play() -> void:
	_grab_materials()
	_build_rim_spikes()
	_apply_look()  # restaura alpha/color de los pinchos despues de un one-shot anterior
	if _tween != null:
		_tween.kill()
	if _sparks != null:
		_sparks.amount = maxi(1, spark_amount)
		_sparks.restart()
	if _core != null:
		_core.visible = true
	for spike in _rim_spikes:
		spike.visible = true
		spike.scale = Vector3(1.0, 0.08, 1.0)
	_apply_progress(0.0)
	_tween = create_tween()
	_tween.tween_method(_apply_progress, 0.0, 1.0, maxf(0.01, duration))
	_tween.finished.connect(_on_core_done, CONNECT_ONE_SHOT)

## Vida de la corona, 0->1. La curva decide la forma; esto solo la muestrea y se la pasa al shader
## (que a su vez la usa para el alpha, el crecimiento de las puas y el giro).
func _apply_progress(t: float) -> void:
	if _core != null:
		var s := core_size * (core_scale.sample_baked(t) if core_scale != null else 1.0)
		_core.scale = Vector3.ONE * maxf(0.001, s)
	if _core_mat != null:
		_core_mat.set_shader_parameter(&"progress", t)
	var spike_scale := lerpf(0.08, 1.0, sin(t * PI * 0.5))
	for spike in _rim_spikes:
		spike.scale = Vector3(1.0, spike_scale, 1.0)
	if _rim_spike_material != null:
		var color := _rim_spike_material.albedo_color
		color.a = pow(1.0 - t, 1.6)
		_rim_spike_material.albedo_color = color
		_rim_spike_material.emission_energy_multiplier = brightness * color.a

## La corona termino; las chispas pueden seguir en el aire. `finished` (que VfxInjector conecta a
## queue_free) espera a la ultima capa viva para no cortar particulas a mitad de vuelo.
func _on_core_done() -> void:
	if _core != null:
		_core.visible = false
	for spike in _rim_spikes:
		spike.visible = false
	if _sparks != null and _sparks.emitting:
		_sparks.finished.connect(func() -> void: finished.emit(), CONNECT_ONE_SHOT)
	else:
		finished.emit()

func _grab_materials() -> void:
	if _core_mat == null:
		var core := get_node_or_null("Core") as MeshInstance3D
		if core != null:
			_core_mat = core.material_override as ShaderMaterial
	if _spark_mat == null:
		var sparks := get_node_or_null("Sparks") as GPUParticles3D
		if sparks != null and sparks.draw_pass_1 != null:
			_spark_mat = sparks.draw_pass_1.surface_get_material(0) as StandardMaterial3D

## Pinchos con volumen: cada pivot queda FIJO sobre el borde de la corona y escala sobre su Y local,
## por lo que su base no se despega del anillo mientras la punta crece hacia afuera y hacia +Z.
func _build_rim_spikes() -> void:
	if rim_spike_count <= 0 or not _rim_spikes.is_empty():
		return
	_rim_spike_material = StandardMaterial3D.new()
	_rim_spike_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rim_spike_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_rim_spike_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rim_spike_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rim_spike_material.emission_enabled = true
	_rim_spike_material.disable_receive_shadows = true
	for index in rim_spike_count:
		# Variacion fija, no aleatoria: cada reproduccion mantiene una silueta explosiva y reconocible.
		var angle_jitter: float = [-0.05, 0.07, -0.02, 0.04, -0.08][index % 5]
		var angle := TAU * float(index) / float(rim_spike_count) + angle_jitter
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var tangent := Vector3(-sin(angle), cos(angle), 0.0)
		var tangent_sway: float = [-0.12, 0.08, -0.05, 0.14, -0.09][index % 5]
		var depth_scale: float = [0.72, 1.08, 0.86, 1.18, 0.94][index % 5]
		var length_weight: float = [0.92, 0.44, 1.0, 0.66, 0.82][index % 5]
		var direction := (radial * rim_spike_radial_bias + tangent * tangent_sway \
				+ Vector3(0.0, 0.0, rim_spike_depth * depth_scale)).normalized()
		var length := lerpf(rim_spike_min_length, rim_spike_max_length, length_weight)
		var pivot := Node3D.new()
		pivot.name = "RimSpike%d" % index
		pivot.position = radial * rim_spike_radius
		pivot.basis = Basis(Quaternion(Vector3.UP, direction))
		add_child(pivot)
		var cone := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = 0.06 if index % 3 else 0.09
		mesh.height = length
		mesh.radial_segments = 4
		mesh.rings = 1
		cone.mesh = mesh
		cone.position = Vector3.UP * length * 0.5
		cone.material_override = _rim_spike_material
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(cone)
		_rim_spikes.append(pivot)

## El gradiente es la fuente unica de color: la corona lo recorre entero y las chispas toman su
## extremo. Por eso las chispas NO tienen color propio en el inspector — tenerlo dejaria que se
## despegaran de la corona y el efecto se leeria como dos cosas distintas pasando a la vez.
func _apply_look() -> void:
	_grab_materials()
	if _core_mat != null:
		if gradient != null:
			if _gradient_texture == null:
				_gradient_texture = GradientTexture1D.new()
			_gradient_texture.gradient = gradient
			_core_mat.set_shader_parameter(&"core_gradient", _gradient_texture)
		_core_mat.set_shader_parameter(&"tint", tint_color)
		_core_mat.set_shader_parameter(&"brightness", brightness)
	if _spark_mat != null:
		var far := gradient.sample(1.0) if gradient != null else Color.WHITE
		var color := Color(far.r * tint_color.r, far.g * tint_color.g, far.b * tint_color.b, far.a)
		_spark_mat.albedo_color = color
		_spark_mat.emission = Color(color.r, color.g, color.b)
		_spark_mat.emission_energy_multiplier = brightness
	if _rim_spike_material != null:
		var far := gradient.sample(1.0) if gradient != null else Color.WHITE
		var color := Color(far.r * tint_color.r, far.g * tint_color.g, far.b * tint_color.b, far.a)
		_rim_spike_material.albedo_color = color
		_rim_spike_material.emission = Color(color.r, color.g, color.b)
		_rim_spike_material.emission_energy_multiplier = brightness
