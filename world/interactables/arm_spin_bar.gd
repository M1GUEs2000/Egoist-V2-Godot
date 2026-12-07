@tool
class_name ArmSpinBar extends ArmBar
## Tubo de PUNTAS NEGRAS: las vueltas de gimnasta. Te agarras del largo con el Brazo y das vueltas
## completas alrededor del eje con el ritmo de un PENDULO.
##
## Bajando aceleras, en el punto mas bajo vas a `spin_speed_max`, subiendo frenas y en la cuspide
## —justo encima del tubo— pasas lento a `spin_speed_min`. Pero pasas: el giro no se pausa ni se
## apaga nunca, y de ahi vuelve a acelerar. La velocidad depende SOLO de la altura (ver
## PlayerArmGrab._pendulum_speed): ni la llegada ni el stick la cambian, asi que el ritmo es siempre
## el mismo y se puede leer para salir a tiempo.
##
## EL TUBO SE SOSTIENE CON EL BOTON: mientras mantengas L1 seguis girando, y soltarlo te larga por la
## tangente. Estar en el tubo es sostener la cuerda, no quedarse.
##
## Salir es entonces de dos formas, y no rinden lo mismo: SOLTAR te da la tangente sola, SALTAR te da
## la tangente MAS el salto de piso completo. Las dos conservan el momentum horizontal de la velocidad
## de salida: la pone lo rapido que llegaste (ver ArmBar) y la recorta la ALTURA a la que soltas
## —entera abajo, `exit_speed_floor` en la cuspide, ver `exit_speed_scale`—. Se ve colgado del brazo
## estirado y girando con la vuelta (ver PlayerAnimationController._update_spin_visual).
##
## La tangente no sale cruda: el tubo SOLO te escupe hacia adelante o hacia atras, elevado
## `exit_assist_degrees`. De donde del arco te sueltes decide cual de las dos, nunca si salis a plomo:
## soltarse arriba o abajo dejaba de rendir recorrido y era la forma de desperdiciar la vuelta.
## Ver `assist_exit`.
##
## Al ENGANCHARTE la camara se planta detras del rumbo con el que te tiraste al tubo, en el plano del
## giro: mira hacia donde te balanceas, asi que al soltarte ya esta mirando la salida y no gira de
## nuevo. Mientras girás ademas se ALEJA (`camera_zoom_out`). Ver `_snap_camera_behind_swing`.
##
## El dash esta prohibido mientras giras: el tubo es dueño del recorrido hasta que salgas.

@export_group("Giro")
## Velocidad en la CUSPIDE, justo encima del tubo, en grados por segundo (360 = una vuelta por
## segundo). Es lo mas lento que va el giro: bajo se siente como que casi se para arriba, pero nunca
## llega a cero. Igual a `spin_speed_max` = gira parejo, sin pendulo.
@export var spin_speed_min := 25.0
## Velocidad en el PUNTO MAS BAJO, en grados por segundo: lo mas rapido que va el giro. Entre la
## cuspide y abajo se reparte como un pendulo (acelera bajando, frena subiendo).
@export var spin_speed_max := 360.0
## Invierte el sentido cuando el jugador llega sin velocidad util (agarre desde quieto). Con
## velocidad, el sentido lo decide hacia donde venia: el tubo no te frena para darte vuelta.
@export var spin_reversed := false
## Cuanto dura el empujon de la LLEGADA, en segundos de vida media. Si te enganchas mas rapido de lo
## que el pendulo da en ese punto —caerle encima al tubo por arriba—, el giro arranca a tu rapidez
## (tope `spin_speed_max`) en vez de clavarte en la velocidad de la cuspide, y el sobrante se gasta
## hasta quedar en el pendulo de siempre: con 0.5 se va en mas o menos la primera vuelta. Cuenta la
## rapidez ENTERA, no solo la que va a lo largo del giro: cayendo, casi toda es vertical. 0 = sin
## empujon (el frenazo de antes). Acelera el giro pero no la salida, que va por llegada y altura.
@export_range(0.0, 3.0, 0.05, "suffix:s") var entry_energy_half_life := 0.5

