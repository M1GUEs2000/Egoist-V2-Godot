class_name BlockLedgeProbe extends LedgeProbe
## El filo de un TraversalBlock: la CINTURA del rombo, el anillo de su parte mas ancha. Es lo que deja
## que el bloque use el agarre de filo entero de PlayerArmGrab (cuerda, captura, shimmy, salidas) sin
## una sola rama nueva en el motor: para el agarre es un filo mas.
##
## Lo que cambia respecto de un filo detectado en la geometria:
##
## - **No se busca con rayos.** El bloque no tiene colision solida; el anillo sale de su forma
##   (`TraversalBlock.ring_point`), asi que el borde existe aunque no haya pared.
## - **El shimmy da la vuelta entera**: `step_along` camina el anillo por angulo y nunca devuelve null,
##   porque un anillo no tiene extremo.
## - **Nunca esta "abajo"**: un filo de abajo te empuja por encima en vez de colgarte (ver
##   PlayerArmGrab._push_toward_ledge), y arriba del bloque no hay donde pararse.
##
## Lo crea `TraversalBlockArmHandle` cuando llega la cuerda; no lo devuelve el barrido de filos.

var block: TraversalBlock
## Angulo LOCAL del bloque sobre su anillo. Avanzar el angulo avanza `tangent`.
var theta := 0.0

## El filo del bloque del lado de `from`: el punto del anillo que mira hacia ahi.
static func around(target: TraversalBlock, from: Vector3) -> BlockLedgeProbe:
	return at_theta(target, target.ring_theta_toward(from))

static func at_theta(target: TraversalBlock, angle: float) -> BlockLedgeProbe:
	var probe := BlockLedgeProbe.new()
	probe.block = target
	probe.theta = angle
	probe.collider = target
	probe.anchor = target.ring_point(angle)
	var radial := probe.anchor - target.lock_on_aim_point()
	radial.y = 0.0
	probe.outward = radial.normalized() if radial.length_squared() > 0.0001 else Vector3.FORWARD
	# La tangente sale del propio anillo y no de UP x outward: asi apunta siempre hacia donde crece el
	# angulo, y el shimmy no se da vuelta solo al pasar por un vertice del rombo.
	var ahead := target.ring_point(angle + 0.01) - probe.anchor
	ahead.y = 0.0
	probe.tangent = ahead.normalized() if ahead.length_squared() > 0.000001 \
			else Vector3.UP.cross(probe.outward).normalized()
	return probe

## Un paso del shimmy: `distance` metros sobre el anillo. Nunca hay extremo, se da la vuelta entera.
func step_along(_space: PhysicsDirectSpaceState3D, distance: float, _tuning: ArmTuning,
		_exclude: Array[RID]) -> LedgeProbe:
	if is_zero_approx(distance) or not is_instance_valid(block):
		return self
	var radius := Vector2(anchor.x - block.lock_on_aim_point().x,
			anchor.z - block.lock_on_aim_point().z).length()
	return at_theta(block, theta + distance / maxf(0.1, radius))

## Siempre se cuelga: arriba del bloque no hay piso al que pasarle por encima.
func is_below(_feet_y: float, _tuning: ArmTuning) -> bool:
	return false
