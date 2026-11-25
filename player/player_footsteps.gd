class_name PlayerFootsteps extends Node
## Sonido de pasos del Player: uno cada `footstep_stride` metros de avance sobre piso solido. Sobre el
## cesped del Terrain3D suena `footsteps_grass`; sobre cualquier otra cosa, `footsteps_concrete`. Cada
## paso sortea un archivo de la lista sin repetir el anterior.
##
## El cesped se decide por el PISO que se esta pisando: el collider es un Terrain3D y la ladera no es
## tan empinada como para ser roca (`grass_min_floor_normal_y`, el mismo corte que pinta roca en el
## suelo de nivel_6). Las ruinas y plataformas apoyadas encima del terreno son otro collider: concreto.
##
## El wall slide tambien pisa: es un wall run, asi que pegado al muro (SLIDE / IMPULSE, no la pausa del
## rebote ni el columpio) suenan pasos de concreto por la distancia recorrida sobre la pared.

var _body: Player
var _distance := 0.0
var _last_index := -1

func setup(body: Player) -> void:
	_body = body

func _physics_process(delta: float) -> void:
	if _body == null:
		return
	var tuning := Sfx.TUNING
	var on_wall := _is_wall_running()
	var speed := _body.velocity.length() if on_wall \
			else Vector2(_body.velocity.x, _body.velocity.z).length()
	if (not on_wall and not World.on_solid_floor(_body)) or speed < tuning.footstep_min_speed:
		# Al frenar o despegar el acumulador vuelve a cero: el primer paso al arrancar o aterrizar
		# sale tras un tranco entero, no en el primer frame.
		_distance = 0.0
		return
	_distance += speed * World.unscaled_delta(delta)
	if _distance < tuning.footstep_stride:
		return
	_distance = 0.0
	var grass := not on_wall and _on_grass(tuning)
	var pool := tuning.footsteps_grass if grass else tuning.footsteps_concrete
	Sfx.play_stream(_body, _pick(pool), tuning.footstep_volume_db)

func _is_wall_running() -> bool:
	var wall := _body.wall_slide
	return wall != null and (wall.state == PlayerWallSlide.State.SLIDE \
			or wall.state == PlayerWallSlide.State.IMPULSE)

func _on_grass(tuning: SfxTuning) -> bool:
	if _body.get_floor_normal().y < tuning.grass_min_floor_normal_y:
		return false
	for i in _body.get_slide_collision_count():
		var collision := _body.get_slide_collision(i)
		if collision == null or collision.get_normal().y <= 0.5:
			continue
		# En juego el cuerpo de colision del terreno se reporta como el propio Terrain3D; con la
		# colision de editor es un StaticBody3D hijo suyo.
		var collider := collision.get_collider()
		if collider is Terrain3D or (collider is Node and (collider as Node).get_parent() is Terrain3D):
			return true
	return false

func _pick(pool: Array[AudioStream]) -> AudioStream:
	if pool.is_empty():
		return null
	if pool.size() == 1:
		return pool[0]
	if _last_index >= pool.size():
		_last_index = -1
	var index := randi() % (pool.size() - 1)
	if index >= _last_index and _last_index >= 0:
		index += 1  # salta el anterior: nunca el mismo archivo dos pasos seguidos
	_last_index = index
	return pool[index]
