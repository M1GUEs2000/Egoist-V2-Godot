class_name Sfx extends RefCounted
## Dispara efectos de sonido sueltos. Helper estatico y no autoload: no guarda estado, solo crea un
## AudioStreamPlayer3D en la posicion del que suena y lo libera al terminar.
##
## Que sonido es cada evento vive en `data/sfx_tuning.tres` (SfxTuning), no en quien lo pide: el
## arma no sabe que archivo suena, solo dice "arranque un swing" (`Sfx.play(self, Sfx.Event.SWING)`).

enum Event { SWING, HIT, PARRY, PUSH, SWEET_SPOT, JUMP, DASH, ARM_REACH }

const TUNING: SfxTuning = preload("res://data/sfx_tuning.tres")

## Suena `event` donde esta `source`. Silencio si el evento no tiene sonido asignado en el tuning.
static func play(source: Node, event: Event) -> void:
	match event:
		Event.SWING:
			play_stream(source, TUNING.swing, TUNING.swing_volume_db)
		Event.HIT:
			play_stream(source, TUNING.hit, TUNING.hit_volume_db)
		Event.PARRY:
			play_stream(source, TUNING.parry, TUNING.parry_volume_db)
		Event.PUSH:
			play_stream(source, TUNING.push, TUNING.push_volume_db)
		Event.SWEET_SPOT:
			play_stream(source, TUNING.sweet_spot, TUNING.sweet_spot_volume_db)
		Event.JUMP:
			play_stream(source, TUNING.jump, TUNING.jump_volume_db)
		Event.DASH:
			play_stream(source, TUNING.dash, TUNING.dash_volume_db)
		Event.ARM_REACH:
			play_stream(source, TUNING.arm_reach, TUNING.arm_reach_volume_db)

## Suena `stream` donde esta `source` (o en el origen si no es un Node3D).
static func play_stream(source: Node, stream: AudioStream, volume_db: float) -> void:
	if stream == null or source == null or not source.is_inside_tree():
		return
	var parent := source.get_tree().current_scene
	if parent == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.unit_size = TUNING.unit_size
	player.max_distance = TUNING.max_distance
	player.pitch_scale = 1.0 + randf_range(-TUNING.pitch_variation, TUNING.pitch_variation)
	# Suena aunque el mundo este congelado (hitstop, pausa del sweet spot): el sonido ES el feedback.
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.finished.connect(player.queue_free)
	parent.add_child(player)
	var source_3d := source as Node3D
	if source_3d != null:
		player.global_position = source_3d.global_position
	player.play()
