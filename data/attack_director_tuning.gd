class_name AttackDirectorTuning extends Resource
## Tuning del AttackDirector: cuantos enemigos pueden pegarle a la vez a un mismo target y con que
## ritmo se turnan. Instancia editable: data/attack_director_tuning.tres.

## Apagado, todo pedido de token se concede: vuelve el comportamiento previo (cada enemigo ataca
## cuando su propia cadencia lo deja). Sirve para comparar jugando con y sin director.
@export var enabled := true

@export_group("Tokens")
## Cuantos enemigos pueden estar atacando CUERPO A CUERPO al mismo target a la vez. Cuenta desde que
## el enemigo decide entrar (acercamiento incluido) hasta que termina su combo. Mas alto = mas
## presion simultanea; 1 = de a uno, estilo duelo.
@export_range(1, 8) var melee_tokens := 2
## Cuantos tiradores pueden estar en su windup/disparo contra el mismo target a la vez. Es un pool
## aparte del melee: un tirador no le roba el turno a un espadachin.
@export_range(1, 8) var ranged_tokens := 1

@export_group("Ritmo")
## Segundos minimos entre dos disparos de enemigos distintos contra el mismo target. Evita las
## andanadas de varios tiradores sincronizados. 0 = sin separacion.
@export_range(0.0, 5.0, 0.05) var ranged_gap := 0.8
## Segundos sin conceder tokens nuevos despues de que el target recibe dano. Le da aire al jugador
## para salir del golpe en vez de comerse el ataque del siguiente enemigo en cadena. Los ataques ya
## lanzados siguen su curso; esto solo frena los que todavia no arrancaron. 0 = sin respiro.
@export_range(0.0, 5.0, 0.05) var quiet_after_target_hit := 0.6
## Segundos que un enemigo puede retener un token acercandose sin llegar a atacar (el target se
## alejo, se trabo contra un muro...). Vencido, lo suelta para que otro tome el turno.
@export_range(0.1, 5.0, 0.05) var approach_timeout := 1.5

@export_group("Espera")
## Multiplica el ring de espera de quien NO tiene token: los que esperan turno orbitan mas abiertos
## y dejan el espacio cercano al que esta atacando, en vez de apilarse sobre el jugador.
@export_range(1.0, 3.0, 0.05) var waiting_ring_scale := 1.3
