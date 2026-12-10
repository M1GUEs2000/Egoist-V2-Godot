class_name VfxTether extends MeshInstance3D
## Cinta tendida ENTRE dos puntos del mundo, que serpentea y se afina hacia sus dos anclas.
##
## No confundir con RibbonTrail: esa dibuja la HISTORIA de un movimiento (por donde paso la hoja) y
## la cola sobrevive al dueño. Esta no tiene historia — cada frame reconstruye el vinculo entre el
## origen y el destino de ESE frame, y si alguno se mueve la cinta entera lo sigue.
##
## No tiene _process a proposito: quien la usa (hoy TraversalBlock, que ya corre por frame para su
## glow) le pasa los dos extremos y la intensidad con update_tether(). Con un _process propio habria
## dos fuentes de verdad de frame y la cinta podria dibujarse contra las posiciones del frame anterior.

const SHADER := preload("res://visual/vfx_tether.gdshader")
## La cuerda del Brazo: linea brillante + trenza con dither (ver configure_arm).
const ARM_ROPE_SHADER := preload("res://visual/vfx_arm_rope.gdshader")

var _tuning: TraversalBlockTuning
## Eje de referencia para el plano de la ondulacion (forward x wave_up). UP sirve para cintas mas o
## menos horizontales; una que CUELGA casi vertical tiene forward x UP casi nulo y el plano gira de
## golpe con el minimo vaiven (la onda salta). Esas pasan un eje horizontal estable (ver
## HelpingHandHold, que pasa su Z local).
var wave_up := Vector3.UP
var _immediate: ImmediateMesh
var _material: ShaderMaterial

func _ready() -> void:
	_immediate = ImmediateMesh.new()
	mesh = _immediate
	# Los vertices se generan en espacio de mundo, asi que el nodo no puede heredar el transform del
	# bloque: varias instancias de traversal_block.tscn estan escaladas 2x-5x y la cinta saldria
	# deformada y desplazada.
	top_level = true
	transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

## Arma el material desde el tuning del bloque. Se llama despues de add_child (o sea, con _ready ya
## corrido): el material es lo unico que depende del tuning.
func configure(tuning: TraversalBlockTuning) -> void:
	_tuning = tuning
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"erosion_noise", _build_erosion_noise())
	_material.set_shader_parameter(&"erosion_scale", tuning.tether_erosion_scale)
	_material.set_shader_parameter(&"erosion_scroll", Vector2(tuning.tether_flow_speed, 0.0))
	_material.set_shader_parameter(&"erosion_strength", tuning.tether_erosion_strength)
	_material.set_shader_parameter(&"erosion_softness", tuning.tether_erosion_softness)
	_material.set_shader_parameter(&"belly", tuning.tether_belly)
	_material.set_shader_parameter(&"taper", tuning.tether_taper)
	_material.set_shader_parameter(&"edge_softness", tuning.tether_edge_softness)
	_material.set_shader_parameter(&"core_width", tuning.tether_core_width)
	_material.set_shader_parameter(&"core_gain", tuning.tether_core_gain)
	_material.set_shader_parameter(&"fade_at_origin", tuning.tether_fade_at_block)
	_material.set_shader_parameter(&"fade_at_target", tuning.tether_fade_at_player)
	_material.set_shader_parameter(&"brightness", tuning.tether_brightness)
	_material.set_shader_parameter(&"proximity_gain", tuning.tether_proximity_gain)

## Variante sobria para el agarre del Brazo. Reusa la misma cinta procedural sin acoplar el Brazo a
## los knobs de los bloques: el agarre solo necesita una linea recta, fina y constante entre sus dos
## anclas. El Resource temporal vive dentro del VFX y no participa de ningun estado de gameplay.
func configure_arm(tuning: ArmTuning) -> void:
	var arm_tether_tuning := TraversalBlockTuning.new()
	arm_tether_tuning.tether_width = tuning.grab_tether_width
	arm_tether_tuning.tether_segments = tuning.grab_tether_segments
	arm_tether_tuning.tether_wave_amplitude = 0.0
	arm_tether_tuning.tether_belly = 0.8
	arm_tether_tuning.tether_taper = 1.15
	arm_tether_tuning.tether_brightness = tuning.grab_tether_brightness
	arm_tether_tuning.tether_proximity_gain = 1.0
	arm_tether_tuning.tether_fade_at_block = 0.02
	arm_tether_tuning.tether_fade_at_player = 0.08
	configure(arm_tether_tuning)
	# La geometria es la misma cinta; solo cambia como se pinta. Los bloques siguen con SHADER.
	_material.shader = ARM_ROPE_SHADER
	_material.set_shader_parameter(&"brightness", tuning.grab_tether_brightness)

