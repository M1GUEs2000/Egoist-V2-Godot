class_name StylizedGrass extends MultiMeshInstance3D
## Siembra un MultiMesh de cesped sobre un area cuadrada, con posiciones deterministas por semilla.
## Tocar cualquier export re-siembra en el acto con el juego corriendo (inspector remoto).
##
## NO es @tool a proposito, a diferencia de StylizedControls. Un MultiMesh construido en el editor
## se serializa dentro del .tscn: con 120k hojas la escena paso de 30 KB a 11 MB de floats, y ese
## buffer se vuelve a generar igual en cada _ready. Sin @tool el editor nunca lo arma, la escena
## queda liviana, y el tuneo en vivo sigue andando — que es donde importa, porque el pixelado
## tampoco se ve sin correr el juego.
##
## Planta todo a Y=0 local a proposito: la Stylized Scene tiene el piso plano a esa altura, asi que
## no hay raycast contra el terreno ni consulta al Terrain3D. Es un sandbox para mirar el look del
## cesped, no el sistema de vegetacion del juego — ese vive en visual/grass_new/ y lo planta el
## Instancer de Terrain3D.

## Material del cesped. Se aplica como override sobre todas las instancias del MultiMesh.
@export var blade_material: ShaderMaterial:
	set(value):
		blade_material = value
		_rebuild()
## Cuantas hojas se siembran. Es el costo real de la escena: son quads con alpha, o sea overdraw.
@export_range(0, 120000, 500) var count: int = 24000:
	set(value):
		count = value
		_rebuild()
## Lado del cuadrado sembrado, en metros, centrado en el nodo.
@export_range(1.0, 120.0, 1.0) var area: float = 46.0:
	set(value):
		area = value
		_rebuild()
## Tamaño de cada hoja. La altura tambien corre el pivote para que la base quede apoyada en Y=0.
@export var blade_size: Vector2 = Vector2(0.4, 0.4):
	set(value):
		blade_size = value
		_rebuild()
## Cuanto varia el tamaño hoja a hoja. 0 = todas iguales.
@export_range(0.0, 1.0, 0.05) var size_variation: float = 0.35:
	set(value):
		size_variation = value
		_rebuild()
## Cambiala para obtener otra siembra con los mismos parametros.
@export var random_seed: int = 1:
	set(value):
		random_seed = value
		_rebuild()
## Apagado por default: 24k billboards con alpha en la pasada de sombra se renderizan de nuevo por
## cada split de la direccional, y es de lejos lo mas caro del parche. Ademas la sombra sale mal —
## el billboard orienta la hoja hacia la camara tambien cuando quien "mira" es el sol.
@export var blades_cast_shadows: bool = false:
	set(value):
		blades_cast_shadows = value
		cast_shadow = SHADOW_CASTING_SETTING_ON if value else SHADOW_CASTING_SETTING_OFF

## Empuje maximo que el shader puede aplicar por cercania del jugador, en metros: es el tope del
## slider `player_strength`. Entra en el custom_aabb porque el culler no ve lo que hace vertex().
const MAX_PLAYER_PUSH := 2.0

var _player: Node3D

func _ready() -> void:
	_rebuild()

## Le pasa la posicion del jugador al shader para que las briznas se aparten al pasar, igual que
## visual/grass_patch.gd con el cesped del juego: se lo busca por el grupo "player" (al que entra en
## runtime, ver player.gd) en vez de por un NodePath, asi el parche funciona en cualquier escena.
func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	if blade_material != null:
		blade_material.set_shader_parameter(&"player_position", _player.global_position)

func _rebuild() -> void:
	# Los setters corren durante la carga, cuando el nodo todavia no esta en el arbol. `_ready`
	# hace la siembra buena una vez que todos los exports llegaron.
	if not is_node_ready():
		return
	var blade := QuadMesh.new()
	blade.size = blade_size
	blade.subdivide_width = 2
	blade.subdivide_depth = 2
	# El quad nace centrado en su origen; subirlo media altura deja la base apoyada en el piso.
	blade.center_offset = Vector3(0.0, blade_size.y * 0.5, 0.0)
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = blade
	instances.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var half := area * 0.5
	for index in count:
		var factor := 1.0 + rng.randf_range(-size_variation, size_variation)
		var rotation := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * factor)
		var origin := Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
		instances.set_instance_transform(index, Transform3D(rotation, origin))
	multimesh = instances
	material_override = blade_material
	cast_shadow = SHADOW_CASTING_SETTING_ON if blades_cast_shadows else SHADOW_CASTING_SETTING_OFF
	# Godot arma el AABB del MultiMesh con las transformadas que le pusimos arriba, pero el shader
	# del pack REEMPLAZA la orientacion en vertex() para que la hoja mire a camara, y encima le suma
	# el desplazamiento del viento. Nada de eso existe para el culler: las hojas del borde se salen
	# del AABB al girar y el motor las descarta, que es el "se rompe el cesped en ciertos angulos".
	# El margen cubre el barrido del billboard (la hoja gira alrededor de su origen, asi que alcanza
	# su diagonal) mas el viento.
	# El empuje del jugador es otro desplazamiento que el culler tampoco ve: sin sumarlo, las hojas
	# del borde vuelven a desaparecer justo cuando el jugador las aparta.
	var reach := blade_size.length() * (1.0 + size_variation) + MAX_PLAYER_PUSH
	var span := area + reach * 2.0
	custom_aabb = AABB(
		Vector3(-half - reach, -reach, -half - reach),
		Vector3(span, blade_size.y * (1.0 + size_variation) + reach * 2.0, span))
