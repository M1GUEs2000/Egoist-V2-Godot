@tool
## Una pared lógica: el tramo entre dos puntos de control del área.
##
## Es "lógica" y no geométrica a propósito. Con el perímetro curvo, un tramo se
## tesela en varios segmentos, pero sigue siendo UNA pared: un tipo, un material,
## una puerta. Si el tipo viviera por segmento, una puerta en una pared curva
## ocuparía un pedacito diminuto de la curva en vez del hueco que uno dibujó.
class_name WallData
extends Resource

enum Type {
	SOLID,    ## muro lleno
	DOOR,     ## hueco apoyado en el piso
	WINDOW,   ## hueco elevado (usa opening_sill)
	OPENING,  ## el tramo entero está ausente: un arco, el pase a otra área
}

@export var type: Type = Type.SOLID:
	set(value):
		type = value
		emit_changed()

## null = hereda el material del área.
@export var material: Material

## Posición del hueco a lo largo del tramo, 0..1 medido en LONGITUD DE ARCO.
## En una pared curva eso es lo que uno espera: 0.5 es la mitad del recorrido,
## no la mitad de la cuerda entre los dos puntos de control.
@export_range(0.0, 1.0) var opening_offset: float = 0.5:
	set(value):
		opening_offset = value
		emit_changed()

@export var opening_width: float = 1.2:
	set(value):
		opening_width = value
		emit_changed()

@export var opening_height: float = 2.1:
	set(value):
		opening_height = value
		emit_changed()

## Altura del borde inferior del hueco. 0 en una puerta, ~1.0 en una ventana.
@export var opening_sill: float = 0.0:
	set(value):
		opening_sill = value
		emit_changed()
