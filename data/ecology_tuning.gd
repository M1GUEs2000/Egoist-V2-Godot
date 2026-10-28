class_name EcologyTuning
extends Resource
## Los numeros del ecosistema de niveles: cuanta cordura cuesta morir, de donde sale la hostilidad,
## que tan cerca hay que estar para fusionarse y cuanto pesa la personalidad sobre la IA. Lo consume
## EcosystemPopulation (ver obsidian/Gameplay/Enemigos/Ecosistema Vivo).

@export_group("Cordura por muerte")
## Cordura que pierde un individuo de nivel 1-3 cada vez que muere y vuelve (0-1). Del 4 para
## arriba no hay cordura que perder: ya estan locos.
@export_range(0.0, 1.0, 0.01) var sanity_loss_per_death := 0.25
## Cuanto acelera la perdida un individuo nervioso: la perdida se multiplica por
## 1 + nervios * esto - valentia * `courage_protection`.
@export_range(0.0, 2.0, 0.05) var nerves_loss_weight := 0.5
## Cuanto protege la valentia de perder cordura (ver `nerves_loss_weight`).
@export_range(0.0, 2.0, 0.05) var courage_protection := 0.5

## Fraccion de la vida que le falta que recupera cada sobreviviente al empezar un ciclo nuevo:
## vida += (maxima - vida) * esto. 1 = vuelve lleno; 0 = no se cura. Los que reviven ya vuelven llenos.
@export_range(0.0, 1.0, 0.05) var cycle_heal_fraction := 0.8

@export_group("Hostilidad por cordura")
## Desde esta cordura para arriba, un nivel 1-3 es PASIVO.
@export_range(0.0, 1.0, 0.01) var passive_sanity := 0.66
## Desde esta cordura (y debajo de `passive_sanity`) es REACTIVO. Debajo, AGRESIVO; en 0, ULTRA.
@export_range(0.0, 1.0, 0.01) var reactive_sanity := 0.33

@export_group("Fusion")
## Metros entre dos del mismo nivel para fusionarse: entre sus puntos de muerte (al empezar el
## ciclo) o entre los dos cuerpos si estan totalmente locos (en vivo).
@export var fusion_radius := 4.0
## Cuanto se corre al azar UNO de los tres rasgos de personalidad del fusionado (la mutacion).
@export_range(0.0, 1.0, 0.05) var fusion_trait_mutation := 0.15
## Cordura con la que nace un fusionado de nivel 2-3, sean como sean los padres (del 4 para arriba
## no hay cordura). Pedido de Tutupa (2026-10-28): antes heredaba la peor de los dos.
@export_range(0.0, 1.0, 0.05) var fusion_sanity := 0.5

@export_group("Sinergia de combinacion")
## Que gana el fusionado segun los cuerpos de los padres (vida, velocidad, armadura, dano). Una
## pareja sin fila no gana nada y su cuerpo sale por moneda. Tabla de Tutupa (2026-10-28), ver boveda:
## Sinergia de Combinacion.
@export var fusion_synergies: Array[FusionSynergy] = []

@export_group("Personalidad")
## Cuanto mueve la personalidad los knobs del enemigo (huida, guardia, reflejos, pausa entre
## combos). 0 = todos iguales a su escena; 1 = el rango completo.
@export_range(0.0, 1.0, 0.05) var personality_strength := 1.0

@export_group("Locura en combate")
## Mas loco, mas armadura pero esquiva menos. La locura es 0-1 (`Creature.madness`: 1 - cordura;
## del 4 para arriba, 1) y cada knob es lo que pesa con locura total. Valores: propuesta de Claude.
## Fraccion del dano que absorbe: entra `1 - locura * esto`.
@export_range(0.0, 1.0, 0.05) var madness_damage_armor := 0.5
## Golpes que aguanta sin stunearse con locura total (con locura 0.5, la mitad). Se cuenta por
## golpes y no por puntos de poise: un golpe melee de capsula mete 100 de poise y ninguna reserva en
## puntos lo aguantaria. Pasados esos golpes, el siguiente entra al poise normal.
@export_range(0, 10) var madness_stun_hits := 3
## Segundos sin que le peguen tras los que la armadura de locura se recarga entera.
@export_range(0.0, 10.0, 0.1, "suffix:s") var madness_stun_reset := 2.0
## Chance de esquive que pierde: esquiva con `1 - locura * esto`. El que no esquiva se come el golpe
## (no bloquea en su lugar).
@export_range(0.0, 1.0, 0.05) var madness_evade_loss := 0.8