@export_group("Salida")
## Elevacion de las dos UNICAS salidas del tubo, en grados sobre el horizonte. El plano del giro es
## simetrico, asi que la de atras es la de adelante reflejada. En 0 el tubo te escupe en horizontal;
## en negativo, hacia el piso.
@export_range(-89.0, 89.0, 1.0) var exit_assist_degrees := 35.0
## Cuanto de la velocidad de salida rinde soltarse en la CUSPIDE, justo encima del tubo. La salida
## la sigue poniendo lo rapido que llegaste (`exit_speed_min`/`max`), y la ALTURA a la que soltas la
## recorta: abajo de todo rinde entera, en los costados a mitad de camino entre esto y 1, arriba
## esto. Va por altura y no por los °/s del giro para que retocar el pendulo no cambie la fuerza de
## las salidas. 1 = sin recorte. Con las 4 salidas del F3, la de ATRAS cae siempre en la cuspide:
## su fuerza es este numero.
@export_range(0.0, 1.0, 0.05) var exit_speed_floor := 0.4

@export_group("Camara")
## Cuanto se ALEJA la camara mientras giras, como factor del encuadre normal. 1 = no se aleja;
## 1.4 = entra un 40% mas de mundo. Es lo unico que el giro le hace a la camara mientras dura: no
## elige angulo y el stick sigue siendo tuyo, la vuelta entra en cuadro porque la camara se abre.
##
## Entra y sale con el `spin_focus_blend_time` de la camara, junto con el foco que pasa al eje.
@export_range(1.0, 3.0, 0.05) var camera_zoom_out := 1.4
## Segundos que tarda la camara en plantarse detras de tu balanceo al engancharte. 0 lo planta de
## una; un valor chico lo reparte para que no sea un corte.
@export_range(0.0, 2.0, 0.05) var camera_turn_seconds := 0.2

## Por debajo de esta velocidad (m/s, horizontal y perpendicular al tubo) no hay rumbo de llegada que
## seguir: la camara mira hacia el tubo desde el lado del que te agarraste.
const CAMERA_MIN_SWING_SPEED := 0.5

## Gizmo del editor: de donde lee el salto del jugador, y como se dibuja la trayectoria del SALTO
## MAXIMO desde el tubo (ver `_rebuild_jump_preview`).
const PLAYER_TUNING_PATH := "res://data/player_tuning.tres"
const JUMP_PREVIEW_STEP := 1.0 / 30.0
const JUMP_PREVIEW_MAX_TIME := 4.0
## Hasta cuantos metros por debajo del tubo se sigue dibujando la caida.
const JUMP_PREVIEW_MAX_DROP := 15.0
const JUMP_PREVIEW_MARK_SIZE := 0.4
const JUMP_PREVIEW_COLOR := Color(0.25, 1.0, 0.45)

var _jump_preview: MeshInstance3D
var _jump_preview_key := ""

## Flecha de salida del modo de 4 salidas (debug F3, `ArmTuning.spin_bar_four_exits`).
const EXIT_ARROW_LENGTH := 2.6
const EXIT_ARROW_HEAD_LENGTH := 0.9
const EXIT_ARROW_HEAD_RADIUS := 0.45
const EXIT_ARROW_SHAFT_WIDTH := 0.2
## Altura sobre los pies del jugador desde donde sale la flecha: mas o menos su centro.
const EXIT_ARROW_HEIGHT := 1.0
const EXIT_ARROW_COLOR := Color(1.0, 0.85, 0.1)

## Quien esta girando ahora (lo pone `interact`): de su ArmTuning sale si el modo de 4 salidas esta
## prendido y cuanto le toca a cada una.
var _rider: Player
## "Adelante" del modo de 4 salidas: horizontal, en el plano del giro, hacia donde te balanceabas al
## engancharte.
var _exit_forward := Vector3.ZERO
var _exit_arrow: Node3D

func _ready() -> void:
	super()
	if Engine.is_editor_hint():
		_refresh_jump_preview()

