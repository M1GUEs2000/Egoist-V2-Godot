class_name SwordTrail extends RibbonTrail
## Especializacion semantica de RibbonTrail para la hoja. WeaponBase controla emit()/stop() con la
## ventana de dano; los dos markers viven sobre BladeMesh y por eso siguen el hueso hand_r.
##
## Tambien prende y apaga el blur y las rayas del swing (`swing_fx`, ver SwordSwingFx): salen con la
## misma ventana que la cinta. La cinta puede ocultarse (`SwordTrailTuning.ribbon_visible`) sin dejar
## de muestrear: de sus muestras salen la direccion del barrido y el punto de contacto de los golpes.

@export var swing_fx: NodePath

var _swing_fx: SwordSwingFx

func _ready() -> void:
	super._ready()
	_swing_fx = get_node_or_null(swing_fx) as SwordSwingFx
	var sword_tuning := tuning as SwordTrailTuning
	# Por capas y no por `visible`: WeaponBase._begin_swing_slash reescribe `visible` en cada swing
	# (la slash card la reemplaza). Sin capas ninguna camara la dibuja, y la cinta sigue muestreando.
	if sword_tuning != null and not sword_tuning.ribbon_visible:
		layers = 0

func emit() -> void:
	super.emit()
	if _swing_fx != null:
		_swing_fx.emit()

func stop() -> void:
	super.stop()
	if _swing_fx != null:
		_swing_fx.stop()

## La hoja del golpe que sale (false = verde de X, true = rosa de Y) para el blur y las rayas.
func set_heavy(heavy: bool) -> void:
	if _swing_fx != null:
		_swing_fx.set_heavy(heavy)

## Pinta el filo segun si el golpe que sale pago barra. Lo llama WeaponBase al abrir la ventana,
## justo antes de emit(), asi el color queda puesto antes de la primera muestra y no hay un frame
## con el color del golpe anterior.
##
## Los dos colores viven en el tuning y no en WeaponBase: el arma sabe si se pago, no de que color
## se pinta eso.
func set_meter(paid: bool) -> void:
	if tuning == null:
		return
	if not paid:
		set_tint(tuning.tint)
		return
	var sword_tuning := tuning as SwordTrailTuning
	set_tint(sword_tuning.meter_tint if sword_tuning != null else tuning.tint)