## Cambia la ondulacion en caliente: la vuelta del antebrazo del Brazo la usa para el latigazo y la
## devuelve a recta al terminar. Toca solo la copia de tuning de ESTA cinta (la de `configure_arm`
## es propia), nunca el Resource compartido de los bloques.
func set_wave(amplitude: float, frequency: float, speed: float, segments: int) -> void:
	if _tuning == null:
		return
	_tuning.tether_wave_amplitude = amplitude
	_tuning.tether_wave_frequency = frequency
	_tuning.tether_wave_speed = speed
	_tuning.tether_segments = segments

## Color puro de la feature que tiende esta cinta: `emission` va al nucleo y `color` al borde, el
## mismo reparto adentro-hacia-afuera que usa el tajo de la Espada.
func set_colors(color: Color, emission: Color) -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"tint", emission)
	_material.set_shader_parameter(&"fringe_tint", color)

## Reconstruye la cinta entre los dos puntos (en global) con la intensidad de este frame.
## `intensity` 0 la apaga; es tambien como el bloque la corta durante su hit_cooldown.
func update_tether(from: Vector3, to: Vector3, intensity: float) -> void:
	if _material == null or _tuning == null:
		return
	var axis := to - from
	var length := axis.length()
	if length < 0.01 or intensity <= 0.0:
		clear_tether()
		return
	visible = true
	_material.set_shader_parameter(&"intensity", intensity)
	# Solo lo lee la cuerda del Brazo (vueltas de la trenza por metro); el shader de los bloques no
	# tiene el uniform y lo ignora.
	_material.set_shader_parameter(&"rope_length", length)

	var forward := axis / length
	# Dos perpendiculares al eje: la ondulacion vive en ESE plano, asi la cinta serpentea en 3D de
	# verdad (entra y sale en profundidad) en vez de ondular plana como una bandera.
	var wave_a := forward.cross(wave_up)
	if wave_a.length_squared() < 0.0001:
		wave_a = forward.cross(Vector3.RIGHT)
	wave_a = wave_a.normalized()
	var wave_b := forward.cross(wave_a).normalized()

	var points := _sample_curve(from, forward, wave_a, wave_b, length)
	_build_strip(points)

## Cinta QUEBRADA: el mismo trazado pero pasando por puntos intermedios, para las cuerdas que no
## van derecho porque el mundo se les puso en el medio (ver PlayerArmGrab._wrap_rope). Cada tramo
## se muestrea por separado y se concatena, asi la cinta dobla en la esquina en vez de atravesarla.
##
## Con dos puntos es exactamente `update_tether`, asi que ese sigue siendo el camino corto.
func update_tether_path(path: PackedVector3Array, intensity: float) -> void:
	if _material == null or _tuning == null:
		return
	if path.size() < 2:
		clear_tether()
		return
	if path.size() == 2:
		update_tether(path[0], path[1], intensity)
		return
	var total := 0.0
	for i in range(path.size() - 1):
		total += path[i].distance_to(path[i + 1])
	if total < 0.01 or intensity <= 0.0:
		clear_tether()
		return
	visible = true
	_material.set_shader_parameter(&"intensity", intensity)
	_material.set_shader_parameter(&"rope_length", total)
	var points := PackedVector3Array()
	for i in range(path.size() - 1):
		var from := path[i]
		var axis := path[i + 1] - from
		var length := axis.length()
		if length < 0.001:
			continue
		var forward := axis / length
		var wave_a := forward.cross(wave_up)
		if wave_a.length_squared() < 0.0001:
			wave_a = forward.cross(Vector3.RIGHT)
		wave_a = wave_a.normalized()
		var wave_b := forward.cross(wave_a).normalized()
		var segment := _sample_curve(from, forward, wave_a, wave_b, length)
		# El primer punto de cada tramo es el ultimo del anterior: se salta para no repetirlo y no
		# dejar un triangulo degenerado justo en el quiebre.
		var start := 1 if points.size() > 0 else 0
		for j in range(start, segment.size()):
			points.append(segment[j])
	_build_strip(points)

