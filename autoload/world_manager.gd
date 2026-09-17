@tool
extends Node
## Dueño del mundo actual (ex WorldManager.cs). Autoload: WorldManager.
##
## Es @tool solo para existir dentro del editor: WorldMembership también lo es
## y se conecta a `world_changed` en su _ready. Sin esto, un autoload normal no
## corre en el editor y la conexión falla. No hace trabajo por frame — no tiene
## _ready ni _process — así que estar vivo en el editor no cuesta nada.
##
## El switch NO es instantáneo en el espacio: sale una onda (scan) desde el origen del trigger que
## lo disparó y se expande. Cada WorldMembership se voltea recién cuando la onda lo alcanza, así que
## las cosas del mundo destino van apareciendo al paso del frente. El visual de la onda lo dibuja
## WorldScan; los números los pone data/world_scan_tuning.tres.
##
## Sin origen (y sin player en escena) no hay onda: el switch es instantáneo, como antes. Eso es lo
## que deja funcionar a una escena sin jugador.

signal world_changed(world: World.Kind)
## La onda arrancó. `world` es el mundo DESTINO (de él sale el color de la onda), `origin` el punto
## global donde nace, `speed` la velocidad del frente en m/s y `max_radius` su alcance en metros
## (ver switch_world). Solo se emite si hay onda.
signal scan_started(world: World.Kind, origin: Vector3, speed: float, max_radius: float)

## Origen nulo: no hay onda, el switch cae de golpe en todo el mapa.
const NO_ORIGIN := Vector3.INF
## Sin override de velocidad: switch_world usa tuning.speed (ver _resolve_speed).
const NO_SPEED := -1.0
## Sin override de alcance: switch_world usa tuning.max_radius.
const NO_RADIUS := -1.0

var tuning: WorldScanTuning = preload("res://data/world_scan_tuning.tres")
var current := World.Kind.LIVING
## Cuántos switches van. Sirve de token: una membresía que está esperando a la onda lo compara al
## despertar y descarta su turno si mientras tanto el mundo volvió a cambiar.
var switch_count := 0

var _scan_origin := NO_ORIGIN
var _scan_start := 0.0
var _scan_speed := 0.0
var _scan_max_radius := 0.0

## `origin` = de dónde sale la onda, en espacio global. Lo pasa el trigger que causó el switch
## (bloque golpeado, enemigo al morir). Sin él, la onda nace en el jugador.
## `speed` = velocidad del frente en m/s para ESTE switch (ver TraversalBlock.world_switch_speed,
## que pasa la suya por bloque). NO_SPEED usa tuning.speed, el default del proyecto.
## `max_radius` = alcance en metros para ESTE switch (ver TraversalBlock.world_switch_max_radius).
## NO_RADIUS usa tuning.max_radius, el default del proyecto.
func switch_world(origin: Vector3 = NO_ORIGIN, speed: float = NO_SPEED,
		max_radius: float = NO_RADIUS) -> void:
	current = World.opposite_world(current)
	switch_count += 1
	_scan_origin = _resolve_origin(origin)
	_scan_start = World.now()
	_scan_speed = speed if speed > 0.0 else tuning.speed
	_scan_max_radius = max_radius if max_radius > 0.0 else tuning.max_radius
	world_changed.emit(current)
	if _scan_origin != NO_ORIGIN:
		scan_started.emit(current, _scan_origin, _scan_speed, _scan_max_radius)

## Segundos que le faltan a la onda del switch en curso para llegar a `point`. 0 = ya pasó por ahí
## (o no hay onda): quien pregunte se voltea ya. Es lo que escalona la aparición de las cosas.
func scan_delay_for(point: Vector3) -> float:
	if _scan_origin == NO_ORIGIN or _scan_speed <= 0.0:
		return 0.0
	# El clamp a _scan_max_radius evita que una esquina lejanísima del mapa tarde una eternidad en
	# existir: pasado ese radio, todo lo que queda se voltea junto con el frente.
	var distance := minf(_scan_origin.distance_to(point), _scan_max_radius)
	var eta := distance / _scan_speed
	return maxf(eta - (World.now() - _scan_start), 0.0)

## Velocidad de la onda actualmente en curso. Los objetos grandes la usan para
## esperar hasta que el burn haya cruzado por completo su volumen antes de
## sustituirse por la silueta del otro mundo.
func scan_speed() -> float:
	return _scan_speed if _scan_speed > 0.0 else tuning.speed

func _resolve_origin(origin: Vector3) -> Vector3:
	if origin != NO_ORIGIN:
		return origin
	var player := get_tree().get_first_node_in_group("player") as Node3D
	return player.global_position if player != null else NO_ORIGIN
