@tool
class_name Platform
extends AnimatableBody3D
## Plataforma de greybox COMPONIBLE. Es la misma idea que `TraversalBlock`: una sola pieza a la que
## se le prenden por Inspector las capacidades que el nivel pida, en vez de una escena distinta por
## comportamiento. Una plataforma puede moverse, girar sobre su propio eje y caerse — las tres a la
## vez si hace falta.
##
## | Toggle | Qué le suma |
## |---|---|
## | `enable_move` | Viaja entre su origen y `direction` * `distance`, ida y vuelta. |
## | `enable_spin` | Gira sobre `spin_axis`, con los mismos seis knobs que el viaje. |
## | `enable_fall` | Se cae bajo los pies: tiembla `fall_delay` y se suelta. |
##
## Las tres se componen sobre la MISMA posición lógica: el viaje mueve el ancla y la caída es un
## desplome vertical sobre esa ancla, así que una plataforma que viaja y se cae vuelve al tramo que
## estaba haciendo en vez de teletransportarse al origen del recorrido.
##
## Encima de eso, tres capas que valen para cualquier combinación:
## - **Tamaño** (`size`): ancho, alto y fondo por instancia. La zona de pisada, la caja de emisión
##   de las partículas y el nacimiento del chorro salen del mesh, así que se ajustan solos.
## - **Activación por Brazo** (`needs_activation`): la plataforma nace quieta y la prende cualquier
##   `ArmInteractable` (ver obsidian/Gameplay/Brazo/brazo-interactuables), pegado a ella o externo.
##   Apagada no viaja, no gira y no se cae.
## - **Mundo** (`world`): la misma tabla que la pared de pinchos (ver `SpikeWall.WorldMode`).
##
## `MovingPlatform` y `FallingPlatform` son esta misma pieza con un preset encima; existen para que
## las instancias ya colocadas en los niveles no cambien de comportamiento.

## La plataforma se prendió o se apagó. Lo emite tanto el interactuable como `set_active`.
signal activation_changed(active: bool)
## La dispararon y empezó el temblor previo a la caída.
signal shake_started()
## Se soltó y empezó a caer.
signal fell()
## Volvió a su lugar y es suelo otra vez. Nunca se emite con `returns` apagado.
signal restored()

enum State {
	IDLE,      ## En su lugar, esperando el disparo.
	SHAKING,   ## Disparada: tiembla y cuenta hacia la caída.
	FALLING,   ## Cayendo; ya no es suelo confiable.
	GONE,      ## Fuera de juego. Con `returns` cuenta hacia el regreso; sin él, es definitivo.
}

enum Activation {
	TOUCH,   ## Se cae porque la pisaste. Es una trampa: existe por tu culpa.
	ALWAYS,  ## Se cae sola, la pises o no. Es un reloj: existe aunque mires de lejos.
}

## Los cuatro cuartos de giro. El valor de cada uno SON sus grados, así que el ángulo se usa tal cual
## sale del Inspector. No hay ángulos libres a propósito: una plataforma detenida en 37 grados no se
## lee como nada, y los cuartos son las poses que el jugador reconoce sin pensarlas.
enum SpinAngle {
	QUARTER = 90,          ## Cuarto de vuelta.
	HALF = 180,            ## Media vuelta: queda al revés de como empezó.
	THREE_QUARTERS = 270,  ## Tres cuartos.
	FULL = 360,            ## Vuelta entera: termina mirando a donde empezó.
}

## Las mismas cuatro opciones de mundo que la pared de pinchos (ver `SpikeWall.WorldMode`): que la
## plataforma y el hazard se configuren igual es parte de que el nivel se lea igual.
enum WorldMode { BOTH, LIVING, DEAD, TIMED }

@export_group("Comportamiento")
## Viaja entre su origen y el extremo que definen `direction` y `distance`. Grupo *Movimiento*.
@export var enable_move: bool = false:
	set(value):
		enable_move = value
		_refresh_editor_trajectory()
		update_configuration_warnings()

## Gira sobre su propio eje, sin desplazarse. Grupo *Giro*.
@export var enable_spin: bool = false:
	set(value):
		enable_spin = value
		if not enable_spin:
			_spin_rotation = 0.0
			_spin_progress = 0.0
		update_configuration_warnings()

## Se cae bajo los pies después de temblar. Grupos *Caida*, *Regreso*, *Temblor* y *Disparador*.
@export var enable_fall: bool = false:
	set(value):
		enable_fall = value
		update_configuration_warnings()

@export_group("Tamaño")
## Ancho (X), alto (Y) y fondo (Z) de la plataforma, en metros. Redimensiona la mesh y la colisión de
## esta instancia sin tocar la escena original.
##
## **Cada eje en 0 conserva el suyo**, así que el default `(0, 0, 0)` deja la plataforma tal como
## viene de su escena y permite cambiar solo el ancho sin decidir el resto. Todo lo que se deriva del
## cuerpo —la zona de pisada, la caja de emisión del chorro, dónde nace— se recalcula solo.
@export var size: Vector3 = Vector3.ZERO:
	set(value):
		size = Vector3(maxf(0.0, value.x), maxf(0.0, value.y), maxf(0.0, value.z))
		_apply_size()

@export_group("Movimiento")
## Segundos que tarda en cruzar el tramo entero, sea cual sea `distance`. El tuning se piensa en
## TIEMPO, no en velocidad: la velocidad sale sola de dividir el recorrido por esta duración, así que
## alargar la distancia no acelera la plataforma — la hace ir más rápido para llegar igual de tarde.
##
## Es la misma unidad que `spin_duration`, y por eso las dos capas se pueden sincronizar de un
## vistazo: cinco y cinco es una plataforma que cruza y da su vuelta a la vez.
##
## La duración vale sobre el recorrido REAL, con la escala del nodo incluida: una plataforma
## agrandada al doble recorre el doble de metros en los mismos segundos.
@export_range(0.05, 120.0, 0.05, "suffix:s") var trip_duration: float = 5.0:
	set(value):
		trip_duration = maxf(0.05, value)

## Segundos de espera al llegar a cada extremo de la trayectoria.
@export_range(0.0, 30.0, 0.05, "suffix:s") var pause_between_trips: float = 0.5

## Tramos que recorre antes de detenerse. **Cada tramo cuenta uno**, el de ida y el de vuelta por
## igual: en 1 la plataforma cruza y se queda en la otra punta, en 2 va y vuelve, en 3 va, vuelve y
## se va de nuevo. Un número impar la deja del otro lado; uno par, en su origen.
##
## Se ignora si `moves_forever` está activo.
@export_range(1, 100, 1, "or_greater") var trip_count: int = 1

## Si está activo, la plataforma repite indefinidamente el ciclo ida y vuelta.
@export var moves_forever: bool = true

## Eje local hacia el que viaja la plataforma. Su longitud no afecta la distancia.
@export var direction: Vector3 = Vector3.FORWARD:
	set(value):
		direction = value
		_refresh_editor_trajectory()

## Metros que recorre la plataforma desde el origen hasta el extremo.
@export_range(0.0, 500.0, 0.1, "suffix:m") var distance: float = 12.0:
	set(value):
		distance = maxf(0.0, value)
		_refresh_editor_trajectory()