func _process(delta: float) -> void:
	super(delta)
	if Engine.is_editor_hint():
		_refresh_jump_preview()
		return
	_update_exit_arrow()

func interact(by: Node) -> bool:
	if not super.interact(by):
		return false
	var player := by as Player
	if player == null:
		return true
	var ratio := entry_ratio(player.velocity.length())
	var heading := _swing_heading(player)
	_rider = player
	_exit_forward = heading.normalized() if heading.length_squared() > 0.0001 \
			else axis().cross(Vector3.UP).normalized()
	_snap_camera_behind_swing(heading)
	# El cuerpo encara el plano del giro (perpendicular al tubo), como un gimnasta: asi el maniqui,
	# que la animacion gira alrededor del eje, da la vuelta de frente y no de costado.
	if heading.length_squared() > 0.0001:
		player.locomotion.set_facing(heading)
	var radius := orbit_radius_for(player.global_position)
	# La rapidez de ANTES del contacto (`approach_velocity`): si caiste sobre el tubo, `velocity` ya
	# viene recortada por el choque y el empujon de la llegada no haria nada.
	var arrival := player.approach_velocity.length() / maxf(0.05, radius)
	player.arm_grab.spin(self, axis(), grab_center(player.global_position), radius,
			_spin_sign(player), exit_speed_for(ratio), deg_to_rad(spin_speed_min),
			deg_to_rad(spin_speed_max), arrival, entry_energy_half_life)
	return true

## Al ENGANCHARTE, pone la camara detras del rumbo con el que te tiraste al tubo: tu velocidad
## horizontal, sin lo que va a lo largo del eje, o sea la direccion hacia la que te balanceas. Llegues
## por arriba o por abajo del tubo, la camara queda del lado del que viniste mirando hacia donde vas.
## Sin rumbo util (llegaste casi quieto) mira hacia el tubo desde el lado del que te agarraste.
##
## Del tubo se sale adelante o atras por ese mismo plano, asi que al soltarte ya esta mirando la
## salida. Despues del giro el stick vuelve a ser tuyo.
func _snap_camera_behind_swing(heading: Vector3) -> void:
	var camera_rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if camera_rig != null and heading.length_squared() > 0.0001:
		camera_rig.snap_behind(heading, 0.0, camera_turn_seconds)

## Hacia donde te balanceas al engancharte, en horizontal y sin lo que va a lo largo del tubo (ver
## `_snap_camera_behind_swing`). Vector3.ZERO si no hay ninguno util.
func _swing_heading(player: Player) -> Vector3:
	var flat_axis := Vector3(axis().x, 0.0, axis().z)
	var facing := Vector3(player.velocity.x, 0.0, player.velocity.z)
	if flat_axis.length_squared() > 0.0001:
		flat_axis = flat_axis.normalized()
		facing -= flat_axis * facing.dot(flat_axis)
	if facing.length() < CAMERA_MIN_SWING_SPEED:
		facing = grab_center(player.global_position) - player.global_position
		facing.y = 0.0
		if flat_axis.length_squared() > 0.0001:
			facing -= flat_axis * facing.dot(flat_axis)
	return facing if facing.length_squared() > 0.0001 else Vector3.ZERO

## Sentido del giro: el que ya traia el jugador (su velocidad proyectada sobre la tangente). Sin
## velocidad util cae al default del tubo, `spin_reversed`.
func _spin_sign(player: Player) -> float:
	var tangent := tangent_at(player.global_position)
	if tangent != Vector3.ZERO:
		var along := player.velocity.dot(tangent)
		if absf(along) > 0.5:
			return signf(along)
	return -1.0 if spin_reversed else 1.0

