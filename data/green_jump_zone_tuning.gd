class_name GreenJumpZoneTuning extends Resource
## Datos tuneables para GreenJumpZone (zona verde de impulso con wall jump).

@export_group("Salto Wall Jump")
## Potencia del impulso como porcentaje del wall jump pleno (100% = potencia máxima de wall jump del player).
## 120.0 = 120% de potencia.
@export_range(10.0, 300.0, 1.0, "suffix:%") var jump_power_percent := 120.0

## Ángulo de elevación de salida sobre el plano horizontal, en grados.
## 0 = rasante horizontal puro; 45 = diagonal equilibrada; 80 = casi vertical hacia arriba.
@export_range(0.0, 89.0, 1.0, "suffix:°") var jump_angle_deg := 45.0

## Tiempo mínimo en segundos antes de que la zona pueda volver a empujar al jugador.
## Evita disparos repetidos consecutivos mientras el cuerpo atraviesa el volumen.
@export_range(0.05, 2.0, 0.05, "suffix:s") var trigger_cooldown := 0.3

## Si al impulsarse se recargan los recursos aéreos del jugador (doble salto y airdash), igual que en una pared.
@export var restore_air_resources := true

@export_group("Visual Zona")
## Color base de la zona verde. Default usa el verde lima de traversal (#C1FE1A).
@export var zone_color := Color(0.75686276, 0.99607843, 0.101960786)

## Color de emisión HDR del volumen de la zona.
@export var zone_emission := Color(0.5764706, 0.75686276, 0.078431375)

## Opacidad del volumen semitransparente (0 = invisible, 1 = completamente opaco).
@export_range(0.05, 1.0, 0.05) var zone_alpha := 0.3

## Si el volumen verde se dibuja en el juego (true) o solo como guía en el editor (false).
@export var show_zone_in_game := true

@export_group("Flecha de Dirección")
## Si la flecha direccional se muestra dentro del editor.
@export var show_arrow_in_editor := true

## Si la flecha direccional se muestra en tiempo de ejecución en el juego.
@export var show_arrow_in_game := true

## Largo de la vara de la flecha en metros.
@export_range(0.2, 5.0, 0.1, "suffix:m") var arrow_shaft_length := 1.2

## Radio de la vara de la flecha en metros.
@export_range(0.01, 0.5, 0.01, "suffix:m") var arrow_shaft_radius := 0.06

## Largo de la punta (cono) de la flecha en metros.
@export_range(0.1, 2.0, 0.05, "suffix:m") var arrow_head_length := 0.45

## Radio de la base del cono de la flecha en metros.
@export_range(0.05, 1.0, 0.01, "suffix:m") var arrow_head_radius := 0.18

## Opacidad de la flecha direccional (0 = transparente, 1 = sólida).
@export_range(0.1, 1.0, 0.05) var arrow_alpha := 0.85