@export_group("Giro")
## El giro se tunea con LOS MISMOS SEIS KNOBS que el viaje, en el mismo orden, y significan lo mismo:
## una vuelta es un tramo, y la plataforma la recorre a una velocidad, descansa al terminarla y
## repite tantas veces como se le diga. Lo único que cambia es la unidad — grados en vez de metros.
##
## | Viaje | Giro |
## |---|---|
## | `trip_duration` | `spin_duration` |
## | `pause_between_trips` | `spin_pause_between_turns` |
## | `trip_count` | `spin_turn_count` |
## | `moves_forever` | `spins_forever` |
## | `direction` | `spin_axis` |
## | `distance` | `spin_angle` |
##
## Las dos capas se tunean en SEGUNDOS, y esa es la gracia: se sincronizan mirando dos números. Con
## `trip_duration` y `spin_duration` en 5, la plataforma cruza su tramo y completa su vuelta en el
## mismo lapso, sin importar cuántos metros ni cuántos grados haya elegido cada uno.
##
## Con los defaults (vuelta entera, sin pausa, para siempre) es un tornamesa que no para: el giro
## continuo de toda la vida. Los knobs están para lo otro — el cuarto de vuelta que espera, la media
## vuelta que se hace dos veces y se queda quieta.

## Segundos que tarda en completar UNA vuelta, sea de 90 o de 360 grados. Igual que en el viaje, lo
## que se escribe es tiempo y la velocidad angular sale sola: cambiar `spin_angle` no cambia cuánto
## dura el gesto, cambia cuánto gira en esos mismos segundos.
@export_range(0.05, 120.0, 0.05, "suffix:s") var spin_duration: float = 5.0:
	set(value):
		spin_duration = maxf(0.05, value)

## Segundos de espera al completar cada vuelta. En 0 (default) el giro no se corta nunca y la
## plataforma es un tornamesa continuo; subirlo la convierte en un reloj que se detiene y arranca,
## y esa pausa es la ventana para subirse o bajarse.
@export_range(0.0, 30.0, 0.05, "suffix:s") var spin_pause_between_turns: float = 0.0

## Vueltas que da antes de detenerse. **Cada vuelta cuenta una**, igual que los tramos del viaje: en
## 1 gira una vez y se queda ahí, y con `spin_returns` hace falta 2 para que gire y desgire.
##
## Se ignora si `spins_forever` está activo.
@export_range(1, 100, 1, "or_greater") var spin_turn_count: int = 1

## Si está activo, la plataforma repite indefinidamente su vuelta.
@export var spins_forever: bool = true

## Eje LOCAL sobre el que gira, medido desde la orientación con la que la plataforma nació. Su
## longitud no importa. `(0, 1, 0)` es el tornamesa horizontal; `(1, 0, 0)` la vuelca como una rueda.
@export var spin_axis: Vector3 = Vector3.UP:
	set(value):
		spin_axis = value
		update_configuration_warnings()

## Cuánto gira en cada vuelta: el tramo de giro, lo mismo que `distance` es el tramo de viaje. Son
## los cuatro cuartos de giro y nada más — un ángulo arbitrario deja la plataforma detenida en una
## diagonal que no se lee, y los cuartos son las poses que el jugador reconoce de un vistazo.
##
## En 360 (default) cada tramo es una vuelta entera y, sin pausa, el giro no se nota cortado. Los
## más chicos son el gesto que se lee de lejos: un cuarto de vuelta, la espera, y otro cuarto.
@export var spin_angle: SpinAngle = SpinAngle.FULL

## Invierte el sentido del giro. La duración nunca es negativa, así que hacia qué lado gira es un
## interruptor aparte y no el signo de un número.
@export var spin_reversed: bool = false

## Al terminar la vuelta la deshace en sentido contrario, como el viaje que vuelve por donde vino.
## Apagado (default) sigue siempre para el mismo lado: el tornamesa. Encendido es un vaivén — con
## `spin_angle` chico, la plataforma que bascula. Un ciclo es ida MÁS vuelta, igual que en el viaje.
@export var spin_returns: bool = false

## El jugador parado encima hereda la velocidad tangencial del giro al saltar, igual que hereda la
## del viaje. Apagado, saltar desde una giratoria sale recto: el giro es solo decorado que se pisa.
@export var spin_carries_rider: bool = true

@export_group("Caida")
## Qué suelta la plataforma. `TOUCH` (default) espera a que el jugador la pise: la trampa que
## disparás vos. `ALWAYS` la cae sola apenas está en su lugar, sin que nadie la toque — con `returns`
## eso la convierte en un ciclo que late solo, y el jugador tiene que leer el ritmo desde lejos y
## cruzar cuando toca.
@export var activation: Activation = Activation.TOUCH

## Segundos entre que la disparan y que se cae: con `TOUCH`, cuánto tarda en soltarse desde que la
## pisás. Tiembla durante toda esa espera, así que es la ventana de reacción del jugador — en 0 se
## suelta en el mismo frame y no hay aviso que leer.
@export_range(0.0, 10.0, 0.05, "suffix:s") var fall_delay: float = 0.7

## Aceleración de la caída, en m/s². Independiente de la gravedad del jugador a propósito: una
## plataforma que cae más lento que él se le escapa hacia arriba y se puede seguir pisando un rato.
@export_range(0.1, 100.0, 0.1, "suffix:m/s2") var fall_gravity: float = 24.0

## Metros que cae por debajo de su lugar antes de desaparecer. No es solo cuánto se ve caer: mientras
## cae sigue siendo un cuerpo sólido, así que también es cuánto estorba abajo.
@export_range(0.5, 200.0, 0.5, "suffix:m") var fall_depth: float = 18.0

@export_group("Regreso")
## Encendido la plataforma vuelve sola a su lugar y el circuito se puede reintentar. Apagado se cae
## una sola vez y no vuelve nunca: el camino que se gasta al usarlo.
@export var returns: bool = true

## Segundos entre que desaparece y que vuelve a estar en su lugar. Se ignora con `returns` apagado.
@export_range(0.0, 60.0, 0.05, "suffix:s") var return_delay: float = 2.5

## Segundos que dura el destello con el que reaparece: vuelve encendida en `warning_color` y se
## apaga. Es un aviso de "estoy de vuelta, ya se puede pisar", no una ventana — desde el primer
## frame del destello ya es suelo sólido.
@export_range(0.0, 3.0, 0.01, "suffix:s") var return_fade: float = 0.35

@export_group("Temblor")
## Metros que se desplaza la mesh en el pico del temblor. Es amplitud visual pura — la colisión no se
## mueve, así que subirlo no empuja al jugador.
@export_range(0.0, 1.0, 0.005, "suffix:m") var shake_amplitude: float = 0.09

## Sacudidas por segundo. Alto se lee como vibración eléctrica; bajo, como algo pesado que cede.
@export_range(0.5, 60.0, 0.5, "suffix:/s") var shake_frequency: float = 14.0

## Con qué fracción de la amplitud arranca el temblor. Menos de 1 hace que crezca durante la espera,
## y ese crecimiento es lo que avisa cuánto falta para que se suelte.
@export_range(0.0, 1.0, 0.05) var shake_ramp_start: float = 0.25

@export_group("Disparador")
## Metros que sobresale la zona de pisada por encima de la cara superior. Cubre el margen del snap al
## suelo del jugador: muy chica y correr rápido por encima puede no dispararla.
@export_range(0.05, 3.0, 0.05, "suffix:m") var trigger_height: float = 0.6:
	set(value):
		trigger_height = maxf(0.05, value)
		_apply_trigger_area()

