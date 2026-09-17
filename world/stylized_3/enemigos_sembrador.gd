## Siembra una horda de enemigos por el campo para medir cuánto aguanta la escena.
##
## Es una herramienta de MEDICIÓN, no una pieza del juego: no hay oleadas, ni respawn, ni
## dificultad. Planta N enemigos una vez y se calla.
##
## A diferencia de AreaScatter3D, este NO es @tool y es deliberado: un enemigo trae su árbol de
## LimboAI, dos esqueletos con AnimationPlayer, un ragdoll y tres GPUParticles3D. Doscientos
## cincuenta de esos corriendo dentro del editor lo dejan inusable, y encima falsean la medición
## que se viene a buscar. En el viewport no se ve nada; los enemigos existen sólo jugando.
class_name EnemigosSembrador
extends Node3D

## Qué se siembra. grounded_enemy.tscn ya nace con hostility = AGGRESSIVE, así que el enemigo
## agresivo es la escena base sin tocarle nada.
@export var enemy_scene: PackedScene

@export_range(0, 1000) var count: int = 250

## La caja del plano XZ donde caen, centrada en este nodo. Por default la misma que usa
## AreaScatter3D para las islas, así la horda ocupa el mismo terreno que el archipiélago.
@export var extent: Vector2 = Vector2(360.0, 360.0)

## Radio despejado alrededor del centro. El Player arranca ahí: sin esto nace adentro de una pila
## de cuerpos que se empujan entre sí, y lo primero que mide el test es esa explosión y no la
## escena.
@export var exclude_radius: float = 28.0

## Altura a la que se sueltan, en metros sobre este nodo. Un pelo por encima del piso para que el
## primer paso de física los apoye en vez de dejarlos medio hundidos.
@export var spawn_height: float = 0.2

## Aire mínimo entre dos enemigos, en metros. Dos CharacterBody3D que nacen encajados se expulsan
## con una fuerza absurda y salen disparados; el cápsula del enemigo ronda los 0.5 m de radio.
@export var separation: float = 2.5

## Descarta los puntos que caigan dentro de algo sólido (la base de una isla, un muro). Se resuelve
## al sembrar, con una consulta por candidato y ninguna durante el juego — el mismo trato que hace
## StylizedGrass con el césped.
@export var avoid_collisions: bool = true

## Alto del cilindro con el que se pregunta si el lugar está ocupado, en metros. Cubre al enemigo
## parado: si sólo se preguntara a la altura de los pies, uno podría nacer bajo el alero de una
## isla con la cabeza adentro de la roca.
@export var collision_probe_height: float = 2.0

@export var scatter_seed: int = 20260916

## Apaga la siembra sin sacar el nodo de la escena, para medir la misma escena con y sin horda.
@export var enabled: bool = true

var _sembrado: bool = false


## Se siembra en el primer frame de FÍSICA y no en _ready: la consulta de espacio necesita que los
## cuerpos del nivel ya estén registrados, y en _ready puede que las islas todavía no hayan entrado
## al árbol. Un frame de espera cuesta nada y saca de encima el orden de _ready entre hermanos.
func _physics_process(_delta: float) -> void:
	if _sembrado:
		return
	_sembrado = true
	set_physics_process(false)
	_sembrar()


func _sembrar() -> void:
	if not enabled or count <= 0:
		return
	if enemy_scene == null:
		push_warning("EnemigosSembrador: falta enemy_scene. Asignale res://enemies/grounded_enemy.tscn o no hay nada que sembrar.")
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = scatter_seed

	var mitad := extent * 0.5
	var puestos: Array[Vector2] = []
	var intentos: int = 0
	# El presupuesto de INTENTOS va aparte del de enemigos: con la separación muy alta o el campo
	# muy chico el rechazo no converge nunca, y sin tope esto cuelga el juego al arrancar en vez de
	# decir qué pasó.
	var tope: int = count * 30 + 500

	while puestos.size() < count and intentos < tope:
		intentos += 1
		var p := Vector2(
			rng.randf_range(-mitad.x, mitad.x),
			rng.randf_range(-mitad.y, mitad.y))
		if p.length() < exclude_radius:
			continue
		if _pisa_a_alguien(p, puestos):
			continue
		if avoid_collisions and _lugar_ocupado(p):
			continue
		puestos.append(p)

	for p in puestos:
		var enemigo := enemy_scene.instantiate() as Node3D
		enemigo.position = Vector3(p.x, spawn_height, p.y)
		add_child(enemigo)

	if puestos.size() < count:
		push_warning("EnemigosSembrador: entraron %d de %d enemigos. Agrandá extent, bajá separation o bajá count." % [puestos.size(), count])
	else:
		print("EnemigosSembrador: %d enemigos sembrados." % puestos.size())


func _pisa_a_alguien(p: Vector2, puestos: Array[Vector2]) -> bool:
	for otro in puestos:
		if p.distance_to(otro) < separation:
			return true
	return false


## Un cilindro parado en el candidato contra la geometría del mundo. Es la misma forma de preguntar
## que usa StylizedGrass y por el mismo motivo: una malla no tiene "adentro", así que una esfera
## metida en el medio de un volumen no toca ninguna cara. El cilindro cruza el techo, que sí es una
## cara.
func _lugar_ocupado(p: Vector2) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var forma := CylinderShape3D.new()
	forma.radius = maxf(separation * 0.5, 0.5)
	forma.height = maxf(collision_probe_height, 0.1)

	var consulta := PhysicsShapeQueryParameters3D.new()
	consulta.shape = forma
	consulta.transform = Transform3D(
		Basis.IDENTITY,
		global_position + Vector3(p.x, spawn_height + forma.height * 0.5, p.y))
	# Sólo contra el mundo: los enemigos ya sembrados se esquivan con `separation`, que es más
	# barato que preguntarle a la física por cada uno.
	consulta.collision_mask = World.LAYER_WORLD
	consulta.collide_with_areas = false
	return not space.intersect_shape(consulta, 1).is_empty()
