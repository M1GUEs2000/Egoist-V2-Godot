@tool
class_name AnimePlantTuning extends Resource
## Receta de una planta. Geometria: boton Regenerar. Paleta: actualizacion inmediata.
## Los colores se editan en sRGB; sus defaults conservan los valores lineales de Blender.

@export_group("Silueta y copas")
## Copa ancha, copas separadas, conifera, arbusto o inclinado.
@export_enum("Copa ancha", "Copas separadas", "Conifera", "Arbusto", "Inclinado") var form: int = 0
## Altura de la geometria, en metros, sin contar el ajuste al terreno.
@export_range(0.15, 50.0) var height: float = 7.9
## Ancho de la geometria en X, en metros.
@export_range(0.15, 50.0) var width: float = 7.5
## Racimos de follaje; pueden superponerse y formar una sola silueta.
@export_range(1, 60) var crown_count: int = 17
## Volumen relativo de cada racimo.
@export_range(0.25, 2.5) var crown_size: float = 1.0
## Aplasta o alarga verticalmente cada copa.
@export_range(0.15, 1.8) var crown_flatness: float = 0.74
## Fraccion de altura donde comienza el follaje.
@export_range(0.12, 0.85) var crown_start: float = 0.59

@export_group("Tronco y ramas")
## Multiplicador del radio de tronco y ramas.
@export_range(0.15, 3.0) var trunk_width: float = 1.0
## Desplazamiento lateral de la parte alta.
@export_range(-2.0, 2.0) var lean: float = 0.15
## Amplitud de la curvatura del tronco.
@export_range(0.0, 1.5) var twist: float = 0.18

@export_group("Hojas")
## Hojas por racimo. La copa superior ancha usa 1.586 veces esta cantidad.
@export_range(20, 1200) var density: int = 290
## Semilargo de hoja antes de ajustar las dimensiones finales.
@export_range(0.04, 0.8) var leaf_size: float = 0.245
## Ancho relativo al semilargo.
@export_range(0.12, 1.2) var leaf_width: float = 0.56
## Puntiaguda: 2 triangulos; redondeada: 6; alargada: 4.
@export_enum("Puntiaguda", "Redondeada", "Alargada") var leaf_shape: int = 0
## Mezcla la normal de cada racimo con la normal de la copa completa.
@export_range(0.0, 1.0) var normal_blend: float = 0.3
## Variacion de luminosidad entre hojas.
@export_range(0.0, 0.4) var variation: float = 0.06
## Misma semilla y receta producen la misma geometria en Godot.
@export_range(0, 99999) var seed_value: int = 41

@export_group("Paleta - inmediata")
## Color inferior del follaje.
@export var leaf_bottom: Color = Color(0.075, 0.30, 0.05).linear_to_srgb():
	set(value):
		leaf_bottom = value
		emit_changed()
## Color superior del follaje.
@export var leaf_top: Color = Color(0.385, 0.68, 0.105).linear_to_srgb():
	set(value):
		leaf_top = value
		emit_changed()
## Tinte multiplicativo de la zona en sombra.
@export var shadow_color: Color = Color(0.19, 0.42, 0.32).linear_to_srgb():
	set(value):
		shadow_color = value
		emit_changed()
## Tinte multiplicativo de las zonas iluminadas.
@export var highlight_color: Color = Color(1.0, 1.0, 0.86).linear_to_srgb():
	set(value):
		highlight_color = value
		emit_changed()
## Centro de la rampa toon.
@export_range(0.05, 0.95) var light_threshold: float = 0.42:
	set(value):
		light_threshold = value
		emit_changed()
## Anchura de la transicion luz/sombra; cerca de cero produce bandas duras.
@export_range(0.005, 0.45) var light_softness: float = 0.27:
	set(value):
		light_softness = value
		emit_changed()
## Color en la base de tronco y raices.
@export var bark_bottom: Color = Color(0.24, 0.105, 0.048).linear_to_srgb():
	set(value):
		bark_bottom = value
		emit_changed()
## Color de la parte superior del tronco.
@export var bark_top: Color = Color(0.34, 0.19, 0.078).linear_to_srgb():
	set(value):
		bark_top = value
		emit_changed()

@export_group("Raices y suelo")
## Ajusta base y raices al suelo al colocar o mover la planta.
@export var follow_ground: bool = true
## Hundimiento de la base del tronco, en metros.
@export_range(0.0, 0.5) var ground_sink: float = 0.08
## Alcance vertical del sondeo por encima y debajo del origen.
@export_range(0.2, 50.0) var ground_probe: float = 8.0
## Cantidad de raices radiales.
@export_range(0, 16) var root_count: int = 6
## Largo de las raices en metros.
@export_range(0.1, 6.0) var root_length: float = 1.0
## Resolucion del seguimiento del suelo. Menor valor sigue mejor superficies curvas.
@export_range(0.05, 0.5) var root_step: float = 0.12
## Salto vertical maximo entre muestras; corta la raiz ante precipicios.
@export_range(0.05, 2.0) var root_max_step: float = 0.45

@export_group("Visibilidad")
## Distancia maxima en metros. Cero desactiva el corte.
@export_range(0.0, 600.0) var view_distance: float = 150.0
