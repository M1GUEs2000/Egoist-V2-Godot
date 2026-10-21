@tool
## @tool porque WorldMembership y otros scripts de editor consultan sus static vars
## (colors_tuning, visual_tuning): en un script sin @tool los inicializadores de static var
## NO corren en el editor y quedan en null (los const sí resuelven). World es solo enums,
## constantes y funciones estáticas, así que correr en el editor no tiene efectos secundarios.
class_name World
## Enums y constantes base (ex WorldState.cs) + capas de física del proyecto.

enum Kind { LIVING, DEAD }
enum Slot { X, Y }

# Capas de física 3D (bits). Los scripts las setean por código en _ready —
# nada de configurarlas a mano en el editor (menos cosas que se desconfiguran).
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ENEMY := 4
const LAYER_HURTBOX := 8
## Solo tapa la VISTA, no el paso. La usa la geometria decorativa que tiene que abrir el
## agujero de CameraOcclusionFade sin volverse solida: el mask del jugador no la incluye,
## asi que se le puede caminar a traves mientras el raycast de oclusion si la ve.
const LAYER_OCCLUDER := 16
## Hoja de un enemigo con su ventana de parry abierta (ver Hitbox.set_parryable). Solo la buscan las
## hojas que parrean: chocar contra ella cuenta como parry igual que pegarle al cuerpo.
const LAYER_PARRY := 32

## Tiempo que tarda en subir un launch (jugador y enemigos comparten el mismo feel).
const LAUNCH_RISE_TIME := 0.15

# ---- Convención de color de los mundos (greybox, hasta que haya arte) ----
## NARANJA = vivo, MORADO = muerto. Regla del proyecto: toda pieza que exista en los dos
## mundos se tiñe desde acá y NO hardcodea el color en su .tscn — el día que cambie la
## paleta, cambia en un solo lugar. Ver bóveda Gameplay/Traversal.
## Los colores de MUNDO y los de FEATURE de traversal son independientes: una feature nunca
## reusa un color de mundo, o choca con el bloque de world switch que apunta a ese mundo.
## Tuneable en el inspector: data/world_colors_tuning.tres (WorldColorsTuning).
static var colors_tuning: WorldColorsTuning = preload("res://data/world_colors_tuning.tres")
## Colores de PRESENTACION que no salen de la afiliacion de mundo ni de un arma (hoy: el azul del
## meter en el HUD). Mismo patron que colors_tuning, otro recurso porque WorldColorsTuning es solo
## vivo/muerto. Tuneable en el inspector: data/visual_tuning.tres (VisualTuning).
static var visual_tuning: VisualTuning = preload("res://data/visual_tuning.tres")
## Launch/bump tiene color PROPIO (rojo), NO el del mundo vivo. Si usara COLOR_LIVING
## chocaría con el bloque de world switch al vivo (que ya usa el color del mundo destino).
const COLOR_TRAVERSAL_LAUNCH := Color(0.9, 0.1, 0.08)
const COLOR_TRAVERSAL_LAUNCH_EMISSION := Color(0.7, 0.05, 0.03)
## Verde de TRAVERSAL. Lo hablan el dash, el bloque verde, el burst del doble salto, la estela y el
## humo del sprint, los iconos de dodge del HUD y las siluetas de traversal (ver Afterimages).
## Paso de un verde bosque (0.1, 0.85, 0.25) a lima neon #C1FE1A el 2026-08-14: el bosque se perdia
## contra el cesped, y el lima es el unico verde que sobrevive sobre el.
const COLOR_TRAVERSAL_DASH := Color(0.75686276, 0.99607843, 0.101960786)
const COLOR_TRAVERSAL_DASH_EMISSION := Color(0.5764706, 0.75686276, 0.078431375)
const COLOR_TRAVERSAL_METER := Color(0.15, 0.85, 1.0)
const COLOR_TRAVERSAL_METER_EMISSION := Color(0.05, 0.55, 0.85)
const COLOR_TRAVERSAL_CURSE := Color(1.0, 0.85, 0.1)
const COLOR_TRAVERSAL_CURSE_EMISSION := Color(1.0, 0.65, 0.05)
## Fucsia de INTERACCION con el Brazo (ver ArmInteractable). Es el mismo tono que ya usa el bloque
## de world switch cuando apunta al mundo vivo, a proposito: el fucsia ya se lee como "esto responde
## al brazo" en pantalla. No lo hablan ni el dash ni el launch ni el meter.
const COLOR_ARM_INTERACT := Color(0.93333334, 0.0, 0.3529412)
const COLOR_ARM_INTERACT_EMISSION := Color(0.7411765, 0.0, 0.2784314)