## Convierte la tangente de salida en una de las DOS salidas del tubo, y devuelve otra unitaria.
##
## Del tubo no se sale para arriba ni para abajo: siempre adelante o atras, elevado
## `exit_assist_degrees`. Soltarse de un columpio es un instante y el arco pasa rapido, y con la
## tangente cruda medio cuadro de diferencia era salir disparado o salir escupido a plomo — una
## salida que no rinde recorrido y desperdicia la vuelta que te costo ganar.
##
## Cual de las dos NO la decide la pieza: sale para donde la tangente ya iba, o sea de que mitad del
## giro te soltaste. Lo unico que se fuerza es la elevacion.
##
## Con el modo de 4 salidas del F3 prendido manda `_four_way_exit` en su lugar.
func assist_exit(tangent: Vector3) -> Vector3:
	var four_way := _four_way_exit(tangent)
	if four_way != Vector3.ZERO:
		return four_way
	var horizontal := Vector3(tangent.x, 0.0, tangent.z)
	if horizontal.length_squared() < 0.0001:
		# Tangente a plomo: pasa en los costados del arco, a la altura del tubo, y ahi no hay mitad
		# del giro que mande. Cae a un lado fijo de la pieza en vez de dejar salir para arriba.
		horizontal = axis().cross(Vector3.UP)
		if horizontal.length_squared() < 0.0001:
			return tangent  # tubo con el eje vertical: su giro ya es horizontal, no hay que elevar nada
	horizontal = horizontal.normalized()
	return horizontal.rotated(horizontal.cross(Vector3.UP).normalized(),
			deg_to_rad(exit_assist_degrees))

## Factor de la velocidad de salida segun la ALTURA a la que soltas (`radial`: unitario, del eje al
## jugador): `exit_speed_floor` en la cuspide, 1 abajo de todo, lineal con la altura en el medio.
##
## La altura se mide contra lo que el giro PUEDE subir con este eje: inclinado, el recorrido vertical
## se achica pero la cuspide sigue siendo la cuspide. Con el eje vertical no hay arriba ni abajo:
## rinde entera siempre, si no ese tubo nunca daria la salida maxima.
func exit_speed_scale(radial: Vector3) -> float:
	var axis_up := axis().normalized().dot(Vector3.UP)
	var vertical_range := sqrt(maxf(0.0, 1.0 - axis_up * axis_up))
	if vertical_range < 0.05:
		return 1.0
	var height := clampf(radial.dot(Vector3.UP) / vertical_range, -1.0, 1.0)
	return lerpf(exit_speed_floor, 1.0, (1.0 - height) * 0.5)

## Modo de 4 salidas (debug F3, `ArmTuning.spin_bar_four_exits`): la tangente cae en la salida cuyo
## centro tenga mas cerca EN PROPORCION a su ancho (`spin_bar_exit_*_degrees`), y sale EXACTA por esa
## direccion del plano del giro: adelante y atras en horizontal, arriba y abajo a plomo. Que la
## distancia se divida por el ancho es lo que pone la frontera entre dos vecinas en proporcion a sus
## anchos: con las cuatro en 90 son cuartos iguales.
##
## Vector3.ZERO si el modo esta apagado, si no hay nadie girando o si el tubo no tiene un "arriba" en
## su plano (eje vertical): ahi manda la salida normal.
func _four_way_exit(tangent: Vector3) -> Vector3:
	if _rider == null or not is_instance_valid(_rider) or not _rider.arm.tuning.spin_bar_four_exits \
			or tangent == Vector3.ZERO:
		return Vector3.ZERO
	var bar_axis := axis().normalized()
	var up := Vector3.UP - bar_axis * Vector3.UP.dot(bar_axis)
	if up.length_squared() < 0.0001:
		return Vector3.ZERO
	up = up.normalized()
	var forward := _exit_forward - bar_axis * _exit_forward.dot(bar_axis)
	forward -= up * forward.dot(up)
	if forward.length_squared() < 0.0001:
		return Vector3.ZERO
	forward = forward.normalized()
	var tuning := _rider.arm.tuning
	var exits: Array[Vector3] = [forward, up, -forward, -up]
	var widths: Array[float] = [tuning.spin_bar_exit_forward_degrees, tuning.spin_bar_exit_up_degrees,
			tuning.spin_bar_exit_back_degrees, tuning.spin_bar_exit_down_degrees]
	var best := Vector3.ZERO
	var best_score := INF
	for index in exits.size():
		if widths[index] <= 0.0:
			continue  # salida en 0: no existe
		var score := tangent.angle_to(exits[index]) / widths[index]
		if score < best_score:
			best_score = score
			best = exits[index]
	return best