@export_group("Velocidad de ataque por nivel")
## Multiplicador de la velocidad de TODOS los ataques del cuerpo (windup, pasos, espera tras el paso,
## recovery, cooldown, lunge, tiro, slam) por nivel: indice 0 = nivel 1. Relativo a cada capsula: la
## veloz a 0.5 sigue siendo mas rapida que la fuerte a 0.5. Pedido de Tutupa (2026-10-24).
@export var level_attack_speed: PackedFloat32Array = PackedFloat32Array([0.5, 0.7, 0.9, 1.1, 1.3])

@export_group("Vida por nivel")
## Cuanto crece la vida maxima por cada nivel sobre la de la escena (la del nivel 1): 1.2 = +20 %
## sobre el nivel anterior (1.2: 100, 120, 144, 172.8, 207.4 con una escena de 100). Pedido de Tutupa
## (2026-10-28).
@export_range(1.0, 3.0, 0.05) var level_health_growth := 1.2
## Cuerpos a los que se aplica `level_health_growth`. Su fusionado tiene la vida de su nivel, no la
## suma de los padres. Los demas siguen sumando la vida al fusionarse.
@export var level_health_scenes: Array[PackedScene] = []

@export_group("Manada")
## Metros entre lugares de la manada alrededor del lider (en espiral: el anillo k queda a
## esto * raiz(k)). Mas bajo, manada mas apretada.
@export var pack_spacing := 2.0
## Metros a su lugar desde los que un seguidor corre (velocidad de persecucion) en vez de pasear.
@export var pack_catchup_distance := 6.0
## Metros a los que el lider mira la pelea de su manada: no se mete, se queda a esta distancia del
## centro de los que pelean. Si lo atacan a el, se defiende.
@export var leader_watch_distance := 7.0
## Turba: si en la zona hay un grande (4+ para los nivel 1; 5 para los 2 y 3), los locos de cada
## nivel van todos contra el. Si muere el mas valiente, los demas huyen hasta estos metros del grande
## y desde ahi lo vigilan sin volver a meterse.
@export var mob_flee_distance := 12.0

@export_group("Ritmo del mundo")
## Segundos entre chequeos de la fusion en vivo entre locos.
@export var live_fusion_interval := 0.25
## Segundos entre recalculos de quien lidera a quien.
@export var leader_interval := 0.5
## Metros que un nivel 1-3 queda adentro del borde de su zona cuando lo empujan contra el.
@export var zone_margin := 0.5
## Limite de aviso: metros hacia adentro del borde verdadero. Un nivel 1-3 que entra a esa franja
## deja lo que hace y vuelve adentro, en vez de quedarse pegado al borde. 0 = sin aviso. La arena
## dibuja este segundo borde.
@export var zone_return_margin := 4.0

## Velocidad de ataque de un cuerpo de `level` (ver `level_attack_speed`). Fuera de la tabla, la
## ultima entrada; tabla vacia, 1.
func attack_speed_for(level: int) -> float:
	if level_attack_speed.is_empty():
		return 1.0
	return level_attack_speed[clampi(level - 1, 0, level_attack_speed.size() - 1)]

## Una fila de sinergia para la pareja de cuerpos `a` + `b`, sorteada si hay varias (veloz + fuerte
## tiene dos: sale veloz o sale fuerte). Con `body` (el cuerpo fijo de un linaje) solo las filas que
## dan ese cuerpo o no fijan ninguno. Null si la pareja no tiene fila.
func synergy_for(a: PackedScene, b: PackedScene, body: PackedScene = null) -> FusionSynergy:
	var options: Array[FusionSynergy] = []
	for row in fusion_synergies:
		if row != null and row.matches(a, b) and (body == null or row.result == null or row.result == body):
			options.append(row)
	return options.pick_random() if not options.is_empty() else null

## Vida maxima de un cuerpo de `level` cuya escena trae `base` (la del nivel 1), si su escena esta en
## `level_health_scenes`; si no, -1 (la vida no depende del nivel).
func health_for(scene: PackedScene, level: int, base: float) -> float:
	if scene == null or not scene in level_health_scenes:
		return -1.0
	return base * pow(level_health_growth, maxi(level, 1) - 1)
