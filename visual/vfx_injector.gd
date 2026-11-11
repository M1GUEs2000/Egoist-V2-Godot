class_name VfxInjector
## Contrato compartido para inyectar un vfx_scene (FlipbookVFX, ParticleBurstVFX o Binbun) en
## cualquier sistema. Antes vivia duplicado en PlayerArm (aura + impacto); las armas lo
## reusan igual para el impacto del golpe (WeaponBase). Duck typing: cualquier efecto que
## exponga one_shot/play()/finished (nativos de FlipbookVFX y ParticleBurstVFX) enchufa.

## Instancia `scene` en `parent`, la ubica en `at` (si es Node3D), aplica tinte/escala y la
## arranca one-shot. Se auto-libera al terminar (`finished`) o a los 2s si el efecto no lo emite.
##
## `aim` orienta el efecto: su -Z queda mirando en esa direccion (el tajo de la Espada lo usa para
## encarar la tangente del swing). Vector3.ZERO = sin orientar, que es lo que quiere cualquier
## efecto radial (el impacto del Mazo).
## `duration_scale` estira/encoge la vida del efecto sin tocar la escena compartida: multiplica su
## propiedad `duration` (si expone una) antes de arrancarlo. 1.0 = sin cambios. Util para un llamador
## puntual que necesita mas tiempo de lectura que el resto de los que usan la misma escena (ver
## WeaponBase._spawn_parry_vfx, que pide mas duracion que el resto de VfxTraversalBounce).
## `length_scale` estira el tajo a lo LARGO sin engordarlo, para el escalon del golpe potenciado
## (ver WeaponBase._spawn_hit_vfx). Va aparte de `scale` porque `scale` es uniforme: agranda el largo
## y el GROSOR a la vez, y un tajo mas gordo lee como una mancha en vez de como un corte mas fuerte.
static func spawn_impact(scene: PackedScene, parent: Node, at: Vector3, scale := 1.0,
		tint := false, primary := Color.WHITE, secondary := Color.WHITE, emission := 1.0,
		aim := Vector3.ZERO, duration_scale := 1.0, length_scale := 1.0) -> void:
	_spawn_impact_internal(scene, parent, at, scale, tint, primary, secondary, emission,
			aim, duration_scale, length_scale, false)

## Variante para reutilizar la FORMA de un efecto autorado reemplazando por completo su paleta.
## El spawn normal conserva su firma y su multiplicación de color para no alterar armas existentes.
## `aim` orienta los efectos que no son billboard (el estallido de traversal), igual que en spawn_impact.
static func spawn_impact_recolored(scene: PackedScene, parent: Node, at: Vector3, scale: float,
		primary: Color, secondary: Color, emission: float, aim := Vector3.ZERO,
		duration_override := 0.0) -> Node:
	return _spawn_impact_internal(scene, parent, at, scale, true, primary, secondary, emission,
			aim, 1.0, 1.0, true, duration_override)

static func _spawn_impact_internal(scene: PackedScene, parent: Node, at: Vector3, scale: float,
		tint: bool, primary: Color, secondary: Color, emission: float, aim: Vector3,
		duration_scale: float, length_scale: float, replace_colors: bool,
		duration_override := 0.0) -> Node:
	if scene == null or parent == null:
		return null
	var vfx := scene.instantiate()
	parent.add_child(vfx)
	if vfx is Node3D:
		var n := vfx as Node3D
		n.global_position = at
		_aim_at(n, at, aim)
		# La escala va DESPUES del look_at: look_at reconstruye la basis ortonormal y se la comeria.
		n.scale = Vector3.ONE * scale
	if replace_colors and "replace_colors" in vfx:
		vfx.set("replace_colors", true)
	apply_look(vfx, tint, primary, secondary, emission)
	if replace_colors and "core_tint" in vfx:
		vfx.set("core_tint", secondary)
	if duration_override > 0.0 and "duration" in vfx:
		vfx.set("duration", duration_override)
	if duration_scale != 1.0 and "duration" in vfx:
		vfx.set("duration", float(vfx.get("duration")) * duration_scale)
	# `slash_width` es el eje del LARGO del tajo, no su grosor: en el shader la Y del nodo escala
	# `across` y `p.y` es el largo (ver vfx_slash_impact.gdshader). Estirar por aca conserva el filo
	# fino —el grosor lo pone la X, que no se toca— asi que el golpe se alarga en vez de engordar.
	# Un efecto sin tajo (el impacto del Mazo) no tiene la propiedad y se queda igual.
	if length_scale != 1.0 and "slash_width" in vfx:
		vfx.set("slash_width", float(vfx.get("slash_width")) * length_scale)
	play(vfx, false)
	if vfx.has_signal("finished"):
		vfx.connect("finished", vfx.queue_free, CONNECT_ONE_SHOT)
	else:
		parent.get_tree().create_timer(2.0).timeout.connect(vfx.queue_free)
	return vfx