# ---- Texturas prototipo por afiliacion (V2, greybox de Structures, pack CC0 Kenney) ----
## DEJADO DE USAR (2026-08-08): las piezas de Structures y el GridMap ahora se pintan con color
## plano (ver "Prototipo V3" mas abajo). Se mantiene el pack y prototype_material() intactos, sin
## consumidores, por si hace falta volver atras — no borrar sin decision explicita.
## NARANJA = vivo, MORADO = muerto (ver COLOR_LIVING/COLOR_DEAD arriba); LIGHT = pieza en ambos
## mundos; VERDE = pieza sin WorldMembership (no tiene afiliacion).
# texture_09 = relleno sólido del color + líneas de grilla. Las variantes _01/_02/_11 son
# "contorno de color con relleno BLANCO": sobre una cara grande se ven casi blancas.
const PROTOTYPE_TEXTURE_LIVING: Texture2D = preload("res://assets/textures/kenney_prototype-textures/PNG/Orange/texture_09.png")
const PROTOTYPE_TEXTURE_DEAD: Texture2D = preload("res://assets/textures/kenney_prototype-textures/PNG/Purple/texture_09.png")
# Light no sigue la numeracion de los colores: su _09 es relleno BLANCO (se ve casi sin
# pintar). _07 es el gris solido claro con grilla, el que lee como pieza neutra de "ambos".
const PROTOTYPE_TEXTURE_BOTH: Texture2D = preload("res://assets/textures/kenney_prototype-textures/PNG/Light/texture_07.png")
const PROTOTYPE_TEXTURE_NONE: Texture2D = preload("res://assets/textures/kenney_prototype-textures/PNG/Green/texture_09.png")

## Material greybox V2 para una pieza de Structures a partir de una textura prototipo de arriba.
## Triplanar porque las piezas del pack modular no traen UVs pensadas para esta grilla.
## Sin consumidores desde que existe prototype_material_v3(); se deja intacta (ver nota arriba).
static func prototype_material(texture: Texture2D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.uv1_triplanar = true
	return material

## Look 3D pixel art (WIP H3, ver visual/pixel_art/README.md): luz direccional cuantizada en
## bandas + rim en luces puntuales. GridMapWorldBurn NO lo usa — su propio shader ya integra un
## toon lighting equivalente con el efecto de quemado del world switch.
const PIXEL_TOON_SHADER: Shader = preload("res://visual/pixel_art/shaders/pixel_toon.gdshader")
## 1x1 blanco: pixel_toon.gdshader multiplica ALBEDO por su albedo_texture, y las piezas de
## color plano no traen ninguna — sin esto el sampler quedaria sin asignar.
static var _white_pixel: ImageTexture = _make_white_pixel()

static func _make_white_pixel() -> ImageTexture:
	var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)

