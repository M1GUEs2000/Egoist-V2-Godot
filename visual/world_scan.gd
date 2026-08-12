class_name WorldScan extends Node3D
## Driver de la onda del cambio de mundo: publica en globals de shader dónde nació el frente y qué
## radio tiene ahora mismo, para que visual/world_burn.gdshader queme la geometría a su paso.
##
## No dibuja nada por sí mismo. Tuvo una cáscara esférica de trama de polígonos con filo fresnel
## (world_scan.gdshader) y una OmniLight que viajaba con el frente; las dos se sacaron para que el
## único efecto del switch sea el filo encendido del burn sobre la propia geometría. Ver el nodo
## World Switch de la bóveda.
##
## Quién se voltea y cuándo lo decide WorldManager.scan_delay_for() con los mismos números
## (data/world_scan_tuning.tres), así que el quemado y la aparición de las cosas van siempre
## juntos: lo que la onda toca, aparece.
##
## Se pone una sola vez por escena (un Node3D con este script).

## Radio en reposo, en metros. Con la onda apagada todo el mapa queda "adentro" del frente, así
## que visual/world_burn.gdshader dibuja cada pieza según su afiliación y sin filo encendido.
## Es un número absurdo a propósito: no hay escena que lo alcance.
const SETTLED_RADIUS := 1.0e9

var _tuning: WorldScanTuning
var _elapsed := 0.0
## Velocidad del frente de ESTA onda (ver WorldManager.switch_world / scan_started); cada switch
## puede traer la suya, ya no es siempre _tuning.speed.
var _speed := 0.0
## Alcance de ESTA onda, en metros (ver WorldManager.switch_world / scan_started); cada switch
## puede traer el suyo, ya no es siempre _tuning.max_radius.
var _max_radius := 0.0

func _ready() -> void:
	_tuning = WorldManager.tuning
	_settle()
	WorldManager.scan_started.connect(_on_scan_started)
	WorldManager.world_changed.connect(_on_world_changed)
	_on_world_changed(WorldManager.current)

## Los globals se setean desde acá y no desde WorldManager porque son parte del VISUAL de la onda:
## una escena sin WorldScan los deja en su default (radio en reposo) y todo se dibuja por
## afiliación, sin barrido, como antes.
func _on_world_changed(world: World.Kind) -> void:
	RenderingServer.global_shader_parameter_set(&"burn_world", int(world))
	RenderingServer.global_shader_parameter_set(&"burn_color", World.world_emission(world))
	if _tuning.speed <= 0.0:
		_set_burn_radius(SETTLED_RADIUS)  # sin onda el switch cae de golpe, no hay filo que mostrar

func _set_burn_radius(radius: float) -> void:
	RenderingServer.global_shader_parameter_set(&"burn_radius", radius)

func _on_scan_started(_world: World.Kind, origin: Vector3, speed: float, max_radius: float) -> void:
	if speed <= 0.0:
		return  # sin onda: el mundo cambió de golpe, no hay nada que barrer
	_speed = speed
	_max_radius = max_radius
	global_position = origin
	RenderingServer.global_shader_parameter_set(&"burn_origin", origin)
	_set_burn_radius(0.0)
	_elapsed = 0.0
	set_process(true)

func _process(delta: float) -> void:
	_elapsed += delta
	var travel := _max_radius / _speed  # cuánto tarda el frente en llegar al final
	# El quemado deja de barrer apenas el frente toca max_radius: de ahí en más lo que quede se
	# voltea todo junto, igual que hace WorldManager.scan_delay_for con su propio clamp. Si esperara
	# más, la geometría lejana seguiría mostrando el mundo viejo con la colisión ya cambiada.
	if _elapsed > travel:
		_settle()
		return
	_set_burn_radius(minf(_speed * _elapsed, _max_radius))

func _settle() -> void:
	set_process(false)
	_set_burn_radius(SETTLED_RADIUS)
