@tool
class_name WorldMembership extends Node
## Módulo componible (ex WorldMembership.cs): decide en qué mundo está activo el dueño
## (dónde aparece / es golpeable) y le da un eco abstracto si está en el otro mundo; sigue
## desacoplado de qué le hace al mundo de los demás
## (eso es WorldSwitchTrigger). Nodo hijo del objeto/enemigo; absorbe las 4 subclases de v1.
##
##  - FIXED:   activo solo en su mundo (afiliación fija).           [enemigo por defecto]
##  - BOTH:    activo siempre, en ambos mundos.
##  - TIMED:   voltea su afiliación cada shift_interval segundos (la pieza intermitente).
##  - FOLLOWS: su afiliación sigue al mundo actual (siempre activo).
##
## Presencia del otro mundo (enemigos, bloques, plataformas: todo dueño la hereda). Lo que está
## en el mundo opuesto NO desaparece — deja de ser sólido y pasa a leerse en dos capas:
##
##  - CONSTANTE: humo alrededor del contorno + afterimages (copias del mesh que quedan atrás
##    al moverse). Dice "acá hay algo, y va para allá".
##  - POR PULSOS: el borde del cuerpo se enciende y LATE (cáscara: interior vacío, contorno
##    encendido, ver other_world_shell.gdshader). Ese latido es el reloj de todo: cuando el
##    borde late, el humo también sube un poco de brillo (other_world_smoke_pulse_boost).
##
## hide_when_inactive: si true, apaga la colisión del padre al quedar inactivo (ya NO lo apaga
## visualmente: eso ahora lo resuelve la cáscara). Si false no la toca — el dueño decide, que es
## lo que hace el enemigo (EnemyBase maneja su collision_layer por su cuenta).

signal changed(active: bool)

enum Mode { FIXED, BOTH, TIMED, FOLLOWS }

## Margen en metros que el frente local recorre DE MÁS después de cubrir la pieza: el filo tiene
## ancho propio (burn_edge) y el ruido lo muerde (burn_erosion), así que sin esto el barrido termina
## con el fuego todavía encima de la geometría.
const LOCAL_BURN_MARGIN := 3.0

const BURN_SHADER: Shader = preload("res://visual/world_burn.gdshader")
const SHELL_SHADER: Shader = preload("res://visual/other_world_shell.gdshader")
const SMOKE_SHADER: Shader = preload("res://visual/other_world_smoke.gdshader")
const SMOKE_TUNING: Resource = preload("res://data/other_world_smoke_tuning.tres")
## Flipbook 8x8 de humo simulado (bundle Brackeys, greybox prestado hasta H3). El sheet trae la
## forma Y el movimiento; el color lo pone el shader con la afiliacion.
##
## Vive COPIADO en assets/textures/vfx/ y no en assets_por_aprobar/, que es donde esta el bundle
## original: esa carpeta tiene un .gdignore, o sea que Godot no la escanea ni le genera los .import.
## Un preload contra una carpeta ignorada no es un warning, es un error de PARSEO, y como este
## script es core el proyecto entero dejaba de arrancar -- ninguna escena, ni la main.
const SMOKE_FLIPBOOK: Texture2D = preload("res://assets/textures/vfx/wispy_smoke_01_8x8.tga")

## Corre la presencia del otro mundo DENTRO del editor. Apagado por defecto y
## a propósito: este script es @tool, y con la vista previa prendida
## `_set_shell_active()` escribe `material_override` sobre las mallas del dueño.
## En un nodo generado esas mallas no tienen owner y no se guardan, pero en una
## escena hecha a mano SÍ están en el .tscn — guardarla dejaría el material de
## cáscara pegado ahí para siempre. Por eso se prende por nodo y no global: lo
## usan 18 escenas del proyecto y ninguna tiene que enterarse de esto.
@export var preview_in_editor := false

