class_name EcosystemTuning
extends Resource
## Los números del ecosistema vivo: qué tan lejos se realiza un enemigo, cuántos pueden estar
## vivos a la vez y cada cuánto piensa el mundo que no estás mirando.
##
## Los defaults no son gusto: salen de medir `stylized_scene_3` con 250 enemigos reales
## (física 120 ms/frame, proceso 25 ms, render irrelevante). Ver el nodo de la bóveda.

@export_group("El borde")
## Radio, en metros, dentro del cual un enemigo simulado se convierte en cuerpo real.
##
## La cámara es ortográfica y encuadra unos 38 x 23 m, así que 35 cubre la pantalla entera con
## margen: para cuando lo ves, hace rato que es un cuerpo de verdad.
@export var wake_radius := 35.0

## Radio al que un cuerpo real vuelve a ser registro. TIENE que ser mayor que `wake_radius`.
##
## La diferencia entre los dos es lo único que evita el parpadeo: con un solo radio, un enemigo
## parado justo en esa línea nace y muere cada pocos frames, y cada nacimiento cuesta dos
## esqueletos. El margen no es cosmético, es lo que hace estable al sistema.
@export var sleep_radius := 48.0

## Techo de cuerpos reales simultáneos, y tamaño del pool.
##
## Medido: 250 enemigos reales cuestan ~120 ms de física por frame, o sea ~0.48 ms cada uno. Con
## 16 el presupuesto de física queda en ~8 ms, que es lo que tolera un frame de 60. Si subís esto
## sin volver a medir, lo que se cae es el frame.
@export_range(1, 200) var max_awake := 16

@export_group("El tick del mundo")
## Cuántas veces por segundo piensa un enemigo SIMULADO. Uno por segundo es imperceptible: a 300
## metros nadie nota que su decisión llegó medio segundo tarde.
@export_range(0.05, 10.0, 0.05) var sim_hz := 1.0

## En cuántas tandas se reparte la población entre frames.
##
## Con 2000 registros a 1 Hz, correrlos todos en el mismo frame se ve como un tirón periódico;
## repartidos en 20 tandas son 100 por frame y no se nota. Es la misma idea que el presupuesto de
## celdas por frame de GridMapWorldBurn.
@export_range(1, 120) var sim_batches := 20

@export_group("Vida por perfil")
## Aguante de un agresivo. Es el que busca pelea, así que es el que más necesita sobrevivirla: si
## el cazador tuviera la vida del que huye, el ecosistema se quedaría sin cazadores en dos vueltas
## y el mundo se congelaría solo.
@export var health_aggressive := 140.0

## Aguante de un reactivo. No busca pelea pero la devuelve, así que vive entre los dos extremos.
@export var health_reactive := 100.0

## Aguante de un pasivo. Es la presa: el que baja el número del mundo cuando nadie mira.
@export var health_passive := 60.0

@export_group("La vida lejos")
## Velocidad de un enemigo simulado, en m/s. Más lento que el real a propósito: un cuerpo esquiva,
## trepa y se traba, y el registro va en línea recta. Si van a la misma velocidad, el mundo lejano
## se mueve más de lo que se movería de verdad.
@export var sim_speed := 1.4

## Metros a los que dos registros se consideran en contacto y resuelven una pelea.
@export var sim_fight_range := 2.5

## Daño por tick que se hacen dos registros enfrentados. No es el daño real del arma: es el ritmo
## al que queremos que el mundo se coma a sí mismo cuando nadie mira.
@export var sim_fight_damage := 6.0

## Radio en metros del vagabundeo: cuán lejos de donde está elige su próximo destino.
@export var sim_roam_radius := 18.0

@export_group("Depuración")
## Imprime en consola lo que pasa lejos: quién se despierta, quién se duerme, quién mata a quién.
## Es la única forma de ver el ecosistema antes de que tenga representación visual.
@export var log_events := false