@export_group("Activacion")
## Apagado (default) la plataforma hace lo suyo desde el primer frame. Encendido queda quieta hasta
## que el Brazo use su interruptor: es el interruptor del nivel. Apagada no viaja, no gira y no se
## cae — la activación gobierna todas sus capacidades por igual.
##
## No hace falta prenderlo si ya elegiste un interruptor: con `has_self_activation` o con un
## `activator` asignado la plataforma espera igual. Configurar un interruptor ES pedir activación.
@export var needs_activation: bool = false:
	set(value):
		needs_activation = value
		_refresh_self_activator()
		update_configuration_warnings()

## Encendido usa el interactuable PEGADO a la plataforma —el primer ArmInteractable hijo de la
## escena, que viaja con ella— y se ignora `activator`. Apagado ese hijo se esconde y deja de existir
## para el Brazo, y quien la prende es el `activator` externo que elijas.
##
## Es la diferencia entre un interruptor que te llevás puesto y uno que quedó en la otra punta del
## nivel: la plataforma soporta las dos, pero solo una a la vez.
@export var has_self_activation: bool = false:
	set(value):
		has_self_activation = value
		_refresh_self_activator()
		update_configuration_warnings()

## Interactuable EXTERNO del Brazo que la prende: un ArmGrabPoint, el bloque fucsia genérico, lo que
## sea. Solo se escucha su señal `interacted`, así que sirve cualquier ArmInteractable de la escena.
## Se ignora mientras `has_self_activation` esté encendido.
@export var activator: ArmInteractable:
	set(value):
		activator = value
		update_configuration_warnings()

## Cada uso del interactuable alterna prendido/apagado. Apagado, el primer tap la prende y ya no hay
## forma de frenarla: es la palanca de un solo sentido.
@export var interaction_toggles: bool = true

## Estado con el que nace cuando `needs_activation` está activo. Apagado = espera el primer tap.
@export var starts_active: bool = false

## Segundos entre prenderse y empezar a hacer lo suyo. La plataforma ya está encendida durante esa
## espera —brilla y echa partículas—, pero el cuerpo está congelado ENTERO: no viaja, no gira y no
## se cae. Es el respiro que deja ver que el tap hizo efecto antes de que pase nada.
##
## Corre también cuando la plataforma nace prendida por `starts_active`: arrancar la escena ya
## encendida es una activación igual, solo que ocurrida antes del primer frame.
@export_range(0.0, 30.0, 0.05, "suffix:s") var time_till_start: float = 1.0

## Al prenderse, la cámara GIRA en torno al jugador hasta apuntar a la plataforma y vuelve sola (ver
## `CameraRig.focus_on_node`). No viaja hasta acá: orbita al jugador, que nunca sale del cuadro.
## Es lo que hace legible un interruptor lejano: prendés algo que no tenés en pantalla y lo ves.
@export var camera_focus_on_activate: bool = false

## Segundos que tarda la cámara en completar el giro, esté la plataforma donde esté. Es tiempo y no
## velocidad angular: girar media vuelta dura lo mismo que corregir unos pocos grados.
@export_range(0.1, 10.0, 0.05, "suffix:s") var camera_focus_travel: float = 2.0

@export_group("Señal al activar")
## Muestra una flecha temporal sobre el jugador que apunta a esta plataforma al prenderse.
@export var show_activation_pointer := true
## Segundos que la flecha permanece visible. No afecta la espera ni el movimiento de la plataforma.
@export_range(0.1, 10.0, 0.05, "suffix:s") var activation_pointer_duration := 2.5

@export_group("Mundo")
## En que mundo existe la plataforma. Ambos no se quema ni cambia de colision. Intermitente alterna
## entre vivo y muerto sola, sin tocar el mundo de nadie: cada vuelta se barre con su propia onda de
## world burn. Misma tabla que la pared de pinchos (ver `SpikeWall.world`).
@export_enum("Ambos", "Vivo", "Muerto", "Intermitente") var world: int = 0

## Solo Intermitente: en que mundo arranca. Desde ahi alterna sola.
@export_enum("Vivo", "Muerto") var blink_start_world: int = 0

## Solo Intermitente: segundos que pasa en cada mundo. Es un unico intervalo, parejo en los dos
## lados — la plataforma esta presente tanto tiempo como ausente.
@export_range(0.1, 30.0, 0.05, "suffix:s") var blink_interval: float = 3.0

## Solo Intermitente: velocidad del frente de SU onda de burn, en m/s. Mas alto = aparece de golpe;
## mas bajo = el fuego la cruza despacio y se ve venir.
@export_range(0.5, 80.0, 0.5, "suffix:m/s") var blink_burn_speed: float = 12.0

@export_group("Presentacion")
## Color de ENCENDIDA: lo hablan las partículas y el brillo de la mesh. El default es el verde de
## TRAVERSAL (`World.COLOR_TRAVERSAL_DASH`), el mismo que el dash, el bloque verde y la estela del
## sprint: la plataforma prendida pertenece a ese vocabulario. No se hardcodea el tono acá — sale de
## World, como toda pieza de la convención.
@export var particle_color: Color = World.COLOR_TRAVERSAL_DASH:
	set(value):
		particle_color = value
		_apply_particle_look()
		_apply_look()

## Valle y cresta del LATIDO de la mesh prendida. El brillo no se queda quieto: va y viene entre los
## dos, que es lo que hace que la plataforma se lea viva y no simplemente iluminada. Los dos en el
## mismo valor = brillo constante. Apagada la emisión siempre es 0, sin importar el mínimo.
@export_range(0.0, 16.0, 0.1) var glow_min_energy: float = 0.8:
	set(value):
		glow_min_energy = maxf(0.0, value)
		_apply_look()

@export_range(0.0, 16.0, 0.1) var glow_max_energy: float = 3.5:
	set(value):
		glow_max_energy = maxf(0.0, value)
		_apply_look()

## Latidos por segundo. Es el mismo reloj que el borde del cuerpo fuera de mundo
## (`WorldMembership.other_world_pulse_speed`): una senoide, no un parpadeo.
@export_range(0.05, 8.0, 0.05, "suffix:/s") var glow_pulse_speed: float = 0.8

## Segundos del fundido entre apagada y prendida. Es lo que convierte el encendido en un gesto que
## se ve; en 0 la mesh cambia de golpe.
@export_range(0.0, 3.0, 0.01, "suffix:s") var glow_fade_duration: float = 0.35

## Color del aviso de caída: la emisión de la mesh sube hacia este tono mientras tiembla, y es con el
## que vuelve al reaparecer. El default es el amarillo de MALDICIÓN (`World.COLOR_TRAVERSAL_CURSE`),
## el vocabulario de lo que castiga si te quedás — la plataforma que se cae pertenece a esa familia,
## no a la del dash. Mientras hay aviso, este color PISA al de encendida: la caída es la urgencia.
@export var warning_color: Color = World.COLOR_TRAVERSAL_CURSE:
	set(value):
		warning_color = value
		_apply_look()

## Emisión de la mesh en el pico del temblor. En 0 la plataforma tiembla en silencio visual.
@export_range(0.0, 16.0, 0.1) var warning_energy: float = 3.0:
	set(value):
		warning_energy = maxf(0.0, value)
		_apply_look()

