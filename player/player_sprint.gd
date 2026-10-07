class_name PlayerSprint extends Node
## Bloque componible: mantiene el NIVEL de sprint (0-1) y devuelve el multiplicador que cada
## sistema de movimiento le aplica a su propio tuning. No mueve al jugador ni pisa velocidades:
## solo escala. Con nivel 0 todos los canales devuelven 1.0 y el juego se comporta exactamente
## como si el modulo no existiera — el "base" sigue siendo el de siempre.
##
## Dos fuentes pueden prenderlo: el input manual (si `sprint_input_enabled`) y una celda de GridMap
## llamada `sprint_boost`. La celda lo mantiene a nivel pleno mientras haya contacto y durante
## `sprint_block_boost_duration` después de salir, sin costo de meter; atravesarla en aire no activa
## nada. Ambas fuentes comparten exactamente los mismos canales y consumidores.
##
## Tener el sprint activo CUESTA meter (`sprint_meter_drain_per_second` barras por segundo). Sin
## meter no se puede cargar y el nivel cae solo: la carrera compite con el gasto de combate.
##
## `meter_button` NO es "el boton de correr": es el boton de GASTAR METER, y el sprint es una de sus
## dos funciones. La otra son las variantes reforzadas de los taps direccionales de arma (ver
## Sword._try_spend_tap_x_meter). Sostenerlo moviendose paga las dos cosas a la vez — drenaje del
## sprint mas el costo del tap — y eso todavia no esta tuneado como un costo unico.
##
## El multiplicador se aplica SIEMPRE en el consumidor, nunca escribiendo sobre PlayerTuning: asi
## `tuning.move_speed` sigue siendo la referencia base para los calculos que la usan como UNIDAD
## de medida y no como velocidad. Caso concreto: el angulo del wall jump mide tu velocidad tangente
## contra `move_speed` — si el sprint escalara el Resource, correr te sacaria mas perpendicular de
## la pared a igual velocidad real, que es lo contrario de lo que el sprint deberia hacer.

## Canales de escalado. Cada uno tiene su porcentaje propio en PlayerTuning (grupo Sprint), asi se
## puede decidir por separado cuanto le entra el sprint a cada pieza del movimiento.
const MOVE_SPEED := &"move_speed"
const DASH_DISTANCE := &"dash_distance"
const JUMP_HEIGHT := &"jump_height"
const JUMP_FORWARD := &"jump_forward"
const WALL_SLIDE_INITIAL := &"wall_slide_initial"
const WALL_SLIDE_FINAL := &"wall_slide_final"
const WALL_SLIDE_ACCEL := &"wall_slide_accel"
const WALL_JUMP_H := &"wall_jump_h"
const WALL_JUMP_V := &"wall_jump_v"
const WALL_IMPULSE := &"wall_impulse"
const MOMENTUM_MAX := &"momentum_max"
const CAMERA_FOV := &"camera_fov"
const BOOST_TILE_NAME := &"sprint_boost"
const COLLISION_SAMPLE_DEPTH := 0.05
## Tolera microhuecos del solver sin interpretar que el jugador salió y volvió a entrar al bloque.
const BOOST_CONTACT_RELEASE_GRACE := 0.12

signal level_changed(level: float)
## Evento discreto por cada celda nueva. Puede emitirse aunque el nivel ya esté a 1 para que cámara
## y VFX marquen cada bloque de una cadena corta.
signal block_boost_activated

## Nivel actual del sprint: 0 = valores base, 1 = sprint pleno (todos los bonos al maximo).
var level := 0.0

var _body: Player
var _boost_until := -INF
## Último contacto por celda. La gracia evita reimpactos por microhuecos del solver sin impedir que
## otro bloque cercano dispare su propio evento.
var _boost_contact_times: Dictionary = {}

func setup(body: Player) -> void:
	_body = body

func tick(delta: float) -> void:
	if _body == null:
		return
	var t := _body.tuning
	var previous := level
	if World.real_now() < _boost_until:
		level = 1.0
	elif _boost_until > -INF:
		# El bloque promete una ventana exacta y gratuita: al vencer no entra al decay cobrado del
		# sprint manual. Si algun dia se vuelve a habilitar el input y sigue sostenido, toma el relevo.
		_boost_until = -INF
		level = 1.0 if _is_charging() else 0.0
	elif _is_charging():
		level = minf(1.0, level + delta / maxf(0.001, t.sprint_charge_seconds))
	else:
		level = maxf(0.0, level - delta / maxf(0.001, t.sprint_decay_seconds))
	# El sprint se cobra mientras este encendido, no solo mientras lo cargues: el tramo de decay
	# todavia te esta dando bono, asi que todavia paga. El costo es fraccion del meter completo,
	# asi que subir las barras maximas no abarata la carrera.
	if level > 0.0 and World.real_now() >= _boost_until and _body.meter != null:
		var drain := t.sprint_meter_drain_per_second * float(_body.meter.bars()) * delta
		_body.meter.gain_bars(-drain)
	if not is_equal_approx(level, previous):
		level_changed.emit(level)