## La flecha grande del modo de 4 salidas: mientras girás en este tubo apunta, desde el centro del
## jugador, a la salida que te tocaria si soltaras AHORA. Con el modo apagado no se ve.
func _update_exit_arrow() -> void:
	var riding := _rider != null and is_instance_valid(_rider) \
			and _rider.arm_grab.is_grabbing_point(self) and _rider.arm_grab.is_orbiting()
	var direction := _four_way_exit(_rider.arm_grab.orbit_tangent()) if riding else Vector3.ZERO
	if direction == Vector3.ZERO:
		if _exit_arrow != null:
			_exit_arrow.visible = false
		return
	if _exit_arrow == null:
		_exit_arrow = _build_exit_arrow()
	_exit_arrow.visible = true
	var origin := _rider.global_position + Vector3.UP * EXIT_ARROW_HEIGHT
	var up_hint := axis().normalized() if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
	_exit_arrow.global_transform = Transform3D(Basis.looking_at(direction, up_hint), origin)

## Palo + punta, a lo largo de -Z (lo que `Basis.looking_at` apunta). Sin sombra y sin prueba de
## profundidad: es un aviso, se tiene que ver aunque el cuerpo o el tubo la tapen.
func _build_exit_arrow() -> Node3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = EXIT_ARROW_COLOR
	material.no_depth_test = true
	material.render_priority = 10
	var arrow := Node3D.new()
	arrow.name = "ExitArrow"
	arrow.top_level = true
	var shaft_length := EXIT_ARROW_LENGTH - EXIT_ARROW_HEAD_LENGTH
	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(EXIT_ARROW_SHAFT_WIDTH, EXIT_ARROW_SHAFT_WIDTH, shaft_length)
	shaft_mesh.material = material
	var shaft := MeshInstance3D.new()
	shaft.mesh = shaft_mesh
	shaft.position = Vector3.FORWARD * shaft_length * 0.5
	var head_mesh := CylinderMesh.new()
	head_mesh.top_radius = 0.0
	head_mesh.bottom_radius = EXIT_ARROW_HEAD_RADIUS
	head_mesh.height = EXIT_ARROW_HEAD_LENGTH
	head_mesh.material = material
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.rotation.x = -PI * 0.5  # la punta (+Y del cilindro) pasa a mirar -Z
	head.position = Vector3.FORWARD * (shaft_length + EXIT_ARROW_HEAD_LENGTH * 0.5)
	for part: MeshInstance3D in [shaft, head]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arrow.add_child(part)
	add_child(arrow)
	return arrow

## Rehace el gizmo solo si cambio algo que lo mueve: la pieza, sus salidas o el salto del jugador.
## Se mira cada frame del editor porque los exports del tubo no avisan al cambiar.
func _refresh_jump_preview() -> void:
	var tuning := load(PLAYER_TUNING_PATH) as PlayerTuning
	if tuning == null:
		return
	var key := "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [global_transform, exit_assist_degrees,
			exit_speed_max, tuning.jump_max_apex_height, tuning.jump_duration,
			tuning.jump_forward_impulse_ratio, tuning.move_speed,
			tuning.momentum_bleed_seconds_per_unit, tuning.momentum_bleed_air, tuning.max_speed]
	if key == _jump_preview_key and _jump_preview != null:
		return
	_jump_preview_key = key
	_rebuild_jump_preview(tuning)