@export var mode := Mode.FIXED
@export var affiliation := World.Kind.LIVING
@export var hide_when_inactive := true
@export var shift_interval := 3.0  # solo Mode.TIMED
## Al voltear su afiliación por Mode.TIMED, la pieza se barre con SU PROPIA onda de world burn
## (mismo shader que el switch global, origen en su centro) en vez de aparecer de golpe. No toca
## el mundo de nadie: es un barrido local, sólo sobre esta pieza.
##
## Apagado por default a propósito: WorldMembership vive también en enemigos y en piezas que se
## barren con la onda GLOBAL del switch, y esas no deben tener onda propia. Sólo lo pide la pieza
## que parpadea. Requiere que los meshes del dueño usen visual/world_burn.gdshader — sin eso no
## hay nada que barrer y esto no hace nada.
@export var local_burn_enabled := false
## Velocidad del frente de la onda local, en m/s. Sólo con local_burn_enabled.
@export var local_burn_speed := 12.0
## Pinta los meshes del dueño con color plano V3 segun mode/affiliation (naranja=vivo,
## morado=muerto, gris=Mode.BOTH; ver [[Colores de mundo]]). Apagado por default:
## WorldMembership tambien vive en enemigos, que pintan su propio color en EnemyBase — esto no
## debe pisarlos salvo que la pieza lo pida explicitamente.
@export var paint_prototype_material := false
## Muestra humo abstracto del mundo opuesto cuando el dueño esta inactivo en el mundo actual.
@export var other_world_echo_enabled := true
## Segundos extra antes de mostrar la silueta y humo tras cambiar de mundo.
## Sirve para piezas grandes cuyo world burn debe terminar de cruzar toda la malla.
@export_range(0.0, 10.0, 0.01) var other_world_echo_delay := 0.0
## Distancia adicional que debe avanzar el frente del burn tras alcanzar el
## centro del objeto. Se convierte a tiempo usando la velocidad real del
## switch actual, que puede ser distinta del tuning global.
@export_range(0.0, 100.0, 0.01) var other_world_echo_tail_distance := 0.0
## Particulas que componen el contorno de humo.
@export var other_world_echo_particle_amount := 44
## Radio del contorno de humo alrededor del dueño, en metros.
@export var other_world_echo_radius := 0.58
## Energia minima del humo y luz cuando el dueño no se mueve.
@export var other_world_echo_min_energy := 0.35
## Energia maxima, aun tenue, cuando alcanza other_world_echo_motion_speed.
@export var other_world_echo_max_energy := 0.9
## Velocidad que alcanza el brillo maximo del eco, en m/s.
@export var other_world_echo_motion_speed := 4.0
## Alcance de la luz tenue del eco, en metros.
@export var other_world_echo_light_range := 3.0

# --- Cascara + latido del borde (la capa POR PULSOS) ---
# El cuerpo fuera de mundo ya no desaparece: se vacia y su contorno se enciende (ver
# other_world_shell.gdshader). Ese borde LATE, y el latido es el reloj de toda la presencia —
# el humo se le engancha (other_world_smoke_pulse_boost). No son dos efectos sueltos.
## Finura del contorno encendido: mas alto = anillo mas fino.
@export var other_world_rim_sharpness := 3.0
## Energia del borde en la CRESTA del latido.
@export var other_world_rim_max_energy := 2.4
## Velocidad del latido, en pulsos por segundo.
@export var other_world_pulse_speed := 0.8
## Relleno tenue del interior de la cascara. En 0 queda solo el borde.
@export var other_world_fill_energy := 0.03
## Cuanto del latido del borde se contagia al humo. En 0 el humo ignora el pulso y queda plano.
@export var other_world_smoke_pulse_boost := 0.35
# --- Afterimages (la capa CONSTANTE, junto con el humo) ---
# Copias del mesh que quedan atras al moverse. Son siluetas reconocibles: rompen a proposito la
# regla de "nada de siluetas exactas" (decision 2026-07-13) — la estela ES el dato.
## Deja estela al moverse. Cuesta un MeshInstance3D por copia; apagarlo no rompe nada.
@export var afterimages_enabled := true
## Segundos entre copia y copia mientras se mueve. Mas bajo = estela mas densa.
@export var afterimage_interval := 0.09
## Segundos que tarda una copia en apagarse del todo.
@export var afterimage_lifetime := 0.45
## Velocidad minima para dejar estela, en m/s. Debajo de esto no deja nada (un fantasma quieto
## no arrastra nada).
@export var afterimage_min_speed := 1.5
## Energia del borde de una copia recien nacida. De ahi baja a cero durante su vida.
@export var afterimage_rim_energy := 1.6

var is_active := true

var _shift_left := 0.0
var _other_world_echo_anchor: Node3D
var _other_world_echo: GPUParticles3D
var _other_world_echo_material: ShaderMaterial
var _other_world_echo_local_center := Vector3.UP * 0.9
var _echo_last_position := Vector3.ZERO
var _echo_has_last_position := false
var _shell_meshes: Array[MeshInstance3D] = []
var _shell_materials: Array[ShaderMaterial] = []
var _shell_on := false
var _pulse := 0.0  # valor vertical de la senoide; por debajo de 0 no hay presencia visible
var _pulse_progress := 0.0  # 0..1 entre el valle y la cresta, para interpolar contorno y brillo
var _afterimage_host: Node3D
var _afterimage_next_at := 0.0
var _last_applied_world := -1
var _other_world_echo_visible_at := 0.0
# --- Onda local del burn (sólo Mode.TIMED con local_burn_enabled) ---
var _burn_materials: Array[ShaderMaterial] = []
## Metros que debe recorrer el frente local desde el centro del dueño hasta cubrirlo entero.
var _burn_reach := 0.0
var _local_burn_elapsed := 0.0
var _local_burn_running := false
## switch_count global al arrancar la onda local. Distingue la llamada a _on_world_changed que hace
## el propio TIMED (mismo token: la onda sigue) de un switch de mundo real (token nuevo: se corta).
var _local_burn_token := -1
# Si el dueño va a aparecer con la onda, la cáscara no puede tapar el burn
# mientras WorldMembership espera a que el frente alcance su centro.
var _suppress_other_world_echo := false