## Material greybox V3 para una pieza de Structures: color plano tuneable (WorldColorsTuning)
## con el look pixel_toon, en vez de la textura Kenney triplanar de prototype_material().
## Consumidores: WorldMembership, PrototypeDefaultPaint.
static func prototype_material_v3(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PIXEL_TOON_SHADER
	material.set_shader_parameter("albedo_color", color)
	material.set_shader_parameter("albedo_texture", _white_pixel)
	# Mismos valores que los materiales pixel_toon a mano de test_scene.tscn (piso/bloques/
	# plataformas): sobre todo rim_light_boost, MUY por debajo del default del shader (5.0 = 600%,
	# ilegible) — sin esto estas piezas rompen contra el resto del greybox pixel art.
	material.set_shader_parameter("toon_steps", 4)
	material.set_shader_parameter("light_dither_steps", 8)
	material.set_shader_parameter("light_dither_pixel_size", 1.0)
	# Trama de la luz: mismos valores que el grupo "Luz pixel art" de GridMapWorldBurn. Si se tunean
	# alla hay que tunearlos aca, o una pieza suelta y el tile del GridMap a su lado ditherean
	# distinto en el mismo frame — exactamente el problema que motivo el include compartido.
	material.set_shader_parameter("light_dither_pattern", 0)
	# Halftone apagado, igual que el default del shader: se enciende desde el GridMap para probarlo
	# y, si convence, se sube aca al mismo valor para que las piezas sueltas no queden atras.
	material.set_shader_parameter("pattern_blend", 0.0)
	material.set_shader_parameter("pattern_tiling", 32.0)
	material.set_shader_parameter("pattern_amount", 0.5)
	material.set_shader_parameter("pattern_smoothness", 0.5)
	material.set_shader_parameter("pattern_uv_mode", 1)
	material.set_shader_parameter("rim_light_boost", 0.3)
	material.set_shader_parameter("rim_light_power", 2.0)
	material.set_shader_parameter("cloud_shadow_strength", 0.3)
	return material

## Pinta TODAS las superficies de cada MeshInstance3D bajo `root` con `material`. OJO:
## `surface_override_material` es indexada, no una propiedad asignable directo — se escribe
## con set_surface_override_material(idx, mat). `owned=false` para que tambien encuentre los
## meshes de cuerpos instanciados por codigo (sin owner), no solo los guardados en el .tscn.
static func paint_all_surfaces(root: Node, material: Material) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(surface, material)

## Estallido one-shot de motas de un color, en `position` global. Se cuelga de `host` (que debe
## estar en el arbol) y se libera solo al terminar. Motas unshaded + billboard + additive: puro
## color que suma luz. Lo usan el bloque de traversal al golpearlo y el bop de salida del dash
## verde (ver TraversalBlock y PlayerDash). Nacen en la SUPERFICIE de una esfera de `radius` (no
## en el centro) y salen disparadas derecho hacia afuera desde ahi (velocidad radial): asi el
## estallido lee como que sale de los filos/cara del cuerpo, no de un punto interno.
static func spawn_color_burst(host: Node, position: Vector3, color: Color, emission: Color,
		amount: int, speed: float, gravity: float, lifetime: float, size: float,
		radius := 0.4) -> void:
	if host == null or amount <= 0:
		return
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 1.0  # todas las motas salen en el mismo frame = estallido
	particles.amount = amount
	particles.lifetime = lifetime
	particles.local_coords = false

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	process.emission_sphere_radius = radius
	# Sin direction/spread ni initial_velocity: la velocidad radial usa el vector centro->punto
	# de nacimiento de cada mota (su posicion en la superficie), asi que cada una sale recta
	# hacia afuera desde donde nacio en vez de una direccion aleatoria compartida.
	process.radial_velocity_min = speed * 0.4
	process.radial_velocity_max = speed
	process.gravity = Vector3(0.0, -gravity, 0.0)
	process.scale_min = 0.6
	process.scale_max = 1.0
	particles.process_material = process

	particles.draw_pass_1 = make_mote_mesh(color, emission, size)

	host.add_child(particles)
	particles.global_position = position
	particles.emitting = true
	particles.finished.connect(particles.queue_free)  # one_shot no se libera solo

## Emisor CONTINUO de las MISMAS motas que el estallido, para colgar de cualquier nodo y
## prender/apagar con `emitting` (no se libera solo: es del nodo que lo cuelga). Las motas
## nacen en una esfera de `radius` y suben flotando a `rise_speed` m/s, sin gravedad.
## Lo usa el aura de la ventana de sweet spot en la hoja (ver WeaponBase).
static func make_color_motes(color: Color, emission: Color, amount: int, lifetime: float,
		size: float, radius: float, rise_speed: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.amount = maxi(1, amount)
	particles.lifetime = lifetime
	particles.local_coords = false  # las motas quedan atras: la hoja deja estela al moverse

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = radius
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 25.0
	process.initial_velocity_min = rise_speed * 0.3
	process.initial_velocity_max = rise_speed
	process.gravity = Vector3.ZERO
	process.scale_min = 0.6
	process.scale_max = 1.0
	particles.process_material = process

	particles.draw_pass_1 = make_mote_mesh(color, emission, size)
	return particles

## Una mota: quad unshaded + billboard + additive, puro color que suma luz. Es la receta
## visual compartida por el estallido de los bloques de traversal y los emisores continuos.
## `fade_over_life` prende vertex_color_use_as_albedo para que el color_ramp del
## ParticleProcessMaterial pueda pisar el alpha por mota a lo largo de su vida (ver
## spawn_trailing_burst); sin esto el color_ramp no tiene efecto visual.
static func make_mote_mesh(color: Color, emission: Color, size: float, fade_over_life := false) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.emission_enabled = true
	material.emission = emission
	material.albedo_color = color
	if fade_over_life:
		material.vertex_color_use_as_albedo = true
	mesh.material = material
	return mesh

## Estela: motas que nacen continuamente en los pies de `follow` mientras dura `duration`, y
## quedan ATRAS en el mundo (local_coords=false, misma receta que make_color_motes) en vez de
## viajar pegadas al jugador — asi se ve como una estela que lo sigue, no como un aura rigida.
## Cada mota se apaga sola via color_ramp (alpha 1 -> 0 a lo largo de su vida). Lo usa el
## estallido verde del doble salto (ver Player._burst_double_jump).
static func spawn_trail_burst(follow: Node3D, local_offset: Vector3, color: Color, emission: Color,
		amount: int, speed: float, gravity: float, duration: float, size: float) -> void:
	if follow == null or amount <= 0 or duration <= 0.0:
		return
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = false
	particles.amount = amount
	particles.lifetime = duration
	particles.local_coords = false  # las motas quedan atras: forman la estela al moverse el jugador

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.15
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 50.0
	process.initial_velocity_min = speed * 0.3
	process.initial_velocity_max = speed
	process.gravity = Vector3(0.0, -gravity, 0.0)
	process.scale_min = 0.6
	process.scale_max = 1.0
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.0)])
	var fade_ramp := GradientTexture1D.new()
	fade_ramp.gradient = fade
	process.color_ramp = fade_ramp
	particles.process_material = process

	particles.draw_pass_1 = make_mote_mesh(color, emission, size, true)

	follow.add_child(particles)
	particles.position = local_offset
	particles.emitting = true

	# No es one_shot (necesitamos emision continua durante `duration`, no un estallido), asi que
	# se apaga y libera con timers: corta la emision al cumplirse `duration`, y libera el nodo
	# una vida despues para dar tiempo a que la ultima mota emitida termine de desvanecerse.
	var tree := follow.get_tree()
	if tree == null:
		return
	tree.create_timer(duration).timeout.connect(func():
		if not is_instance_valid(particles):
			return
		particles.emitting = false
		tree.create_timer(duration).timeout.connect(func():
			if is_instance_valid(particles):
				particles.queue_free()
		)
	)