## Gizmo SOLO DEL EDITOR: la trayectoria, mas o menos, del salto MAS LARGO que se puede hacer desde
## el tubo, una linea por cada una de sus dos salidas. Es para medir a ojo hasta donde llega al armar
## el nivel; jugando no existe.
##
## Supone lo mejor: llegaste a toda velocidad (`exit_speed_max`), saltaste (no solo soltaste) con el
## stick hacia la salida y sin sprint. Sale desde el eje, en el centro del tubo. Se arma con los
## numeros de verdad: el momentum del tubo (la salida asistida, que se va frenando en el aire con
## `momentum_bleed_air`) mas el salto de piso completo de `PlayerTuning` (su altura, su duracion y su
## avance). Las cruces marcan la cuspide del salto y donde vuelve a pasar a la altura del tubo.
func _rebuild_jump_preview(tuning: PlayerTuning) -> void:
	if _jump_preview == null:
		_jump_preview = MeshInstance3D.new()
		_jump_preview.name = "JumpPreview"
		_jump_preview.top_level = true
		_jump_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = JUMP_PREVIEW_COLOR
		material.no_depth_test = true
		_jump_preview.material_override = material
		# Interno y sin owner: no se guarda en la escena ni aparece en el arbol.
		add_child(_jump_preview, false, Node.INTERNAL_MODE_FRONT)
	_jump_preview.global_transform = Transform3D.IDENTITY
	var side := axis().cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		_jump_preview.mesh = null
		return
	side = side.normalized()
	var mesh := ImmediateMesh.new()
	for direction: Vector3 in [side, -side]:
		var points := _jump_preview_points(direction, tuning)
		if points.size() < 2:
			continue
		mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		var apex := points[0]
		var level_point := Vector3.INF
		for i in range(points.size() - 1):
			mesh.surface_add_vertex(points[i])
			mesh.surface_add_vertex(points[i + 1])
			if points[i + 1].y > apex.y:
				apex = points[i + 1]
			elif level_point == Vector3.INF and points[i + 1].y <= global_position.y \
					and points[i].y > global_position.y:
				level_point = points[i + 1]
		_add_preview_cross(mesh, apex)
		if level_point != Vector3.INF:
			_add_preview_cross(mesh, level_point)
		mesh.surface_end()
	_jump_preview.mesh = mesh

## Simula el salto maximo hacia `direction` (horizontal y unitaria) en pasos fijos, igual que lo
## arma el jugador: Player.jump_from_support pisa la vertical con el salto de piso, y el momentum
## horizontal de la salida del tubo (PlayerArmGrab._release_along_tangent) se suma al avance del
## salto y se drena en el aire.
func _jump_preview_points(direction: Vector3, tuning: PlayerTuning) -> PackedVector3Array:
	var exit := assist_exit(direction)
	var momentum := Vector3(exit.x, 0.0, exit.z) * exit_speed_max
	var duration := maxf(0.001, tuning.jump_duration)
	var vertical := 4.0 * tuning.jump_max_apex_height / duration
	var jump_gravity := -8.0 * tuning.jump_max_apex_height / (duration * duration)
	var jump_forward := direction * vertical * tuning.jump_forward_impulse_ratio
	var bleed := tuning.move_speed / maxf(0.001, tuning.momentum_bleed_seconds_per_unit) \
			* tuning.momentum_bleed_air
	var point := global_position
	var points := PackedVector3Array([point])
	var elapsed := 0.0
	while elapsed < JUMP_PREVIEW_MAX_TIME and point.y > global_position.y - JUMP_PREVIEW_MAX_DROP:
		var horizontal := jump_forward + momentum
		if tuning.max_speed > 0.0:
			horizontal = horizontal.limit_length(tuning.max_speed)
		point += (horizontal + Vector3.UP * vertical) * JUMP_PREVIEW_STEP
		vertical += jump_gravity * JUMP_PREVIEW_STEP
		momentum = momentum.move_toward(Vector3.ZERO, bleed * JUMP_PREVIEW_STEP)
		elapsed += JUMP_PREVIEW_STEP
		points.append(point)
	return points

func _add_preview_cross(mesh: ImmediateMesh, at: Vector3) -> void:
	var half := JUMP_PREVIEW_MARK_SIZE * 0.5
	for offset: Vector3 in [Vector3.RIGHT * half, Vector3.UP * half, Vector3.BACK * half]:
		mesh.surface_add_vertex(at - offset)
		mesh.surface_add_vertex(at + offset)
