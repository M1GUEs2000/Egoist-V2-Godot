@tool
class_name MovingPlatform
extends Platform
## `Platform` con el viaje ya encendido: la plataforma que recorre una línea entre su origen y
## `direction` * `distance`. Todo su comportamiento vive en `Platform` — esto es solo el preset.
##
## Existe para que las instancias ya colocadas en los niveles sigan haciendo lo mismo sin tocarlas, y
## como atajo cuando lo único que se quiere es una plataforma que va y viene. Para una que además
## gire o se caiga, prendé `enable_spin` / `enable_fall` acá mismo o usá `platform.tscn` directamente.

func _init() -> void:
	enable_move = true