## Color base de una pieza segun el mundo al que pertenece.
static func world_color(kind: Kind) -> Color:
	return colors_tuning.living if kind == Kind.LIVING else colors_tuning.dead

## Color de emision (glow) para el mismo mundo.
static func world_emission(kind: Kind) -> Color:
	return colors_tuning.living_emission if kind == Kind.LIVING else colors_tuning.dead_emission

static func opposite_world(kind: Kind) -> Kind:
	return Kind.DEAD if kind == Kind.LIVING else Kind.LIVING

# ---- Relojes: el del mundo y el del Player (camara lenta) ----
# La camara lenta (GameManager.slow_world) frena TODO menos al Player, asi que hay dos relojes:
# `now()` es el del MUNDO y avanza a `Engine.time_scale`; `real_now()` no se frena y es el del Player
# y de lo que el jugador mira (camara, HUD). Un timestamp se compara siempre contra el MISMO reloj con
# el que se escribio: mezclarlos desfasa todo lo que cruce una camara lenta. Sin camara lenta los dos
# dan lo mismo.
#
# El HITSTOP (GameManager.hit_stop) es la excepcion: frena a TODOS, Player incluido. Por eso
# `Engine.time_scale` es el producto de las dos escalas, y el reloj del Player avanza solo a la del
# hitstop. Fuera de un hitstop `real_now()` es el tiempo real de siempre.
static var _world_clock_base := 0.0
static var _world_clock_base_ticks := 0
static var _player_clock_base := 0.0
static var _player_clock_base_ticks := 0
## Escala de la camara lenta (frena al mundo) y del hitstop (frena a todos).
static var _slow_scale := 1.0
static var _hitstop_scale := 1.0