## Encara el efecto en `aim` sin dejar que un up paralelo a la direccion mande un look_at invalido
## (pasa con un golpe vertical: la tangente es casi Y). En ese caso se usa otro up: el efecto gira
## sobre su eje, que es justo lo que no importa cuando el eje ya es el correcto.
static func _aim_at(node: Node3D, at: Vector3, aim: Vector3) -> void:
	if aim.length_squared() < 0.000001:
		return
	var dir := aim.normalized()
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD
	node.look_at(at + dir, up)

## Caja de lo que se VE de `host`, en mundo: se recorren sus MeshInstance3D visibles y se unen sus
## AABB. Es la referencia correcta para ubicar un impacto — la capsula de fisica es un cilindro fijo
## y el hurtbox es generoso por feel, asi que ninguno de los dos dice donde esta el cuerpo de verdad.
## Incluye la pose del maniqui y deja fuera el ragdoll (oculto) y los emisores de particulas.
##
## Sin ninguna mesh (una pared) devuelve un punto en `fallback`, que degrada al comportamiento viejo.
## No se cachea: la caja se mueve con el enemigo y un impacto es un evento suelto, no corre por frame.
static func visible_bounds(host: Node3D, fallback: Vector3) -> AABB:
	if host == null:
		return AABB(fallback, Vector3.ZERO)
	var bounds := AABB()
	var found := false
	for node: Node in host.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null or not mesh_node.is_visible_in_tree():
			continue
		var box := mesh_node.global_transform * mesh_node.get_aabb()
		bounds = box if not found else bounds.merge(box)
		found = true
	if not found:
		return AABB(fallback, Vector3.ZERO)
	return bounds

## Mete `point` adentro de `bounds` por el eje que haga falta. El contacto crudo —la hoja, o el
## proyectil— puede quedar lejos del cuerpo cuando el golpe entro por el borde generoso del hurtbox,
## y sin recortarlo el efecto sale AL LADO del enemigo en vez de encima.
static func clamp_to_bounds(point: Vector3, bounds: AABB) -> Vector3:
	return Vector3(
			clampf(point.x, bounds.position.x, bounds.end.x),
			clampf(point.y, bounds.position.y, bounds.end.y),
			clampf(point.z, bounds.position.z, bounds.end.z))

## loop=true = permanente (aura); false = one-shot (impacto).
static func play(vfx: Node, loop: bool) -> void:
	if "one_shot" in vfx:
		vfx.set("one_shot", not loop)
	if vfx.has_method("play"):
		vfx.call("play")

## Pinta el VFX con colores propios (solo si tint esta activo y el efecto expone esas props).
static func apply_look(vfx: Node, tint: bool, primary: Color, secondary: Color,
		emission: float) -> void:
	if not tint:
		return
	# Efectos Binbun (fuego/portal): reemplazan color.
	if "primary_color" in vfx:
		vfx.set("primary_color", primary)
	if "secondary_color" in vfx:
		vfx.set("secondary_color", secondary)
	if "emission" in vfx:
		vfx.set("emission", emission)
	# Flipbooks/particulas Brackeys (FlipbookVFX, ParticleBurstVFX): tinte + brillo.
	if "tint_color" in vfx:
		vfx.set("tint_color", primary)
	# El impacto de la Espada tiene DOS colores (filo + panza del tajo, ver VfxSwordImpact) y el
	# degrade entre ellos es lo que le da temperatura al corte: tintar solo el filo deja la panza en
	# el tomate de la escena y el efecto sale a dos temperaturas. Es el mismo rol que `secondary` ya
	# cumple en los efectos Binbun, con otro nombre — por eso lee del mismo parametro y no de uno
	# nuevo. Un efecto sin panza (el Mazo) simplemente no tiene la propiedad y no se entera.
	if "fringe_color" in vfx:
		vfx.set("fringe_color", secondary)
	if "brightness" in vfx:
		vfx.set("brightness", emission)
