@tool
class_name SombraFalsaArbolesTuning extends Resource
## Knobs de la sombra falsa de los arboles (SombraFalsaArboles, visual/arboles_hojas/).

## Que tan oscura es la mancha en el centro de la copa (0 = apagada, 1 = como sombra real llena).
@export_range(0.0, 1.0, 0.01) var fuerza := 0.7:
	set(v):
		fuerza = v
		emit_changed()
## Metros que tarda en aparecer, terminando en el shadow_distance del bosque (donde se apaga la real).
@export_range(0.0, 60.0, 0.5, "suffix:m") var transicion := 12.0:
	set(v):
		transicion = v
		emit_changed()
## Multiplica el radio de copa medido de la malla de hojas.
@export_range(0.2, 2.0, 0.01) var escala_radio := 0.85:
	set(v):
		escala_radio = v
		emit_changed()
## Parte del radio que queda llena (0..1); el resto se difumina hacia el borde.
@export_range(0.0, 1.0, 0.01) var nucleo := 0.45:
	set(v):
		nucleo = v
		emit_changed()
## Metros por pixel del mapa horneado.
@export_range(0.1, 4.0, 0.05, "suffix:m") var metros_por_pixel := 0.5:
	set(v):
		metros_por_pixel = v
		emit_changed()
## Nombre (o parte) de las mallas que cuentan como copa.
@export var filtro_malla := "Hojas":
	set(v):
		filtro_malla = v
		emit_changed()
