extends BTAction

func _tick(delta: float) -> int:
	if agent != null and agent.has_method("limbo_return_to_zone") and agent.call("limbo_return_to_zone", delta):
		return RUNNING
	return FAILURE
