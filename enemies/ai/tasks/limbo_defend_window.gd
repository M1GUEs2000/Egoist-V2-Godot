extends BTAction

func _tick(delta: float) -> int:
	if agent != null and agent.has_method("limbo_defend_window") and agent.call("limbo_defend_window", delta):
		return RUNNING
	return FAILURE
