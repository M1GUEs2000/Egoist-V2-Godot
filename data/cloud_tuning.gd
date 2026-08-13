class_name CloudTuning extends Resource
## Knobs de la sombra de nubes global. Los consume visual/cloud_shadows.gd, que los empuja a los
## `global uniform` que declara visual/pixel_art/shaders/clouds.gdshaderinc.
##
## Ninguno de estos valores es un uniform de material: viven en project.godot > [shader_globals]
## y los pisa el nodo en runtime. Tocar el .tres es la unica forma de tunearlos.

## Textura de ruido que define la forma de las nubes. Tiene que ser seamless.
@export var noise: Texture2D
## Tamano de las nubes en metros. Mas alto = nubes mas grandes y mas separadas.
@export_range(1.0, 400.0, 0.5) var scale := 40.0
## Altura mundial, en metros, a la que se simula la capa de nubes. Cuanto mas alta, mas se corre
## la sombra respecto del objeto que la proyecta cuando el sol esta bajo.
@export var world_y := 50.0
## Velocidad de desplazamiento. Negativo invierte el sentido.
@export_range(-0.2, 0.2, 0.001) var speed := -0.01
## Dureza del borde de la nube. 1.0 = degradado suave; alto = recorte duro.
@export_range(0.0, 10.0, 0.001) var contrast := 3.845
## Brillo general del patron: cuanta superficie queda al sol.
@export_range(-1.0, 1.0, 0.001) var threshold := 0.27
## Direccion XZ del viento de nubes.
@export var direction := Vector2(0.0, -1.0)
## Angulo, en grados, con el que se separan las dos muestras de ruido. Evita que el patron se
## repita: las dos nunca vuelven a alinearse en un ciclo corto.
@export_range(0.0, 45.0, 0.001) var diverge_angle := 20.0
## Luz minima bajo una nube. 0 = sombra negra, 1 = sin sombra (apaga el efecto).
@export_range(0.0, 1.0, 0.001) var shadow_min := 0.2

@export_group("Godrays")
## Cuanto reduce una nube la energia volumetrica del sol. 0 = no afecta godrays; 1 = sigue por
## completo la misma mascara que se proyecta sobre el suelo.
@export_range(0.0, 1.0, 0.05) var godray_shadow_strength := 1.0
## Cada cuantos segundos se consulta la nube sobre el jugador. No necesita correr cada frame:
## la sombra se mueve despacio y la energia se interpola suavemente entre muestras.
@export_range(0.05, 1.0, 0.05) var godray_sample_interval := 0.1