## Se llama despues de `move_and_slide`: reconoce el item por nombre dentro del MeshLibrary.
## El conjunto de bloques paga el EVENTO una sola vez por contacto continuo (VFX, impulso y recarga),
## pero sostiene el boost mientras se toca. Al salir deja de extender la ventana y solo se rearma el
## evento después de separarse físicamente durante BOOST_CONTACT_RELEASE_GRACE.
func update_after_move() -> bool:
	if _body == null:
		return false
	var now := World.real_now()
	for key: String in _boost_contact_times.keys():
		if now >= float(_boost_contact_times[key]) + BOOST_CONTACT_RELEASE_GRACE:
			_boost_contact_times.erase(key)
	var activated_new_contact := false
	var can_activate := _body.is_grounded() or (
			_body.wall_slide != null and _body.wall_slide.is_sliding)
	if can_activate:
		for index: int in _body.get_slide_collision_count():
			var collision := _body.get_slide_collision(index)
			var grid := collision.get_collider() as GridMap
			if grid == null or grid.mesh_library == null:
				continue
			var sample := collision.get_position() - collision.get_normal() * COLLISION_SAMPLE_DEPTH
			var cell := grid.local_to_map(grid.to_local(sample))
			var item := grid.get_cell_item(cell)
			if item == GridMap.INVALID_CELL_ITEM:
				continue
			# Las MeshLibraries generadas desde un mesh group pueden conservar el nombre del
			# MeshInstance (`SprintBoost`) aunque la celda fuente se llame `sprint_boost`.
			# Snake case hace que ambos formatos tengan el mismo contrato de gameplay.
			if _boost_tile_base_name(grid.mesh_library.get_item_name(item)) != String(BOOST_TILE_NAME):
				continue
			var key := "%d:%d:%d:%d" % [grid.get_instance_id(), cell.x, cell.y, cell.z]
			var is_new_contact := not _boost_contact_times.has(key)
			_boost_contact_times[key] = now
			# Contacto sostenido: conserva completa la duración de salida sin repetir el evento.
			activate_boost(_body.tuning.sprint_block_boost_duration)
			if is_new_contact:
				_body.spawn_sprint_block_vfx(collision.get_position(), collision.get_normal())
				block_boost_activated.emit()
				activated_new_contact = true
			break
	return activated_new_contact

## Activa todos los canales del sprint a potencia plena durante una ventana gratuita.
func activate_boost(duration: float) -> void:
	if duration <= 0.0:
		return
	_boost_until = maxf(_boost_until, World.real_now() + duration)
	if level < 1.0:
		level = 1.0
		level_changed.emit(level)

## Distingue el boost gratuito del bloque del sprint manual. El feedback específico de pared usa
## esta fuente, no el nivel genérico, para no encenderse en cualquier wall slide.
func is_block_boost_active() -> bool:
	return World.real_now() < _boost_until

## Energia visual restante del bloque. Mientras hay contacto `activate_boost` mantiene la ventana
## llena; al separarse baja linealmente durante la duracion declarada en PlayerTuning. Al tocar
## otro bloque vuelve a 1 junto con el nuevo impacto.
func block_boost_remaining_ratio() -> float:
	if _body == null or not is_block_boost_active():
		return 0.0
	var duration := maxf(0.001, _body.tuning.sprint_block_boost_duration)
	return clampf((_boost_until - World.real_now()) / duration, 0.0, 1.0)

## Multiplicador del canal para el nivel actual: 1.0 sin sprint, 1 + bono a sprint pleno.
func scale(channel: StringName) -> float:
	if _body == null or level <= 0.0:
		return 1.0
	return 1.0 + _bonus_percent(channel) * 0.01 * level

## Tira el sprint a cero de golpe. Lo llama el stun: comerse un golpe te apaga la carrera.
func cancel() -> void:
	_boost_until = -INF
	if level == 0.0:
		return
	level = 0.0
	level_changed.emit(level)

## El nombre del item sin su sufijo de afiliación de mundo. El boost también existe como
## `sprint_boost_living` / `sprint_boost_dead` (ver `GridMapWorldBurn._affiliation_for`): el sufijo
## decide en qué mundo la celda es sólida, no si empuja. Un tile que no llega a existir en este
## mundo no colisiona, así que nunca entra por acá.
func _boost_tile_base_name(item_name: String) -> String:
	var base := item_name.to_snake_case()
	for suffix: String in ["_living", "_dead"]:
		if base.ends_with(suffix):
			return base.substr(0, base.length() - suffix.length())
	return base

func _is_charging() -> bool:
	if not _body.tuning.sprint_input_enabled:
		return false
	if not Input.is_action_pressed("meter_button"):
		return false
	# Sin meter no hay carrera: el nivel se cae solo aunque sigas apretando.
	if _body.meter != null and _body.meter.meter() <= 0.0:
		return false
	if not _body.tuning.sprint_requires_move_input:
		return true
	if _body.locomotion == null:
		return false
	return _body.locomotion.has_move_input(_body.locomotion.read_move_input())

func _bonus_percent(channel: StringName) -> float:
	var t := _body.tuning
	match channel:
		MOVE_SPEED:
			return t.sprint_move_speed_bonus
		DASH_DISTANCE:
			return t.sprint_dash_distance_bonus
		JUMP_HEIGHT:
			return t.sprint_jump_height_bonus
		JUMP_FORWARD:
			return t.sprint_jump_forward_bonus
		WALL_SLIDE_INITIAL:
			return t.sprint_wall_slide_initial_speed_bonus
		WALL_SLIDE_FINAL:
			return t.sprint_wall_slide_final_speed_bonus
		WALL_SLIDE_ACCEL:
			return t.sprint_wall_slide_acceleration_bonus
		WALL_JUMP_H:
			return t.sprint_wall_jump_h_bonus
		WALL_JUMP_V:
			return t.sprint_wall_jump_v_bonus
		WALL_IMPULSE:
			return t.sprint_wall_impulse_bonus
		MOMENTUM_MAX:
			return t.sprint_momentum_max_bonus
		CAMERA_FOV:
			return t.sprint_fov_bonus
	return 0.0
