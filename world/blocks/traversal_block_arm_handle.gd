@tool
class_name TraversalBlockArmHandle extends ArmInteractable
## Lo que hace de un TraversalBlock un interactuable del Brazo (ver obsidian/Gameplay/Brazo/
## brazo-interactuables). El bloque lo crea por codigo al nacer; no se coloca a mano.
##
## Entra por el MISMO camino que cualquier ArmInteractable: el lock-on de los filos (la caja,
## linea de vista), el circulo agrandado, la cuerda que viaja y el aviso de "desde ahora podes".
##
## Al llegar la punta NO activa el bloque: te cuelga de su cintura como de un filo
## (BlockLedgeProbe), con todo el agarre de filo — impulso, cuerda que se trepa y se suelta, captura,
## shimmy alrededor del bloque y sus salidas. El bloque se activa como siempre, pegandole; tambien
## estando colgado (ver TraversalBlock._apply_to_player).
##
## No se pinta ni prende luz propia: el bloque ya tiene su cuerpo, su color y su glow. Por eso no
## llama al `_ready` de la base, que pintaria un `Body` fucsia y sumaria otra omni.

var _block: TraversalBlock

func setup(block: TraversalBlock) -> void:
	_block = block

func _ready() -> void:
	add_to_group("arm_interactable")  # PlayerArm me encuentra por aca

## La caja del rombo entero (puntas incluidas): alcanza con que el lock-on la toque.
func world_bounds() -> AABB:
	return _block.world_body_bounds()

func marker_position(from: Vector3) -> Vector3:
	return closest_bounds_point(from) + marker_offset

## El zarpazo del brazo y el aviso salen del nucleo.
func activation_point() -> Vector3:
	return _block.lock_on_aim_point()

## Mientras el bloque exista y sea golpeable. Sin cooldown: colgarse no gasta nada del bloque.
func can_interact() -> bool:
	return _block.can_be_soft_targeted()

func interact(by: Node) -> bool:
	var player := by as Player
	if player == null:
		return false
	player.arm_grab.grab_ledge(BlockLedgeProbe.around(_block, player.global_position))
	interacted.emit(by)
	return true
