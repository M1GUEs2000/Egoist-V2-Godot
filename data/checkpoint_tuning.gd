class_name CheckpointTuning extends Resource
## Datos tuneables del checkpoint. La escena solo define el volumen y los puntos de referencia.

@export_group("VFX")
## Efecto one-shot que confirma que el checkpoint quedo activo.
@export var activate_vfx_scene: PackedScene
## Escala uniforme del estallido de activacion.
@export_range(0.1, 5.0, 0.05) var activate_vfx_scale := 1.35
## Azul oscuro del cuerpo exterior del estallido.
@export var activate_vfx_primary := Color(0.025, 0.09, 0.38, 1.0)
## Azul claro del nucleo: mantiene legible el aro sobre el greybox claro.
@export var activate_vfx_secondary := Color(0.16, 0.62, 1.0, 1.0)
## Intensidad HDR que habilita bloom sin perder la silueta en blend_mix.
@export_range(0.0, 10.0, 0.1) var activate_vfx_emission := 2.2