@onready var _target := get_parent() as Node3D

## ¿Este nodo tiene que hacer algo ahora mismo? En el juego siempre; en el
## editor solo con la vista previa prendida.
func _corre() -> bool:
	return not Engine.is_editor_hint() or preview_in_editor


func _ready() -> void:
	if not _corre():
		set_process(false)
		return
	WorldManager.world_changed.connect(_on_world_changed)
	_shift_left = shift_interval
	call_deferred("_setup_other_world_echo")
	# Diferido igual que el eco: los materiales de burn los crea el DUEÑO en su _ready, que corre
	# después del de este módulo (los hijos van primero). Sin esperar, la lista saldría vacía.
	call_deferred("_setup_local_burn")
	_on_world_changed(WorldManager.current)

## Re-evalúa la afiliación contra el mundo actual y vuelve a emitir `changed`. Lo llama
## el dueño cuando setea `affiliation` por código: su `_ready` corre DESPUÉS del de este
## módulo, así que sin esto el módulo se quedaría con la afiliación vieja (ver SpikeWall).
func refresh() -> void:
	_on_world_changed(WorldManager.current)

func _process(delta: float) -> void:
	if not _corre():
		return
	_update_other_world_echo(delta)
	_update_local_burn(delta)
	if mode != Mode.TIMED or shift_interval <= 0.0:
		return
	_shift_left -= delta
	if _shift_left > 0.0:
		return
	_shift_left = shift_interval
	affiliation = World.Kind.DEAD if affiliation == World.Kind.LIVING else World.Kind.LIVING
	# El shader compara el `affiliation` del material contra el mundo del frente, así que la
	# afiliación nueva tiene que llegar a los materiales ANTES de largar la onda.
	_sync_burn_affiliation()
	_start_local_burn()
	_on_world_changed(WorldManager.current)

## No se voltea en el frame del switch: espera a que la onda del scan lo alcance (delay =
## distancia al origen / velocidad, ver WorldManager). Por eso el mundo destino "aparece" barrido
## por el frente en vez de todo junto. Sin onda el delay es 0 y esto es sincrónico, como antes.
func _on_world_changed(world: World.Kind) -> void:
	# El shader World Burn revela por píxel desde el primer contacto. La
	# membresía, en cambio, se actualiza cuando el frente llega al centro. Sin
	# este paso la cáscara del mundo opuesto lo cubría hasta entonces y la pieza
	# parecía aparecer desde su mitad.
	# Un switch de mundo GLOBAL manda sobre el barrido propio: la onda grande ya va a cruzar esta
	# pieza, y dejar las dos corriendo la dibujaría contra dos frentes a la vez.
	if _local_burn_running and WorldManager.switch_count != _local_burn_token:
		_end_local_burn()
	_suppress_other_world_echo = _will_be_active_in(world)
	if _suppress_other_world_echo:
		_set_shell_active(false)
		if _other_world_echo != null:
			_other_world_echo.visible = false
			_other_world_echo.emitting = false
	var delay := 0.0
	if _target != null:
		delay = WorldManager.scan_delay_for(_target.global_position)
	if delay <= 0.0:
		_apply_world(world)
		return
	var token := WorldManager.switch_count
	var tree := get_tree()
	# El dueño puede salir del árbol mientras una señal global de cambio sigue en vuelo. En ese
	# caso no existe SceneTree donde esperar y esta membresía ya no tiene nada que actualizar.
	if tree == null:
		return
	await tree.create_timer(delay).timeout
	# Mientras la onda venía en camino el mundo volvió a cambiar: esta onda quedó vieja y la
	# nueva ya trae su propio turno para este objeto.
	if WorldManager.switch_count != token or not is_instance_valid(_target):
		return
	_apply_world(world)

func _exit_tree() -> void:
	if _other_world_echo_anchor != null and is_instance_valid(_other_world_echo_anchor):
		_other_world_echo_anchor.queue_free()
	if _afterimage_host != null and is_instance_valid(_afterimage_host):
		_afterimage_host.queue_free()

## ¿El dueño esta mostrandose como cascara (vacio, contorno encendido) ahora mismo?
func is_shell_active() -> bool:
	return _shell_on

static func _smoke_float(property_name: StringName, fallback: float) -> float:
	var value: Variant = SMOKE_TUNING.get(property_name)
	return fallback if value == null else float(value)

