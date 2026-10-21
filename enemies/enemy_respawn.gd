class_name EnemyRespawn extends RefCounted
## Respawn de depuración de los enemigos colocados en la escena. Cada EnemyBase se anota en su
## _ready; respawn_all() libera a los que quedan vivos y vuelve a instanciar todos desde su escena,
## en el transform con que aparecieron. Lo dispara el botón de respawn del Player (no la RespawnZone).
##
## Solo cuenta a los enemigos guardados en un .tscn (con owner): los que spawnea código en runtime
## (rifts, sembrador) no tienen un lugar al que volver. Los overrides que el nivel le haga a la
## instancia se pierden: hoy el nivel solo les pone transform.

const META_SLOT := &"enemy_respawn_slot"

class Slot:
	var scene_path: String
	var parent: WeakRef
	var node_name: StringName
	var index: int
	var transform: Transform3D
	var instance: WeakRef

static var _slots: Array[Slot] = []

static func register(enemy: EnemyBase) -> void:
	# La copia respawneada vuelve a pasar por _ready: ya tiene su slot.
	if enemy.has_meta(META_SLOT) or enemy.owner == null or enemy.scene_file_path.is_empty():
		return
	var slot := Slot.new()
	slot.scene_path = enemy.scene_file_path
	slot.parent = weakref(enemy.get_parent())
	slot.node_name = enemy.name
	slot.index = enemy.get_index()
	slot.transform = enemy.transform
	slot.instance = weakref(enemy)
	enemy.set_meta(META_SLOT, true)
	_slots.append(slot)

static func respawn_all() -> void:
	# Los slots de una escena ya descargada se descartan acá.
	_slots.assign(_slots.filter(func(s: Slot) -> bool: return is_instance_valid(s.parent.get_ref())))
	for slot in _slots:
		var parent := slot.parent.get_ref() as Node
		var old := slot.instance.get_ref() as Node
		if is_instance_valid(old) and old.get_parent() == parent:
			# Queda en el árbol hasta liberarse: sacarlo con remove_child deja sus corutinas de
			# ataque esperando physics_frame con get_tree() en null. Renombrarlo libera el nombre.
			old.name = String(old.name) + "_respawned"
			old.queue_free()
		var packed := load(slot.scene_path) as PackedScene
		if packed == null:
			continue
		var enemy := packed.instantiate() as Node3D
		enemy.name = slot.node_name
		enemy.transform = slot.transform
		enemy.set_meta(META_SLOT, true)
		parent.add_child(enemy)
		parent.move_child(enemy, mini(slot.index, parent.get_child_count() - 1))
		slot.instance = weakref(enemy)