@export_group("Particulas")
## Chorro de partículas hacia arriba mientras la plataforma está encendida. En el editor emite
## siempre, para poder tunearlo viéndolo sin entrar a jugar.
@export var emits_particles: bool = true:
	set(value):
		emits_particles = value
		_apply_particle_look()

## Cuántas motas vivas a la vez.
@export_range(1, 512, 1) var particle_amount: int = 48:
	set(value):
		particle_amount = maxi(1, value)
		_apply_particle_look()

## Segundos que vive cada mota: cuánto sube antes de apagarse.
@export_range(0.1, 8.0, 0.05, "suffix:s") var particle_lifetime: float = 1.1:
	set(value):
		particle_lifetime = maxf(0.1, value)
		_apply_particle_look()

## Velocidad de subida de las motas, en metros por segundo.
@export_range(0.1, 30.0, 0.1, "suffix:m/s") var particle_speed: float = 3.5:
	set(value):
		particle_speed = maxf(0.1, value)
		_apply_particle_look()

## Largo de cada mota, en metros. El ancho sale de acá también, en proporción fija.
@export_range(0.02, 3.0, 0.01, "suffix:m") var particle_size: float = 0.32:
	set(value):
		particle_size = maxf(0.02, value)
		_apply_particle_look()

@export_group("Editor")
## Muestra la línea de trayectoria y los dos marcadores cuando la escena no está ejecutándose.
@export var show_trajectory: bool = true:
	set(value):
		show_trajectory = value
		_refresh_editor_trajectory()

const ACTIVATION_POINTER_SCRIPT := preload("res://visual/activation_pointer.gd")

## Ancla del recorrido: dónde nació la plataforma y a dónde vuelve el tramo de ida y vuelta.
var _origin: Vector3
## Orientación con la que nació. El recorrido y el eje de giro se miden contra ESTA base y no contra
## la actual: si no, una plataforma que gira arrastraría su propia trayectoria consigo.
var _rest_basis: Basis
## Posición que dicta el viaje, sin la caída. La posición real es esta menos `_fall_offset` en Y, y
## por eso una plataforma que viaja Y se cae vuelve al tramo que estaba haciendo.
var _carrier_position: Vector3
var _heading_to_end := true
var _completed_trips := 0
var _pause_remaining := 0.0
## El respiro de `time_till_start`: congela viaje y giro sin apagar el brillo ni las partículas.
var _start_delay := 0.0
var _active := true
## Rotación acumulada que se le aplica a la basis de nacimiento, en radianes.
var _spin_rotation := 0.0
## Grados ya recorridos de la vuelta en curso. Es al giro lo que el avance del tramo es al viaje.
var _spin_progress := 0.0
var _spin_heading_forward := true
var _spin_completed_turns := 0
var _spin_pause_remaining := 0.0

var _fall_state: State = State.IDLE
var _fall_time := 0.0
var _fall_speed := 0.0
## Metros que la plataforma está hundida por debajo de su posición de viaje.
var _fall_offset := 0.0

## Interruptor pegado a la plataforma, cacheado (ver `_self_activator`).
var _self_switch: ArmInteractable

var _trajectory_mesh: MeshInstance3D
var _particles: GPUParticles3D
var _trigger_area: Area3D
var _trigger_shape: CollisionShape3D
var _mesh_node: MeshInstance3D
var _mesh_rest: Vector3
## Materiales de world burn de la mesh, uno por superficie: son propios de esta instancia (dos
## plataformas comparten el material de la escena, encender una encendería las dos) y además son
## los que la onda del switch barre. El brillo de encendida y el aviso van por su `extra_emission`.
var _burn_materials: Array[ShaderMaterial] = []
## Afiliación de mundo de la plataforma. Es opcional: sin el nodo hijo la plataforma existe siempre.
var _membership: WorldMembership
## Cuán encendida está la mesh (0 apagada, 1 prendida). Es SOLO el fundido de la activación: el
## latido va aparte y se multiplica por esto, así que prenderse es un fundido y no un salto.
var _glow_blend := 0.0
## Cuánto queda del destello de reaparición (1 recién vuelta, 0 apagado).
var _return_flash := 0.0
## Cuán encendido está el aviso de caída (0 apagado, 1 pico del temblor).
var _warning_blend := 0.0

func _ready() -> void:
	add_to_group("platform")
	collision_layer = World.LAYER_WORLD
	sync_to_physics = true
	_origin = global_position
	_rest_basis = global_basis
	_carrier_position = _origin
	_active = not _uses_activation() or starts_active
	# `starts_active` es una activación como cualquier otra, solo que ocurrida antes del primer
	# frame: también le corresponde su respiro. Sin esto la plataforma que nace prendida arranca de
	# golpe y `time_till_start` no significa nada.
	if _active and _uses_activation():
		_start_delay = time_till_start
	_mesh_node = get_node_or_null("Mesh") as MeshInstance3D
	if _mesh_node != null:
		_mesh_rest = _mesh_node.position
	_apply_size()
	_ensure_trajectory_mesh()
	_refresh_editor_trajectory()
	_apply_particle_look()
	_ensure_trigger_area()
	_apply_trigger_area()
	_refresh_self_activator()
	if Engine.is_editor_hint():
		return
	# El vestido de burn se arma solo en juego: en el editor habría que pisarle los materiales a la
	# instancia, y eso ensucia la escena guardada. El preview del editor son las partículas.
	_setup_world_burn()
	_glow_blend = 1.0 if _active else 0.0
	_apply_look()
	if enable_fall and is_instance_valid(_trigger_area):
		_trigger_area.body_entered.connect(_on_body_entered)
	var switch := resolved_activator()
	if _uses_activation() and switch != null:
		switch.interacted.connect(_on_activator_interacted)

## El mismo botón de respawn de depuración que el Player (no consume el evento: los dos lo reciben).
func _unhandled_input(event: InputEvent) -> void:
	if not Engine.is_editor_hint() and event.is_action_pressed("return_to_spawn"):
		reset_to_start()

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _burn_materials.is_empty():
		return
	var dirty := false
	if _return_flash > 0.0:
		_return_flash = 0.0 if return_fade <= 0.0 else maxf(0.0, _return_flash - delta / return_fade)
		dirty = true
	var goal := 1.0 if _active else 0.0
	if not is_equal_approx(_glow_blend, goal):
		if glow_fade_duration <= 0.0:
			_glow_blend = goal
		else:
			_glow_blend = move_toward(_glow_blend, goal, delta / glow_fade_duration)
		dirty = true
	elif _glow_blend > 0.0:
		dirty = true  # prendida: el latido se anima solo
	if dirty:
		_apply_look()

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not (enable_move or enable_spin or enable_fall):
		return
	if _start_delay > 0.0:
		# El respiro del tap congela el cuerpo entero, no solo el viaje: la plataforma ya está
		# encendida (brilla y echa partículas) pero todavía no hace nada.
		_start_delay = maxf(0.0, _start_delay - delta)
		return
	if enable_fall:
		_tick_fall_machine(delta)
	if _can_travel():
		if enable_move:
			_tick_move(delta)
		if enable_spin:
			_tick_spin(delta)
	_apply_body_transform()

