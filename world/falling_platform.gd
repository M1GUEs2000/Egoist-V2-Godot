@tool
class_name FallingPlatform
extends Platform
## `Platform` con la caída ya encendida: el suelo que se cae bajo los pies después de temblar. Todo
## su comportamiento vive en `Platform` — esto es solo el preset.
##
## Además del toggle, apaga las dos capas de "encendida" (el chorro de partículas y el latido de la
## mesh): la caediza no habla del vocabulario del dash, habla del de la maldición, y su única voz es
## el aviso amarillo del temblor. Prenderlas es una decisión por instancia, no el default.
##
## Existe para que las instancias ya colocadas en los niveles sigan haciendo lo mismo sin tocarlas.
## Para una caediza que además viaje o gire, prendé `enable_move` / `enable_spin` acá mismo o usá
## `platform.tscn` directamente.

func _init() -> void:
	enable_fall = true
	emits_particles = false
	glow_min_energy = 0.0
	glow_max_energy = 0.0