func _smoke_vector2(property_name: StringName, fallback: Vector2) -> Vector2:
	var value: Variant = SMOKE_TUNING.get(property_name)
	if value == null:
		return fallback
	return value as Vector2

func _smoke_pulse() -> float:
	var width := _smoke_float(&"pulse_curve_width", 1.25)
	if width <= 0.0:
		return 0.0
	var height := _smoke_float(&"pulse_curve_height", 1.0)
	var midpoint := _smoke_float(&"pulse_curve_midpoint", 0.0)
	return midpoint + height * sin(World.now() * TAU / width)

func _update_pulse_progress() -> void:
	var height := _smoke_float(&"pulse_curve_height", 1.0)
	var midpoint := _smoke_float(&"pulse_curve_midpoint", 0.0)
	if height <= 0.0:
		_pulse_progress = 1.0 if _pulse > midpoint else 0.0
		return
	_pulse_progress = clampf(inverse_lerp(midpoint - height, midpoint + height, _pulse), 0.0, 1.0)

func _is_pulse_visible() -> bool:
	return _pulse > 0.0

func _pulse_visible_time_left() -> float:
	var width := _smoke_float(&"pulse_curve_width", 1.25)
	var height := _smoke_float(&"pulse_curve_height", 1.0)
	var midpoint := _smoke_float(&"pulse_curve_midpoint", 0.0)
	if width <= 0.0 or height <= 0.0 or not _is_pulse_visible():
		return 0.0
	var threshold := -midpoint / height
	if threshold <= -1.0:
		return INF
	if threshold >= 1.0:
		return 0.0
	var phase := fposmod(World.now() * TAU / width, TAU)
	var descending_zero := PI - asin(threshold)
	return fposmod(descending_zero - phase, TAU) * width / TAU

## Prepara una ShaderMaterial de cascara por cada mesh del dueño. No se aplica todavia: vive en
## `material_override`, que PISA el material real sin destruirlo — al volver a este mundo se pone
## en null y el objeto recupera su look intacto (incluido el color que EnemyBase pinta por su
## cuenta en `surface_override_material`, que ocupa otro slot y no se toca).
func _setup_shell() -> void:
	if _target == null:
		return
	# `owned = false` (el cuarto parametro) a proposito: el arma del atacante NO cuelga de donde la
	# dejo su escena — el controller de animacion la reparenta al hueso de la mano para que lo que
	# se ve sea lo que golpea, y un `reparent` deja al mesh sin `owner`. Con el default (`owned =
	# true`) la hoja quedaba fuera de esta foto: el cuerpo se vaciaba en cascara y el arma seguia
	# solida al lado, que es justo lo que la lectura del otro mundo no puede permitirse.
	for node in _target.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var material := ShaderMaterial.new()
		material.shader = SHELL_SHADER
		_shell_meshes.append(mesh)
		_shell_materials.append(material)

func _set_shell_active(on: bool) -> void:
	if on == _shell_on:
		return
	_shell_on = on
	for i in _shell_meshes.size():
		var mesh := _shell_meshes[i]
		if is_instance_valid(mesh):
			mesh.material_override = _shell_materials[i] if on else null

## El latido del borde. Es el reloj de toda la presencia: esta misma onda tambien empuja el humo.
func _update_shell(color: Color) -> void:
	_pulse = _smoke_pulse()
	_update_pulse_progress()
	# El valor se interpola sobre toda la senoide. Bajo 0 no se redibuja: al reaparecer conserva
	# exactamente los valores que le correspondian en ese punto, sin reiniciar la curva.
	var visible := _is_pulse_visible()
	var rim_energy := lerpf(_smoke_float(&"rim_min_energy", 0.0),
			_smoke_float(&"rim_max_energy", other_world_rim_max_energy), _pulse_progress)
	var rim_alpha := lerpf(_smoke_float(&"rim_min_alpha", 0.0),
			_smoke_float(&"rim_max_alpha", 1.0), _pulse_progress)
	for material in _shell_materials:
		material.set_shader_parameter("rim_color", color)
		material.set_shader_parameter("rim_energy", rim_energy)
		material.set_shader_parameter("rim_sharpness", _smoke_float(&"rim_sharpness", other_world_rim_sharpness))
		# El relleno es una capa estable. En la prueba actual sus valores globales estan en cero;
		# conservar este contrato permite restaurarlo sin volver a engancharlo a la senoide.
		material.set_shader_parameter("fill_energy", _smoke_float(&"fill_energy", other_world_fill_energy))
		material.set_shader_parameter("fill_alpha", _smoke_float(&"fill_alpha", 0.1))
		material.set_shader_parameter("rim_alpha", rim_alpha if visible else 0.0)