## Velocidad lineal del VIAJE para que quien salta desde la plataforma herede su inercia. No incluye
## el giro: para eso está `velocity_at`, que necesita saber dónde está parado el pasajero.
func travel_velocity() -> Vector3:
	if Engine.is_editor_hint() or not _is_travelling():
		return Vector3.ZERO
	if _pause_remaining > 0.0 or _start_delay > 0.0:
		return Vector3.ZERO
	var target := _end_position() if _heading_to_end else _origin
	var travel := target - _carrier_position
	return travel.normalized() * _travel_speed() if travel.length_squared() > 0.000001 else Vector3.ZERO

## Velocidad que siente algo apoyado en `point`: el viaje más la componente tangencial del giro. Un
## tornamesa lanza distinto en el borde que en el centro, y eso es lo que la hace valer como
## plataforma en vez de como decorado que gira.
func velocity_at(point: Vector3) -> Vector3:
	var linear := travel_velocity()
	if not spin_carries_rider:
		return linear
	var omega := spin_angular_velocity()
	if omega == Vector3.ZERO:
		return linear
	return linear + omega.cross(point - global_position)

## True si la plataforma está prendida. Sin `needs_activation` siempre lo está.
func is_active() -> bool:
	return _active

## True si la plataforma es suelo confiable ahora mismo: está en su lugar y nadie la soltó todavía.
## Sin `enable_fall` siempre lo es.
func is_idle() -> bool:
	return _fall_state == State.IDLE

## Estado de la caída, por si un nivel quiere encadenar algo sin escuchar las señales.
func state() -> State:
	return _fall_state

## Prende o apaga la plataforma. Apagada congela donde quedó: al volver a prenderse sigue el tramo
## que estaba haciendo, no vuelve al origen.
##
## Prenderla NO la larga de una: primero corre su `time_till_start`. Durante esa espera la plataforma
## ya está encendida —brilla y echa partículas— y, si `camera_focus_on_activate` está activo, la
## cámara se va a mirarla. Sin ese respiro el tap y el arranque caen en el mismo frame y no se lee
## ninguno de los dos.
func set_active(value: bool) -> void:
	if _active == value:
		return
	_active = value
	if _active:
		_start_delay = time_till_start
		_show_activation_pointer()
		_focus_camera()
	_refresh_particles()
	activation_changed.emit(_active)

## Arranca el temblor a mano, como si la hubieran pisado. Sirve para que otra cosa —un interruptor,
## una plataforma vecina— la suelte. No hace nada si ya se está cayendo o si ya cayó.
func trigger() -> void:
	if not enable_fall or _fall_state != State.IDLE:
		return
	_fall_state = State.SHAKING
	_fall_time = 0.0
	shake_started.emit()

## La devuelve a su lugar ahora mismo, sin esperar `return_delay` y aunque `returns` esté apagado.
func restore() -> void:
	_fall_state = State.IDLE
	_fall_time = 0.0
	_fall_speed = 0.0
	_fall_offset = 0.0
	_warning_blend = 0.0
	_reset_mesh_offset()
	_set_mesh_visible(true)
	collision_layer = World.LAYER_WORLD
	_return_flash = 1.0 if return_fade > 0.0 else 0.0
	# Vuelve al tramo que estaba haciendo, no al origen del recorrido: la caída era un hundimiento
	# sobre el viaje, así que deshacerla es devolverle la altura y nada más.
	global_position = _carrier_position
	_apply_body_transform()
	_apply_look()
	restored.emit()

## Vuelve al estado con el que arrancó el nivel: en su origen y orientación de nacimiento, tramo y
## giro desde cero, de pie si se había caído y prendida o apagada según `starts_active`. Lo dispara el
## botón de respawn de depuración (`return_to_spawn`), igual que `EnemyRespawn` con los enemigos; caer
## en una RespawnZone no lo llama.
func reset_to_start() -> void:
	_carrier_position = _origin
	_heading_to_end = true
	_completed_trips = 0
	_pause_remaining = 0.0
	_spin_rotation = 0.0
	_spin_progress = 0.0
	_spin_heading_forward = true
	_spin_completed_turns = 0
	_spin_pause_remaining = 0.0
	var was_active := _active
	_active = not _uses_activation() or starts_active
	_start_delay = time_till_start if _active and _uses_activation() else 0.0
	_glow_blend = 1.0 if _active else 0.0
	_refresh_particles()
	if _active != was_active:
		activation_changed.emit(_active)
	global_basis = _rest_basis
	restore()
	_return_flash = 0.0
	_apply_look()

## El interruptor que manda: el pegado a la plataforma con `has_self_activation`, o el externo.
func resolved_activator() -> ArmInteractable:
	return _self_activator() if has_self_activation else activator

## True si la plataforma espera un interruptor antes de hacer nada. `needs_activation` es la forma
## explícita de pedirlo, pero HABERLE PUESTO UN INTERRUPTOR ya lo dice: prender `has_self_activation`
## o elegir un `activator` y que la plataforma igual arranque sola sería configurar algo que no hace
## nada, y peor, esconder el interactuable que se acaba de pedir.
func _uses_activation() -> bool:
	return needs_activation or has_self_activation or activator != null

func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if enable_spin and spin_axis.is_zero_approx():
		warnings.append("enable_spin está activo pero spin_axis es (0, 0, 0): no hay eje sobre el "
				+ "que girar.")
	if enable_move and (direction.is_zero_approx() or is_zero_approx(distance)):
		warnings.append("enable_move está activo pero el recorrido mide cero: revisá direction y "
				+ "distance.")
	if _uses_activation():
		if has_self_activation and _self_activator() == null:
			warnings.append("has_self_activation está activo pero la plataforma no tiene ningún "
					+ "ArmInteractable hijo que haga de interruptor pegado.")
		elif not has_self_activation and activator == null:
			warnings.append("needs_activation está activo pero no hay activator: nada puede prender "
					+ "la plataforma. Elegí uno externo o prendé has_self_activation para usar el "
					+ "que trae pegado.")
	return warnings

# --- Movimiento, giro y caída ------------------------------------------------------------------

## La plataforma solo viaja y gira mientras está prendida y todavía es un cuerpo en su sitio: una vez
## que se soltó (cayendo o desaparecida) deja de ser plataforma y no lleva a nadie a ninguna parte.
## Mientras TIEMBLA sí sigue: el temblor es un aviso, no el final del viaje.
func _can_travel() -> bool:
	return _active and (_fall_state == State.IDLE or _fall_state == State.SHAKING)

## Prendida, con ciclos por delante y con un recorrido real que hacer.
func _is_travelling() -> bool:
	if not enable_move or not _can_travel() or _has_finished():
		return false
	return not direction.is_zero_approx() and not is_zero_approx(distance)

func _tick_move(delta: float) -> void:
	if not _is_travelling():
		return
	if _pause_remaining > 0.0:
		_pause_remaining = maxf(0.0, _pause_remaining - delta)
		return
	var target := _end_position() if _heading_to_end else _origin
	_carrier_position = _carrier_position.move_toward(target, _travel_speed() * delta)
	if _carrier_position.is_equal_approx(target):
		_on_endpoint_reached()

## Metros por segundo que hacen falta para cruzar el tramo en `trip_duration`. La velocidad ya no se
## escribe a mano: sale del largo REAL del recorrido, con la escala del nodo incluida, así que una
## plataforma agrandada tarda lo mismo en cruzar sus metros de más.
func _travel_speed() -> float:
	return (_end_position() - _origin).length() / maxf(0.05, trip_duration)

