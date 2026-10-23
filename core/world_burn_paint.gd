class_name WorldBurnPaint
## Helper estático: viste las meshes de una pieza con `world_burn.gdshader` para que se BARRA con la
## onda del switch en vez de aparecer y desaparecer de golpe.
##
## Es el mismo trabajo que hace `SpikeWall._apply_world_burn_materials()` —la pieza de referencia—
## pero para cuerpos simples de greybox: una caja, un material, sin contorno rojo ni superficies con
## contrato propio. Existe porque las plataformas ([[MovingPlatform]], `FallingPlatform`) lo necesitan
## igual y palabra por palabra; SpikeWall conserva el suyo, que sabe de los GLB de pinchos.
##
## El color NO se decide acá: sale del material que ya tenía la pieza en su escena. Una plataforma
## sigue siendo del color que le pintaste; el mundo decide dónde existe y cómo la cruza el fuego, no
## de qué color es.

## Valor de `affiliation` en el shader para una pieza que vive en los DOS mundos: no se descarta
## nunca y tampoco enciende filo (no tiene nada que quemar).
const AFFILIATION_BOTH := 2

const BURN_SHADER: Shader = preload("res://visual/world_burn.gdshader")

## Margen en metros que se le suma al radio de la pieza para saber cuándo terminó de cruzarla el
## frente. Mismo criterio (y mismo valor) que `SpikeWall.BURN_FINISH_MARGIN`.
const FINISH_MARGIN := 1.4

## Reemplaza el material de cada superficie por uno de burn y devuelve la lista, para poder seguir
## tocándolos después (emisión, color) sin recrearlos: recrearlos dejaría a `WorldMembership`
## apuntando a materiales viejos y su onda local no barrería nada.
static func apply(target: Node3D, affiliation: int) -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = []
	# find_children no se incluye a si mismo: una malla suelta de nivel ES la pieza.
	var meshes: Array[Node] = target.find_children("*", "MeshInstance3D", true, false)
	if target is MeshInstance3D:
		meshes.push_front(target)
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null or _keeps_own_color(mesh, target):
			continue
		# `material_override` wins over every surface override. Preserve its current look, then
		# release it so the burn material and its `extra_emission` are actually rendered.
		var source_override := mesh.material_override
		mesh.material_override = null
		for surface in mesh.mesh.get_surface_count():
			var source := source_override if source_override != null else mesh.get_active_material(surface)
			var material := _burn_material(source, affiliation)
			mesh.set_surface_override_material(surface, material)
			materials.append(material)
	return materials

## True si la mesh cuelga de una pieza que YA decide su propio color, y por lo tanto no se viste de
## burn. Hoy son los interactuables del Brazo: el fucsia es vocabulario del proyecto —así se reconoce
## lo que el Brazo puede agarrar, esté donde esté— y no una decoración de la pieza que los lleva.
##
## Sin esto, un interruptor pegado a una plataforma pierde su color: el burn le pisa el material, la
## emisión de la plataforma le pinta encima su propio tono y, si la pieza es intermitente, cada
## vuelta lo repinta del color del mundo. El mismo `ArmGrabPoint` se vería de un color en el suelo y
## de otro montado sobre una plataforma.
static func _keeps_own_color(mesh: Node, target: Node) -> bool:
	var node := mesh.get_parent()
	while node != null and node != target:
		if node is ArmInteractable:
			return true
		node = node.get_parent()
	return false

## Repinta sin recrear. Solo lo necesita la pieza intermitente: la de afiliación fija no cambia de
## color nunca.
static func recolor(materials: Array[ShaderMaterial], color: Color) -> void:
	for material in materials:
		material.set_shader_parameter(&"albedo_color", color)

## Emisión propia de la pieza, aparte del filo del burn (ver `extra_emission` en el shader). Es la
## via por la que una plataforma conserva su brillo estando vestida de burn.
static func set_emission(materials: Array[ShaderMaterial], color: Color, energy: float) -> void:
	for material in materials:
		material.set_shader_parameter(&"extra_emission", color)
		material.set_shader_parameter(&"extra_emission_energy", maxf(0.0, energy))

## Radio de la pieza más el margen: `WorldMembership` recibe el switch al cruzar su centro, pero el
## eco del otro mundo tiene que esperar al borde TRASERO del burn o taparía su propio fuego.
static func tail_distance(target: Node3D) -> float:
	var radius := 0.0
	for mesh: MeshInstance3D in target.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var scale := mesh.global_transform.basis.get_scale()
		var bounds := mesh.get_aabb().size
		var scaled := Vector3(bounds.x * absf(scale.x), bounds.y * absf(scale.y), bounds.z * absf(scale.z))
		radius = maxf(radius, scaled.length() * 0.5)
	return radius + FINISH_MARGIN

static func _burn_material(source: Material, affiliation: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BURN_SHADER
	# El nombre viaja: hay piezas que reconocen una superficie por su material (WallImpulseEmit).
	if source != null:
		material.resource_name = source.resource_name
	var color := Color.WHITE
	# Sin textura es greybox: color plano. Con textura (una malla de nivel pintada en Blender) se
	# samplea por las UVs que trae la malla, con su normal si lo tiene.
	var textured := false
	if source is StandardMaterial3D:
		var standard := source as StandardMaterial3D
		material.set_shader_parameter(&"albedo_texture", standard.albedo_texture)
		color = standard.albedo_color
		textured = standard.albedo_texture != null
		if standard.normal_enabled and standard.normal_texture != null:
			material.set_shader_parameter(&"normal_texture", standard.normal_texture)
			material.set_shader_parameter(&"normal_strength", 1.0)
	material.set_shader_parameter(&"affiliation", affiliation)
	material.set_shader_parameter(&"use_flat_color", not textured)
	material.set_shader_parameter(&"albedo_triplanar", false)
	material.set_shader_parameter(&"albedo_color", color)
	return material
