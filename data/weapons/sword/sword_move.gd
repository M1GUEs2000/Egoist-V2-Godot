class_name SwordMove extends Resource
## Una variante elegible de un gesto de la Espada desde el menu de pausa (ver PauseMenu). La opcion
## "Actual" no es un SwordMove: es la secuencia de siempre del SwordTuning; estos son las demas.
## Solo cambia QUE secuencia corre el gesto: el coste de RT, los locks y el bono de dano siguen
## siendo del gesto (Sword), no de la variante.

## Nombre que muestra el menu de pausa.
@export var display_name := ""
## La secuencia que corre el gesto con esta variante elegida. null = cae a la "Actual".
@export var sequence: AttackSequence