## El viaje manda la posición y la caída la hunde: son dos capas sobre la misma ancla, no dos dueños
## peleándose por `global_position`. El giro solo toca la orientación, así que nunca se pisan.
##
## La posición se escribe SOLO cuando alguna capa realmente la dicta. Una plataforma que está en su
## lugar no se reafirma cada frame: así una que cuelgue de un padre que se mueve sigue colgando.
##
## Cuando la plataforma gira, posición y orientación se escriben JUNTAS, en un solo
## `global_transform`. Escribirlas por separado (primero `global_position`, después `global_basis`)
## es lo que hacía que una plataforma que giraba y viajaba se quedara clavada: este es un
## `AnimatableBody3D` con `sync_to_physics`, así que el servidor de física devuelve su propio
## transform entre una escritura y la otra, y la segunda revertía el origen recién puesto.
func _apply_body_transform() -> void:
	var dictates_position := enable_move or _fall_offset > 0.0 or _fall_state == State.GONE
	var origin := _carrier_position - Vector3(0.0, _fall_offset, 0.0)
	if enable_spin:
		var axis := _spin_axis_global()
		if axis != Vector3.ZERO:
			var spun := _rest_basis.rotated(axis, _spin_rotation)
			# Sin capa que mande la posición, se conserva la que tenga: el giro no la inventa.
			global_transform = Transform3D(spun, origin if dictates_position else global_position)
			return
	if dictates_position:
		global_position = origin

## Eje de giro en coordenadas de mundo, medido contra la orientación de nacimiento. Se normaliza acá
## para que la longitud que se escriba en el Inspector no cambie la velocidad.
func _spin_axis_global() -> Vector3:
	if spin_axis.is_zero_approx():
		return Vector3.ZERO
	var axis := (_rest_basis * spin_axis)
	return axis.normalized() if axis.length_squared() > 0.000001 else Vector3.ZERO

func _end_position() -> Vector3:
	return _origin + _rest_basis * _travel_offset()

func _has_finished() -> bool:
	return not moves_forever and _completed_trips >= trip_count

func _on_endpoint_reached() -> void:
	_heading_to_end = not _heading_to_end
	_completed_trips += 1
	_pause_remaining = pause_between_trips
	if _has_finished():
		_refresh_particles()

## Prendida, con vueltas por delante y con un giro real que hacer.
func _is_spinning() -> bool:
	if not enable_spin or not _can_travel() or _has_finished_spinning():
		return false
	return not spin_axis.is_zero_approx()

## Grados por segundo que hacen falta para completar `spin_angle` en `spin_duration`. Igual que en el
## viaje: lo que se tunea es el tiempo, y la velocidad angular se deriva.
func _spin_rate() -> float:
	return float(spin_angle) / maxf(0.05, spin_duration)

## Hacia qué lado gira ahora mismo: el sentido elegido, invertido durante la vuelta de regreso.
func _spin_heading() -> float:
	var heading := 1.0 if _spin_heading_forward else -1.0
	return -heading if spin_reversed else heading

func _has_finished_spinning() -> bool:
	return not spins_forever and _spin_completed_turns >= spin_turn_count

## El giro avanza igual que el viaje: recorre su tramo en `spin_duration`, se pasa el sobrante al
## siguiente frame recortando el paso, y descansa `spin_pause_between_turns` al completarlo. Con la
## vuelta entera y sin pausa el corte no se ve, y la plataforma es el tornamesa continuo de siempre.
func _tick_spin(delta: float) -> void:
	if not _is_spinning():
		return
	if _spin_pause_remaining > 0.0:
		_spin_pause_remaining = maxf(0.0, _spin_pause_remaining - delta)
		return
	var span := float(spin_angle)
	var step := minf(_spin_rate() * delta, span - _spin_progress)
	_spin_progress += step
	_spin_rotation = wrapf(_spin_rotation + deg_to_rad(step) * _spin_heading(), -TAU, TAU)
	if _spin_progress >= span:
		_on_spin_turn_completed()

## Mismo cierre que el viaje: CADA vuelta cuenta una, la de ida y la de regreso por igual. Con
## `spin_turn_count = 1` la plataforma gira una vez y se queda ahí; con 2 gira y desgira.
func _on_spin_turn_completed() -> void:
	_spin_progress = 0.0
	if spin_returns:
		_spin_heading_forward = not _spin_heading_forward
	_spin_completed_turns += 1
	_spin_pause_remaining = spin_pause_between_turns

## Velocidad angular en coordenadas de mundo, o cero si el giro está parado (pausa entre vueltas,
## vueltas agotadas, plataforma apagada o todavía en su respiro de arranque).
func spin_angular_velocity() -> Vector3:
	if Engine.is_editor_hint() or not _is_spinning():
		return Vector3.ZERO
	if _spin_pause_remaining > 0.0 or _start_delay > 0.0:
		return Vector3.ZERO
	var axis := _spin_axis_global()
	if axis == Vector3.ZERO:
		return Vector3.ZERO
	return axis * deg_to_rad(_spin_rate()) * _spin_heading()

func _tick_fall_machine(delta: float) -> void:
	match _fall_state:
		State.IDLE:
			_tick_idle()
		State.SHAKING:
			_tick_shake(delta)
		State.FALLING:
			_tick_fall(delta)
		State.GONE:
			_tick_gone(delta)
		_:
			pass

## `ALWAYS` no espera a nadie: apenas la plataforma está en su lugar se suelta de nuevo. Se resuelve
## acá y no al restaurar para que valga igual en el primer frame de la partida que después de cada
## regreso — un solo camino, sin arranque especial. Apagada no cuenta: la activación gobierna todo.
func _tick_idle() -> void:
	if activation == Activation.ALWAYS and _active:
		trigger()

func _on_body_entered(body: Node3D) -> void:
	if activation == Activation.TOUCH and _active and body.is_in_group("player"):
		trigger()

func _tick_shake(delta: float) -> void:
	_fall_time += delta
	var progress := 1.0 if fall_delay <= 0.0 else clampf(_fall_time / fall_delay, 0.0, 1.0)
	_warning_blend = progress
	_apply_shake_offset(progress)
	_apply_look()
	if _fall_time >= fall_delay:
		_start_fall()

func _start_fall() -> void:
	_fall_state = State.FALLING
	_fall_time = 0.0
	_fall_speed = 0.0
	_fall_offset = 0.0
	_warning_blend = 1.0
	_reset_mesh_offset()
	_apply_look()
	fell.emit()

func _tick_fall(delta: float) -> void:
	_fall_speed += fall_gravity * delta
	_fall_offset += _fall_speed * delta
	if _fall_offset >= fall_depth:
		_vanish()

## Al desaparecer el cuerpo VUELVE a su lugar escondido en vez de quedarse hundido abajo: así la zona
## de pisada —que viaja con él— está donde tiene que estar para saber si el sitio quedó despejado
## antes de reaparecer.
func _vanish() -> void:
	_fall_state = State.GONE
	_fall_time = 0.0
	_fall_speed = 0.0
	_fall_offset = 0.0
	_warning_blend = 0.0
	_set_mesh_visible(false)
	collision_layer = 0
	_apply_look()