## Reloj del MUNDO en segundos (equivale a Time.time de Unity): se frena con la camara lenta.
static func now() -> float:
	return _world_clock_base \
			+ (Time.get_ticks_usec() - _world_clock_base_ticks) / 1000000.0 * Engine.time_scale

## Reloj del Player en segundos: la camara lenta no lo frena, el hitstop si.
static func real_now() -> float:
	return _player_clock_base \
			+ (Time.get_ticks_usec() - _player_clock_base_ticks) / 1000000.0 * _hitstop_scale

## El reloj que le toca a `node`: el real si la camara lenta no lo frena, el del mundo si no. Lo usan
## los componentes compartidos entre Player y enemigos (runner de ataques, Floater, Poise).
static func now_for(node: Object) -> float:
	return real_now() if is_time_exempt(node) else now()

## La camara lenta frena a todos menos al Player.
static func is_time_exempt(node: Object) -> bool:
	return node is Player

## Escala de la CAMARA LENTA (la pone GameManager.slow_world). No toca al Player.
static func set_time_scale(scale: float) -> void:
	_set_scales(maxf(scale, 0.01), _hitstop_scale)

## Escala del HITSTOP (la anima GameManager.hit_stop). Frena tambien al Player.
static func set_hitstop_scale(scale: float) -> void:
	_set_scales(_slow_scale, maxf(scale, 0.01))

## Escala de la camara lenta sola, sin el hitstop: la lee el filtro que la acompaña.
static func slow_scale() -> float:
	return _slow_scale

## Unica puerta a `Engine.time_scale`: re-basa los dos relojes en el instante del cambio para que no
## salten, solo cambien de ritmo.
static func _set_scales(slow: float, hitstop: float) -> void:
	# Igualdad exacta, no aproximada: la rampa de salida pasa por 0.9999997 y el 1.0 final tiene que
	# escribirse igual, o el mundo queda apenas frenado para siempre.
	if slow == _slow_scale and hitstop == _hitstop_scale:
		return
	_world_clock_base = now()
	_world_clock_base_ticks = Time.get_ticks_usec()
	_player_clock_base = real_now()
	_player_clock_base_ticks = _world_clock_base_ticks
	_slow_scale = slow
	_hitstop_scale = hitstop
	Engine.time_scale = maxf(slow * hitstop, 0.0001)

## Espera `seconds` del reloj del PLAYER: la camara lenta no la estira, el hitstop si. Es lo que
## necesita la rutina de un ataque del Player — un timer con ignore_time_scale corre en tiempo real y
## seguiria avanzando el combo (ventanas de dano, de cancel, de buffer) con el cuerpo congelado por
## el hitstop. Corre tambien con el arbol en pausa, como esos timers.
static func wait_player_seconds(tree: SceneTree, seconds: float) -> void:
	var until := real_now() + seconds
	while real_now() < until:
		await tree.process_frame

## Cuanto mas rapido que el mundo corre el Player: deshace la camara lenta, conserva el hitstop.
static func _player_time_ratio() -> float:
	return _hitstop_scale / Engine.time_scale if Engine.time_scale > 0.0 else 1.0

## Delta al ritmo del Player: deshace la camara lenta que Godot ya le aplico al delta de todos (el
## hitstop queda aplicado). Lo usa todo lo que corre al ritmo del Player.
static func unscaled_delta(delta: float) -> float:
	return delta * _player_time_ratio()

## `move_and_slide` que respeta la camara lenta. Godot integra con el delta de fisica ESCALADO, asi que
## a un cuerpo exento (el Player) se le multiplica la velocidad por la inversa de la escala durante el
## move y se le devuelve despues: recorre lo mismo que a velocidad normal. Los demas pasan derecho.
static func move_and_slide(body: CharacterBody3D) -> bool:
	var compensation := _player_time_ratio()
	if not is_time_exempt(body) or compensation == 1.0:
		return body.move_and_slide()
	body.velocity *= compensation
	var collided := body.move_and_slide()
	body.velocity /= compensation
	return collided

