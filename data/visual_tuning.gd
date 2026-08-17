class_name VisualTuning extends Resource
## Tuning general de los colores de PRESENTACION del proyecto: los que no salen de la afiliacion de
## mundo ni de un arma. Instancia editable: data/visual_tuning.tres, leida desde World.visual_tuning.
##
## No se pisa con WorldColorsTuning: ese es solo vivo/muerto y deja los colores de FEATURE
## (launch, dash, meter, maldicion) explicitamente afuera. Este es el lugar donde entran esos.

@export_group("Colores")
## El azul del meter. Hoy lo pinta el relleno de las barras del HUD; es el color que dice
## "recurso de combate" en pantalla.
@export var meter := Color("1ad9ff")