## Apaga la cinta sin destruirla: el bloque la prende y la apaga muchas veces por partida.
func clear_tether() -> void:
	if not visible:
		return
	visible = false
	if _immediate != null:
		_immediate.clear_surfaces()

## Los puntos del eje de la cinta, de la ancla de origen (t = 0) a la de destino (t = 1).
func _sample_curve(from: Vector3, forward: Vector3, wave_a: Vector3, wave_b: Vector3,
		length: float) -> PackedVector3Array:
	var segments: int = maxi(_tuning.tether_segments, 2)
	var time := World.now()
	var points := PackedVector3Array()
	for i in range(segments + 1):
		var t := float(i) / float(segments)
		# La amplitud se apaga con sin(t*PI): la cinta nace y muere clavada en sus dos anclas y solo
		# se retuerce en el medio. Sin esto el extremo suelto baila alrededor del jugador y el
		# vinculo deja de leerse como vinculo.
		var envelope := sin(t * PI)
		# La fase RESTA tiempo, asi que la onda viaja del bloque hacia el jugador: es la direccion
		# de la energia (el bloque ofrece). Sumarlo la haria viajar al reves y leeria como absorber.
		var phase: float = t * _tuning.tether_wave_frequency * TAU - time * _tuning.tether_wave_speed
		# Dos senos de frecuencia distinta en ejes perpendiculares: uno solo da una onda regular de
		# libro; desfasados dan la S irregular que se retuerce.
		var offset := wave_a * sin(phase) + wave_b * sin(phase * 1.7 + 2.1) * 0.6
		points.append(from + forward * (length * t)
				+ offset * (_tuning.tether_wave_amplitude * envelope))
	return points

## Tira de triangulos alrededor del eje muestreado. El ancho se tiende perpendicular a la tangente
## Y a la vista, o sea la cinta rueda hasta encarar la camara sin perder su recorrido (mismo
## criterio que el billboard cilindrico del tajo, pero por segmento porque la curva no es recta).
func _build_strip(points: PackedVector3Array) -> void:
	_immediate.clear_surfaces()
	if points.size() < 2:
		return
	var eye := _camera_position(points[0])
	var half_width: float = _tuning.tether_width * 0.5
	var last := points.size() - 1
	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _material)
	for i in range(points.size()):
		var point := points[i]
		var tangent := _tangent_at(points, i, last)
		var side := tangent.cross(point.direction_to(eye))
		if side.length_squared() < 0.000001:
			# Mirando la cinta justo de punta el producto cruz degenera; cualquier perpendicular
			# estable sirve, el segmento se ve de canto igual.
			side = tangent.cross(Vector3.UP)
			if side.length_squared() < 0.000001:
				side = Vector3.RIGHT
		side = side.normalized() * half_width
		var u := float(i) / float(last)
		_immediate.surface_set_uv(Vector2(u, 0.0))
		_immediate.surface_add_vertex(point - side)
		_immediate.surface_set_uv(Vector2(u, 1.0))
		_immediate.surface_add_vertex(point + side)
	_immediate.surface_end()

## Tangente por diferencias centradas en el medio de la curva y laterales en los extremos: con la
## diferencia hacia adelante sola, el ancho pega un tironcito visible en las puntas.
func _tangent_at(points: PackedVector3Array, i: int, last: int) -> Vector3:
	if i == 0:
		return (points[1] - points[0]).normalized()
	if i == last:
		return (points[last] - points[last - 1]).normalized()
	return (points[i + 1] - points[i - 1]).normalized()

func _camera_position(fallback: Vector3) -> Vector3:
	var vp := get_viewport()
	if vp == null:
		return fallback + Vector3.UP * 10.0
	var camera := vp.get_camera_3d()
	if camera == null:
		return fallback + Vector3.UP * 10.0
	return camera.global_position

## Ruido procedural para la erosion: sin PNG en disco (cero arte final antes de H3). Seamless
## porque el shader lo repite y panea sobre la cinta.
func _build_erosion_noise() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = _tuning.tether_noise_frequency
	var texture := NoiseTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.seamless = true
	texture.noise = noise
	return texture