## Estela: copias del mesh que quedan CLAVADAS donde pasó el cuerpo (por eso cuelgan de un host
## fijo en la escena y no del dueño — si fueran hijas suyas lo seguirian y no habria estela).
## Cada copia nace con el borde encendido y se apaga sola; al llegar a cero se libera.
func _spawn_afterimage(color: Color, lifetime: float) -> void:
	if _afterimage_host == null:
		return
	for mesh in _shell_meshes:
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree():
			continue
		var material := ShaderMaterial.new()
		material.shader = SHELL_SHADER
		material.set_shader_parameter("rim_color", color)
		material.set_shader_parameter("rim_energy", afterimage_rim_energy)
		material.set_shader_parameter("rim_sharpness", other_world_rim_sharpness)
		material.set_shader_parameter("fill_energy", 0.0)  # la estela es contorno puro
		material.set_shader_parameter("rim_alpha", 1.0)
		var ghost := MeshInstance3D.new()
		ghost.mesh = mesh.mesh
		ghost.material_override = material
		_afterimage_host.add_child(ghost)
		ghost.global_transform = mesh.global_transform  # despues de entrar al arbol
		var fade := ghost.create_tween()
		fade.set_parallel(true)
		fade.tween_property(material, "shader_parameter/rim_energy", 0.0, lifetime)
		fade.tween_property(material, "shader_parameter/rim_alpha", 0.0, lifetime)
		fade.chain().tween_callback(ghost.queue_free)

## El eco se vuelve hermano del dueño en la escena, no hijo suyo: asi sigue siendo visible cuando
## hide_when_inactive apaga la estructura real. Es la misma lectura abstracta para enemigos y mundo.
func _setup_other_world_echo() -> void:
	if _target == null or not _target.is_inside_tree() or not other_world_echo_enabled:
		return
	var contour_radius := _infer_other_world_echo_shape()
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_tree().root
	if Engine.is_editor_hint():
		# En el editor nada se mueve, así que la estela nunca nace y el motivo
		# para colgar esto de la escena (no seguir al dueño) no aplica. Colgarlo
		# del dueño evita meter dos nodos sueltos por membresía en la raíz: con
		# 48 islas eso son 96 nodos tirados en el árbol de la escena.
		host = _target
	_setup_shell()
	# Las copias de la estela quedan clavadas donde nacieron, asi que necesitan un host que NO
	# siga al dueño (el ancla del humo si lo sigue).
	_afterimage_host = Node3D.new()
	_afterimage_host.name = "OtherWorldAfterimages"
	host.add_child(_afterimage_host)
	_other_world_echo_anchor = Node3D.new()
	_other_world_echo_anchor.name = "OtherWorldEcho"
	host.add_child(_other_world_echo_anchor)

	_other_world_echo = GPUParticles3D.new()
	_other_world_echo.name = "Smoke"
	_other_world_echo.amount = int(_smoke_float(&"particle_amount", float(other_world_echo_particle_amount)))
	_other_world_echo.lifetime = _smoke_float(&"lifetime", 1.35)
	_other_world_echo.randomness = _smoke_float(&"randomness", 0.55)
	_other_world_echo.emitting = false
	_other_world_echo_anchor.add_child(_other_world_echo)

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	process.emission_sphere_radius = contour_radius
	process.direction = Vector3.UP
	process.spread = _smoke_float(&"spread", 38.0)
	process.initial_velocity_min = _smoke_float(&"velocity_min", 0.08)
	process.initial_velocity_max = _smoke_float(&"velocity_max", 0.35)
	process.gravity = Vector3(0.0, _smoke_float(&"gravity", 0.16), 0.0)
	process.damping_min = _smoke_float(&"damping_min", 0.08)
	process.damping_max = _smoke_float(&"damping_max", 0.25)
	process.scale_min = _smoke_float(&"scale_min", 0.45)
	process.scale_max = _smoke_float(&"scale_max", 1.0)
	# El puff se ABRE mientras sube. Sin esto la columna tiene ancho parejo de abajo a arriba y lee
	# como un chorro, no como humo que se expande al alejarse de su origen.
	var growth := clampf(_smoke_float(&"growth", 0.6), 0.0, 0.95)
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 1.0 - growth))
	scale_curve.add_point(Vector2(1.0, 1.0))
	var scale_texture := CurveTexture.new()
	scale_texture.curve = scale_curve
	process.scale_curve = scale_texture
	# El RGB de la rampa NO es el color del humo (ese sale del uniform smoke_color): es el PROGRESO
	# de vida 0..1 que el shader usa para subir el mip y disolver el puff. El alpha sigue siendo la
	# curva de opacidad. Dos datos en la misma rampa, que es la unica via que tiene una particula
	# para contarle su vida al shader sin builtins dudosos.
	var smoke_gradient := Gradient.new()
	smoke_gradient.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	smoke_gradient.colors = PackedColorArray([
			Color(0.0, 0.0, 0.0, _smoke_float(&"alpha_start", 0.0)),
			Color(0.3, 0.3, 0.3, _smoke_float(&"alpha_mid", 0.5)),
			Color(1.0, 1.0, 1.0, _smoke_float(&"alpha_end", 0.0)),
	])
	var smoke_ramp := GradientTexture1D.new()
	smoke_ramp.gradient = smoke_gradient
	process.color_ramp = smoke_ramp
	_other_world_echo.process_material = process

	_other_world_echo_material = ShaderMaterial.new()
	_other_world_echo_material.shader = SMOKE_SHADER
	_other_world_echo_material.set_shader_parameter("opacity", _smoke_float(&"smoke_opacity", 0.55))
	_other_world_echo_material.set_shader_parameter("loops", _smoke_float(&"smoke_loops", 1.0))
	_other_world_echo_material.set_shader_parameter("soft_fade", _smoke_float(&"smoke_soft_fade", 0.35))
	_other_world_echo_material.set_shader_parameter("flipbook", SMOKE_FLIPBOOK)
	var smoke_mesh := QuadMesh.new()
	smoke_mesh.size = _smoke_vector2(&"quad_size", Vector2(0.9, 0.9))
	smoke_mesh.material = _other_world_echo_material
	_other_world_echo.draw_pass_1 = smoke_mesh
	_update_other_world_echo(0.0)