## Un CharacterBody3D está apoyado en SUELO REAL (LAYER_WORLD), no sobre otro personaje. Godot
## reporta is_on_floor() en true también cuando un cuerpo queda parado sobre la cápsula de otro
## (jugador sobre enemigo o viceversa): eso NO debe contar como suelo, o los humanoides se apilan
## y rompen el combate. Se llama DESPUÉS de move_and_slide(); si el único contacto de piso es un
## personaje, devuelve false para que el cuerpo siga cayendo y resbale por la cápsula. Un contacto
## de piso real (aunque además toque a un personaje al costado) igual cuenta como suelo.
static func on_solid_floor(body: CharacterBody3D) -> bool:
	if body == null or not body.is_on_floor():
		return false
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		if collision == null:
			continue
		if collision.get_normal().dot(body.up_direction) < 0.5:
			continue  # contacto de pared/techo, no de piso
		# ponytail: sin tipar a propósito. GridMap expone collision_layer pero NO hereda de
		# CollisionObject3D, así que castearlo lo descarta y un piso de GridMap deja de contar
		# como suelo (el jugador queda flotando en pose aérea). No re-agregar el tipo.
		var collider = collision.get_collider()
		if collider != null and (collider.collision_layer & LAYER_WORLD) != 0:
			return true
	# Lista vacía no es "no hay piso", es "no hay dato": bajando una rampa move_and_slide termina el
	# frame despegado y no registra NINGUNA colisión — el piso lo vuelve a poner apply_floor_snap, que
	# no deja entrada. Godot ya confirmó is_on_floor() arriba, y estar parado sobre un personaje SIEMPRE
	# deja colisión (la gravedad lo apoya), así que sin colisiones el apoyo es suelo real.
	return body.get_slide_collision_count() == 0

## Velocidad horizontal (m/s) con que dos humanoides apilados se despegan. Un cuerpo centrado justo
## sobre la cápsula de otro tiene contacto puramente vertical: la gravedad no lo desliza (no hay
## componente lateral) y quedaría en equilibrio para siempre. Este empuje lo saca a un lado. Subir
## para que se despeguen más rápido; bajar para que resbalen más despacio.
const CHARACTER_UNSTACK_SPEED := 6.0

## Empuje horizontal para sacar a `body` de ENCIMA de otro personaje. Solo actúa sobre el cuerpo de
## arriba (el que no tiene suelo real): el de abajo está firme y no debe patinar. La dirección es la
## componente lateral de la normal de contacto; si el apilado está perfectamente centrado no hay
## lado natural y elige uno al azar. Devuelve ZERO si no está apilado. Se llama DESPUÉS de
## move_and_slide(). Ver on_solid_floor() (la regla hermana que evita que se apilen como suelo).
static func character_unstack_velocity(body: CharacterBody3D, speed: float) -> Vector3:
	if body == null or on_solid_floor(body):
		return Vector3.ZERO
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		if collision == null:
			continue
		var normal := collision.get_normal()
		if normal.dot(body.up_direction) < 0.7:
			continue  # solo cuenta estar PARADO sobre algo (contacto tipo piso), no un roce lateral
		var collider := collision.get_collider() as CollisionObject3D
		if collider == null or (collider.collision_layer & (LAYER_PLAYER | LAYER_ENEMY)) == 0:
			continue
		var flat := Vector3(normal.x, 0.0, normal.z)
		if flat.length_squared() < 0.0001:
			var angle := randf() * TAU  # centrado perfecto: sin lado natural, sale a uno random
			flat = Vector3(cos(angle), 0.0, sin(angle))
		return flat.normalized() * speed
	return Vector3.ZERO

## Primer hermano de `node` que sea instancia de `type` (class_name o clase nativa),
## o null. Único punto para el cableado "módulo hijo busca a su módulo hermano".
static func find_sibling(node: Node, type: Variant) -> Node:
	for sibling in node.get_parent().get_children():
		if sibling != node and is_instance_of(sibling, type):
			return sibling
	return null