func _tick_gone(delta: float) -> void:
	if not returns:
		return
	_fall_time += delta
	if _fall_time < return_delay:
		return
	# Reaparecer encima de alguien lo dejaría incrustado en la plataforma: si el sitio sigue ocupado,
	# se espera. El regreso se demora, nunca atrapa.
	if is_instance_valid(_trigger_area) and not _trigger_area.get_overlapping_bodies().is_empty():
		return
	restore()

func _apply_shake_offset(progress: float) -> void:
	if _mesh_node == null:
		return
	var amplitude := shake_amplitude * lerpf(clampf(shake_ramp_start, 0.0, 1.0), 1.0, progress)
	var phase := _fall_time * TAU * shake_frequency
	_mesh_node.position = _mesh_rest + Vector3(
		sin(phase) * amplitude,
		sin(phase * 0.5) * amplitude * 0.3,
		sin(phase * 1.37 + 1.1) * amplitude,
	)

func _reset_mesh_offset() -> void:
	if _mesh_node != null:
		_mesh_node.position = _mesh_rest

## Se esconde la MESH, no el cuerpo. `WorldMembership` es dueño de la visibilidad del cuerpo (la
## apaga y la prende al cruzar de mundo), así que apagar el nodo raíz acá se pelearía con él: un
## switch de mundo mientras la plataforma no está la haría reaparecer flotando y hueca.
func _set_mesh_visible(value: bool) -> void:
	if _mesh_node != null:
		_mesh_node.visible = value

# --- Activación por el Brazo -------------------------------------------------------------------

## Gira la cámara a mirar el encendido y la trae de vuelta justo cuando la plataforma arranca: el
## sostén es lo que queda de `time_till_start` DESPUÉS del giro. Con una espera más corta que el giro
## el sostén es cero y la cámara pega la vuelta apenas llega — la plataforma ya está andando.
func _focus_camera() -> void:
	if not camera_focus_on_activate:
		return
	var rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if rig == null:
		return
	rig.focus_on_node(self, camera_focus_travel, maxf(0.0, time_till_start - camera_focus_travel))

## Señala el resultado del tap sin sacar la cámara del jugador. El indicador sigue al jugador,
## así que conserva la dirección correcta aunque el jugador se mueva durante el feedback.
func _show_activation_pointer() -> void:
	if not show_activation_pointer:
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var pointer: Node = ACTIVATION_POINTER_SCRIPT.new()
	pointer.call("setup", player, self, particle_color, activation_pointer_duration)
	player.add_child(pointer)

func _on_activator_interacted(_by: Node) -> void:
	set_active(not _active if interaction_toggles else true)

## Primer ArmInteractable hijo directo: el interruptor que la plataforma trae pegado. Se busca por
## tipo y no por nombre para que se lo pueda renombrar o cambiar por otro interactuable sin tocar
## código. Sin hijo así, devuelve null y el warning del editor lo avisa.
func _self_activator() -> ArmInteractable:
	if is_instance_valid(_self_switch):
		return _self_switch
	_self_switch = null
	for child in get_children():
		var interactable := child as ArmInteractable
		if interactable != null:
			_self_switch = interactable
			break
	return _self_switch

## El interruptor pegado se ve cuando la plataforma lo usa de verdad: con `has_self_activation`
## apagado el que manda es el externo, y ahí el hijo estorba. Escondido no solo desaparece de la
## vista — `ArmInteractable.can_interact` descarta lo invisible, así que tampoco se lo puede usar ni
## lo marca el punto morado del brazo.
func _refresh_self_activator() -> void:
	if not is_node_ready():
		return
	var switch := _self_activator()
	if switch != null:
		switch.visible = has_self_activation

# --- Tamaño ------------------------------------------------------------------------------------

## Redimensiona mesh y colisión a `size`, duplicando los recursos para que el cambio sea de ESTA
## instancia: las sub-resources de una escena se comparten entre sus instancias, así que escribirlas
## en crudo redimensionaría todas las plataformas del nivel de una vez.
func _apply_size() -> void:
	if not is_node_ready() or size.is_zero_approx():
		return
	var mesh_node := get_node_or_null("Mesh") as MeshInstance3D
	if mesh_node != null:
		var box_mesh := mesh_node.mesh as BoxMesh
		if box_mesh != null:
			var target := _resized(box_mesh.size)
			if not box_mesh.size.is_equal_approx(target):
				box_mesh = box_mesh.duplicate() as BoxMesh
				box_mesh.size = target
				mesh_node.mesh = box_mesh
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node != null:
		var box_shape := shape_node.shape as BoxShape3D
		if box_shape != null:
			var target := _resized(box_shape.size)
			if not box_shape.size.is_equal_approx(target):
				box_shape = box_shape.duplicate() as BoxShape3D
				box_shape.size = target
				shape_node.shape = box_shape
	# Todo lo que se deriva del cuerpo se rearma solo: el chorro nace de la cara de arriba y la zona
	# de pisada cubre la cara entera, así que agrandar la plataforma no pide tocar nada más.
	_apply_particle_look()
	_apply_trigger_area()

## Cada eje en 0 conserva el que ya tenía: así se puede cambiar solo el ancho sin decidir el resto.
func _resized(current: Vector3) -> Vector3:
	return Vector3(
		size.x if size.x > 0.0 else current.x,
		size.y if size.y > 0.0 else current.y,
		size.z if size.z > 0.0 else current.z,
	)

# --- Mundo y presentación ----------------------------------------------------------------------

## Viste la mesh con `world_burn.gdshader` (por instancia: dos plataformas comparten el material de
## la escena, encender una encendería las dos) y le conecta la afiliación de mundo al hijo
## `WorldMembership`. El brillo de encendida y el aviso de caída no viven en un StandardMaterial3D:
## van por el `extra_emission` del shader, que es lo que les permite hablar Y quemarse a la vez.
##
## La pieza de referencia es `SpikeWall`: mismo reparto de trabajo, mismos knobs.
func _setup_world_burn() -> void:
	_membership = get_node_or_null("WorldMembership") as WorldMembership
	_burn_materials = WorldBurnPaint.apply(self, _burn_affiliation())
	if _membership == null:
		return
	_membership.mode = _membership_mode()
	_membership.affiliation = _membership_affiliation()
	# La plataforma sigue viajando fuera de mundo: es un cuerpo, no un agente, y quien apaga su
	# colisión es la membresía por sus propios shapes.
	_membership.other_world_echo_enabled = true
	_membership.other_world_echo_tail_distance = WorldBurnPaint.tail_distance(self)
	if world == WorldMode.TIMED:
		# Se voltea sola, así que la onda global del switch no la barre nunca: se barre con la suya.
		# Sin esto aparecería y desaparecería de golpe.
		_membership.shift_interval = blink_interval
		_membership.local_burn_enabled = true
		_membership.local_burn_speed = blink_burn_speed
		_membership.changed.connect(_on_membership_changed)
	_membership.refresh()  # el _ready del módulo ya corrió con la afiliación vieja

## Solo la intermitente lo necesita: repinta al color del mundo nuevo sin recrear materiales
## (recrearlos dejaría a WorldMembership barriendo materiales viejos).
func _on_membership_changed(_is_active: bool) -> void:
	WorldBurnPaint.recolor(_burn_materials, World.world_color(_membership.affiliation))

func _burn_affiliation() -> int:
	return WorldBurnPaint.AFFILIATION_BOTH if world == WorldMode.BOTH else int(_membership_affiliation())