## Las dos capas de la presencia del otro mundo:
##   CONSTANTE — humo (siempre que este fuera de mundo) + afterimages (solo si se mueve).
##   POR PULSOS — el borde de la cascara late, y ese mismo latido le sube un poco el brillo al
##                humo (other_world_smoke_pulse_boost). El pulso manda; el humo lo acompaña.
func _update_other_world_echo(delta: float) -> void:
	if _other_world_echo_anchor == null or _target == null:
		return
	_other_world_echo_anchor.global_position = _target.to_global(_other_world_echo_local_center)
	var is_other_world := other_world_echo_enabled and mode != Mode.BOTH and mode != Mode.FOLLOWS \
			and not _suppress_other_world_echo and not is_active and World.now() >= _other_world_echo_visible_at
	_set_shell_active(is_other_world)
	if not is_other_world or _other_world_echo_material == null:
		_other_world_echo.visible = false
		_other_world_echo.emitting = false
		_echo_last_position = _target.global_position
		_echo_has_last_position = true
		return
	var speed := 0.0
	if _target is CharacterBody3D:
		var character := _target as CharacterBody3D
		speed = Vector2(character.velocity.x, character.velocity.z).length()
	elif _echo_has_last_position and delta > 0.0:
		speed = Vector2(_target.global_position.x - _echo_last_position.x,
				_target.global_position.z - _echo_last_position.z).length() / delta
	_echo_last_position = _target.global_position
	_echo_has_last_position = true
	var color := World.world_emission(affiliation)

	_update_shell(color)
	var pulse_visible := _is_pulse_visible()
	# El humo es la lectura CONSTANTE del otro mundo; el pulso solo controla el borde y contagia
	# algo de energía. Apagar el emisor en cada valle hacía que nunca llegara a formar un volumen.
	_other_world_echo.visible = true
	_other_world_echo.emitting = true

	var motion := clampf(speed / maxf(0.01, _smoke_float(&"motion_speed", other_world_echo_motion_speed)), 0.0, 1.0)
	# El humo sigue el mismo progreso valle-cresta que el borde.
	var energy := lerpf(_smoke_float(&"min_energy", other_world_echo_min_energy),
			_smoke_float(&"max_energy", other_world_echo_max_energy), motion) \
			+ _pulse_progress * _smoke_float(&"smoke_pulse_boost", other_world_smoke_pulse_boost)
	var particle_glow := maxf(1.0, _pulse_progress * _smoke_float(&"particle_pulse_glow", 8.0))
	_other_world_echo_material.set_shader_parameter("smoke_color", color)
	_other_world_echo_material.set_shader_parameter("energy", energy * particle_glow)
	# El humo es presencia constante; solo el contorno obedece la senoide.
	_other_world_echo_material.set_shader_parameter("pulse_alpha", 1.0)

	# Conserva los frames saltados, pero solo durante el tramo positivo de esta misma senoide.
	var afterimage_lifetime_in_pulse := minf(afterimage_lifetime, _pulse_visible_time_left())
	if afterimages_enabled and pulse_visible and speed >= afterimage_min_speed \
			and afterimage_lifetime_in_pulse > 0.01 and World.now() >= _afterimage_next_at:
		_afterimage_next_at = World.now() + afterimage_interval
		_spawn_afterimage(color, afterimage_lifetime_in_pulse)

