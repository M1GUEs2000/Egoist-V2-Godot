class_name WorldScanTuning extends Resource
## Tuning del scan de cambio de mundo: la onda que sale del trigger al voltear el mundo y va
## revelando las cosas del mundo destino a su paso. Instancia editable: data/world_scan_tuning.tres.
##
## La onda hace DOS cosas y las dos usan estos numeros:
##  - Gameplay/visibilidad: cada WorldMembership se voltea cuando el frente lo alcanza
##    (delay = distancia / speed, ver WorldManager.scan_delay_for).
##  - Visual: el filo encendido que visual/world_burn.gdshader quema sobre la geometria al paso del
##    frente, con el radio que publica WorldScan.
## El COLOR no se tunea aca: siempre es el del mundo DESTINO (World.world_emission), como manda
## la convencion de colores de mundo. La FORMA del filo (ancho, erosion, calor) se tunea en el
## material de cada pieza, no aca: son uniforms de world_burn.gdshader.

@export_group("Onda")
## Velocidad del frente en metros por segundo, usada cuando quien dispara el switch no pasa su
## propia velocidad (ver TraversalBlock.world_switch_speed, que sí la pasa por bloque). Baja = el
## mundo se revela lento y se lee el barrido; alta = casi instantaneo. 0 = sin onda (switch
## instantaneo en todo el mapa, como antes).
@export_range(0.0, 200.0, 0.5) var speed := 60.0
## Radio maximo en metros. Mas alla de esto la onda se apaga y lo que quede se voltea sin esperar:
## evita que una esquina lejana del mapa tarde 10 segundos en existir.
@export_range(1.0, 200.0, 1.0) var max_radius := 45.0