func _membership_mode() -> WorldMembership.Mode:
	match world:
		WorldMode.BOTH:
			return WorldMembership.Mode.BOTH
		WorldMode.TIMED:
			return WorldMembership.Mode.TIMED
		_:
			return WorldMembership.Mode.FIXED

func _membership_affiliation() -> World.Kind:
	if world == WorldMode.TIMED:
		return World.Kind.DEAD if blink_start_world == 1 else World.Kind.LIVING
	return World.Kind.DEAD if world == WorldMode.DEAD else World.Kind.LIVING

## Una sola emisión para dos cosas que compiten: el latido de ENCENDIDA y el aviso de que se CAE. El
## aviso pisa al latido en vez de sumarse — sumados darían un color intermedio que no significa
## ninguna de las dos cosas, y la caída es la urgencia: mientras avisa, manda ella.
func _apply_look() -> void:
	if _burn_materials.is_empty():
		return
	var alert := maxf(_warning_blend, _return_flash)
	if alert > 0.0:
		WorldBurnPaint.set_emission(_burn_materials, warning_color, warning_energy * alert)
		return
	var beat := lerpf(glow_min_energy, glow_max_energy, _glow_pulse())
	WorldBurnPaint.set_emission(_burn_materials, particle_color, beat * _glow_blend)

## El latido, 0 en el valle y 1 en la cresta. Senoide sobre `World.now()` — el mismo reloj y la
## misma forma que el borde del cuerpo fuera de mundo (ver `WorldMembership._smoke_pulse`), para que
## las cosas que laten en este juego laten todas igual. Sobre el tiempo del mundo y no sobre un
## acumulador propio, así dos plataformas prendidas laten juntas en vez de cada una por su lado.
func _glow_pulse() -> float:
	return 0.5 + 0.5 * sin(World.now() * TAU * glow_pulse_speed)

# --- Partículas, trayectoria y zona de pisada --------------------------------------------------

## Emisor propio, armado por código: la caja de emisión sale del mesh de la instancia, así que una
## plataforma más grande echa el chorro en toda su cara sin tocar nada. No se guarda en la escena
## (no tiene owner), igual que la guía de trayectoria y la zona de pisada.
func _ensure_particles() -> void:
	if is_instance_valid(_particles):
		return
	_particles = GPUParticles3D.new()
	_particles.name = "TraversalParticles"
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# En coordenadas de mundo: las motas se quedan atrás mientras la plataforma viaja, que es lo que
	# convierte el chorro en estela en vez de en una columna pegada al cuerpo.
	_particles.local_coords = false
	_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	add_child(_particles)

func _apply_particle_look() -> void:
	if not is_node_ready():
		return
	if not emits_particles and not is_instance_valid(_particles):
		return  # sin chorro no hace falta emisor: una caediza no paga por lo que no usa
	_ensure_particles()
	var top := _platform_top()
	_particles.position = Vector3(0.0, top.y, 0.0)
	_particles.amount = particle_amount
	_particles.lifetime = particle_lifetime

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(top.x, 0.05, top.z)
	process.direction = Vector3.UP
	process.spread = 10.0
	process.initial_velocity_min = particle_speed * 0.55
	process.initial_velocity_max = particle_speed
	process.gravity = Vector3.ZERO
	process.damping_min = 0.4
	process.damping_max = 1.2
	process.scale_min = 0.55
	process.scale_max = 1.0
	process.color = particle_color
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	process.color_ramp = ramp_texture
	_particles.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(particle_size * 0.28, particle_size)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = particle_color
	material.emission_enabled = true
	material.emission = particle_color
	material.emission_energy_multiplier = 3.0
	material.disable_receive_shadows = true
	quad.material = material
	_particles.draw_pass_1 = quad

	_refresh_particles()

func _refresh_particles() -> void:
	if not is_instance_valid(_particles):
		return
	_particles.visible = emits_particles
	# El chorro comunica que la plataforma está ENCENDIDA, no que ya se está desplazando. Debe
	# aparecer desde el tap y mantenerse durante `time_till_start` y las pausas de los extremos.
	_particles.emitting = emits_particles and (Engine.is_editor_hint() or _active)

## Media caja del mesh de la plataforma: X/Z son la mitad de su ancho (la caja de emisión y la zona
## de pisada) e Y es la cara de arriba, donde nace el chorro y donde se pisa. Sin mesh cae a una
## plataforma de 1 m.
func _platform_top() -> Vector3:
	var mesh_node := get_node_or_null("Mesh") as MeshInstance3D
	if mesh_node == null or mesh_node.mesh == null:
		return Vector3(0.5, 0.5, 0.5)
	var aabb := mesh_node.transform * mesh_node.mesh.get_aabb()
	return Vector3(aabb.size.x * 0.5, aabb.end.y, aabb.size.z * 0.5)

## Zona de pisada armada por código: sale del mesh de la instancia, así que una plataforma más grande
## se dispara en toda su cara sin tocar nada. Solo existe si la plataforma se cae — es su disparador
## y, además, lo que sabe si el sitio está despejado para volver.
func _ensure_trigger_area() -> void:
	if is_instance_valid(_trigger_area) or not enable_fall:
		return
	_trigger_area = Area3D.new()
	_trigger_area.name = "StepTrigger"
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = World.LAYER_PLAYER
	_trigger_shape = CollisionShape3D.new()
	_trigger_shape.shape = BoxShape3D.new()
	_trigger_area.add_child(_trigger_shape)
	add_child(_trigger_area)

func _apply_trigger_area() -> void:
	if not is_instance_valid(_trigger_shape):
		return
	var top := _platform_top()
	var box := _trigger_shape.shape as BoxShape3D
	box.size = Vector3(maxf(0.1, top.x * 2.0), trigger_height, maxf(0.1, top.z * 2.0))
	_trigger_shape.position = Vector3(0.0, top.y + trigger_height * 0.5, 0.0)

func _ensure_trajectory_mesh() -> void:
	if is_instance_valid(_trajectory_mesh) or not enable_move:
		return
	_trajectory_mesh = MeshInstance3D.new()
	_trajectory_mesh.name = "EditorTrajectory"
	_trajectory_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trajectory_mesh)

func _refresh_editor_trajectory() -> void:
	if not is_node_ready():
		return
	_ensure_trajectory_mesh()
	if not is_instance_valid(_trajectory_mesh):
		return
	_trajectory_mesh.visible = Engine.is_editor_hint() and show_trajectory and enable_move
	if not _trajectory_mesh.visible:
		return

	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(Vector3.ZERO)
	mesh.surface_add_vertex(_travel_offset())
	_add_marker(mesh, Vector3.ZERO)
	_add_marker(mesh, _travel_offset())
	mesh.surface_end()

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.1, 0.95, 0.85, 1.0)
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.no_depth_test = true
	mesh.surface_set_material(0, material)
	_trajectory_mesh.mesh = mesh

func _add_marker(mesh: ImmediateMesh, point: Vector3) -> void:
	const MARKER_SIZE := 0.45
	mesh.surface_add_vertex(point - Vector3.RIGHT * MARKER_SIZE)
	mesh.surface_add_vertex(point + Vector3.RIGHT * MARKER_SIZE)
	mesh.surface_add_vertex(point - Vector3.FORWARD * MARKER_SIZE)
	mesh.surface_add_vertex(point + Vector3.FORWARD * MARKER_SIZE)

func _travel_offset() -> Vector3:
	return direction.normalized() * distance