## Los CharacterBody suelen tener el origen en los pies y las estructuras lo tienen en su centro.
## Tomamos los meshes reales para que el humo abrace volumen visible en ambos casos.
func _infer_other_world_echo_shape() -> float:
	var radius := _smoke_float(&"radius", other_world_echo_radius)
	var highest_center := _other_world_echo_local_center.y
	for node in _target.find_children("*", "MeshInstance3D", true):
		var mesh_instance := node as MeshInstance3D
		# call_deferred puede disparar el setup un frame despues de que el dueño (o alguno
		# de sus meshes recien instanciados) salga del arbol; to_global/to_local tiran error
		# sobre nodos fuera de arbol, asi que los salteamos en vez de ensuciar la consola.
		if not mesh_instance.is_inside_tree():
			continue
		var bounds := mesh_instance.get_aabb()
		var center := _target.to_local(mesh_instance.to_global(bounds.get_center()))
		var scale := mesh_instance.global_transform.basis.get_scale()
		var horizontal_radius := maxf(bounds.size.x * absf(scale.x), bounds.size.z * absf(scale.z)) * 0.5
		radius = maxf(radius, horizontal_radius)
		highest_center = maxf(highest_center, center.y)
	_other_world_echo_local_center.y = highest_center
	return radius

## Junta los ShaderMaterial de world_burn que ya creó el dueño y mide cuánto tiene que viajar el
## frente local para cubrirlo entero. No crea ni pisa materiales: sólo toma referencia de los que
## hay, así el dueño sigue siendo el que decide colores y texturas.
func _setup_local_burn() -> void:
	if _target == null or not local_burn_enabled or not _target.is_inside_tree():
		return
	var center := _target.global_position
	for node in _target.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_inside_tree():
			continue
		for surface in mesh.mesh.get_surface_count():
			# El slot del DUEÑO, no el material efectivo: `material_override` le gana al surface
			# override, y si la pieza nace fuera de su mundo la cáscara ya lo ocupó para cuando
			# esto corre. Preguntando por el efectivo volvería el shell y no quedaría un solo
			# material de burn que barrer ni al que sincronizarle la afiliación.
			var material := mesh.get_surface_override_material(surface) as ShaderMaterial
			if material == null:
				material = mesh.mesh.surface_get_material(surface) as ShaderMaterial
			if material == null or material.shader != BURN_SHADER:
				continue
			if not _burn_materials.has(material):
				_burn_materials.append(material)
		var bounds := mesh.get_aabb()
		var scale := mesh.global_transform.basis.get_scale()
		var size := Vector3(bounds.size.x * absf(scale.x), bounds.size.y * absf(scale.y),
				bounds.size.z * absf(scale.z))
		var mesh_center := mesh.to_global(bounds.get_center())
		_burn_reach = maxf(_burn_reach, center.distance_to(mesh_center) + size.length() * 0.5)
	_burn_reach += LOCAL_BURN_MARGIN
	_sync_burn_affiliation()

## El shader compara el `affiliation` del material contra el mundo del frente. Con Mode.TIMED esa
## afiliación cambia sola, así que el uniform que el dueño seteó una vez en su _ready quedaría viejo.
func _sync_burn_affiliation() -> void:
	for material in _burn_materials:
		material.set_shader_parameter(&"affiliation", int(affiliation))

func _local_burn_duration() -> float:
	return _burn_reach / maxf(local_burn_speed, 0.01)

## Larga el barrido propio desde el centro del dueño. El mundo del frente es el mundo GLOBAL actual:
## así, si la pieza vuelve a su mundo se revela adentro del frente, y si se va se consume desde el
## centro hacia afuera — el mismo criterio del switch global, en chiquito.
func _start_local_burn() -> void:
	if not local_burn_enabled or _burn_materials.is_empty() or local_burn_speed <= 0.0:
		return
	if _target == null or not _target.is_inside_tree():
		return
	_local_burn_running = true
	_local_burn_elapsed = 0.0
	_local_burn_token = WorldManager.switch_count
	var color := World.world_emission(affiliation)
	for material in _burn_materials:
		material.set_shader_parameter(&"burn_local_enabled", true)
		material.set_shader_parameter(&"burn_local_origin", _target.global_position)
		material.set_shader_parameter(&"burn_local_world", int(WorldManager.current))
		material.set_shader_parameter(&"burn_local_color", color)
		material.set_shader_parameter(&"burn_local_radius", 0.0)

func _update_local_burn(delta: float) -> void:
	if not _local_burn_running:
		return
	_local_burn_elapsed += delta
	if _local_burn_elapsed >= _local_burn_duration():
		_end_local_burn()
		return
	var radius := _local_burn_elapsed * local_burn_speed
	var origin := _target.global_position if _target != null else Vector3.ZERO
	for material in _burn_materials:
		material.set_shader_parameter(&"burn_local_radius", radius)
		material.set_shader_parameter(&"burn_local_origin", origin)

