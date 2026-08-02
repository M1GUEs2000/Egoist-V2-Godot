class_name SwordTrail extends RibbonTrail
## Especializacion semantica de RibbonTrail para la hoja. WeaponBase controla emit()/stop() con la
## ventana de dano; los dos markers viven sobre BladeMesh y por eso siguen el hueso hand_r.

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