## Devuelve la pieza al frente GLOBAL. En reposo el burn global tiene radio 1e9, así que la pieza
## queda dibujada (o descartada) por su afiliación sola, como cualquier otra.
func _end_local_burn() -> void:
	if not _local_burn_running:
		return
	_local_burn_running = false
	for material in _burn_materials:
		material.set_shader_parameter(&"burn_local_enabled", false)

func _apply_world(world: World.Kind) -> void:
	_suppress_other_world_echo = false
	# Una pieza TIMED cambia sin que cambie el mundo global: el "switch" es suyo, y la onda local
	# corriendo es la prueba. Sin esto el eco no esperaba nada y la cáscara tapaba su propio burn.
	var is_switch := _local_burn_running or (_last_applied_world >= 0 and _last_applied_world != int(world))
	_last_applied_world = int(world)
	if mode == Mode.FOLLOWS:
		affiliation = world
	is_active = mode == Mode.BOTH or world == affiliation
	var echo_delay := other_world_echo_delay
	if _local_burn_running:
		# La barre su propia onda, más lenta o más rápida que la global: el eco no puede aparecer
		# hasta que ese frente termine de cruzarla, o taparía el burn con la cáscara.
		echo_delay = maxf(_local_burn_duration() - _local_burn_elapsed, 0.0)
	elif other_world_echo_tail_distance > 0.0:
		echo_delay = other_world_echo_tail_distance / maxf(WorldManager.scan_speed(), 0.01)
	_other_world_echo_visible_at = World.now() + echo_delay if is_switch and not is_active else 0.0
	if hide_when_inactive:
		_apply_visibility()
	_paint_prototype()
	_update_other_world_echo(0.0)
	changed.emit(is_active)

func _will_be_active_in(world: World.Kind) -> bool:
	return mode == Mode.BOTH or mode == Mode.FOLLOWS or world == affiliation

## Color fijo por mode/affiliation, no por is_active: la pieza se lee del mismo color
## este o no en su mundo actual (el eco de cascara ya comunica eso por su cuenta).
func _paint_prototype() -> void:
	if not paint_prototype_material or _target == null:
		return
	var color := World.colors_tuning.prototype_both
	if mode != Mode.BOTH:
		color = World.world_color(affiliation)
	World.paint_all_surfaces(_target, World.prototype_material_v3(color))

func _apply_visibility() -> void:
	if _target == null:
		return
	# El cuerpo fuera de mundo YA NO desaparece: se queda visible y se VACIA en una cascara de
	# contorno encendido (ver _set_shell_active). Solo se esconde de verdad si el eco esta apagado,
	# porque ahi no hay cascara que mostrar y dejarlo solido lo confundiria con algo golpeable.
	_target.visible = is_active or other_world_echo_enabled
	# El pasto de una pieza generada es un MultiMeshInstance3D, que NO es un MeshInstance3D sino su
	# hermano: la cáscara lo ignora entero (_setup_shell junta MeshInstance3D y nada más), así que
	# el césped de una isla fuera de mundo se quedaba opaco y sólido encima del fantasma. No se le
	# arma cáscara propia — other_world_shell.gdshader no está escrito para el billboard del pasto:
	# se esconde y el contorno de la roca es el único dato.
	for node in _target.find_children("*", "MultiMeshInstance3D", true, false):
		(node as MultiMeshInstance3D).visible = is_active
	# ponytail: no tocamos la colisión de un CharacterBody3D — perdería el movimiento
	# (mismo guard que con el CharacterController en v1). Los que se ocultan no son agentes.
	if _target is CharacterBody3D:
		return
	# `recursive = true, owned = false`, los dos a propósito y los dos costaron un bug.
	#
	# Acá había un solo `false`, que caía en `recursive` y dejaba `owned` en su default `true`. Una
	# pieza generada falla las DOS condiciones: su shape cuelga de un StaticBody3D hijo (o sea que
	# es nieta, no hija) y nada de lo generado tiene `owner`. Las islas de AreaScatter3D fallaban
	# las dos a la vez y nunca se les apagaba una colisión: la del mundo muerto seguía sólida.
	#
	# Bajar recursivo también alcanza las Area3D hijas del dueño (hurtbox, trigger), y eso es lo
	# que corresponde: este módulo decide dónde la pieza aparece Y dónde es golpeable, así que algo
	# fuera de mundo no puede seguir recibiendo golpes. Los agentes ya salieron por el guard de
	# arriba, que es quien maneja su propio collision_layer.
	for shape in _target.find_children("*", "CollisionShape3D", true, false):
		shape.set_deferred("disabled", not is_active)
