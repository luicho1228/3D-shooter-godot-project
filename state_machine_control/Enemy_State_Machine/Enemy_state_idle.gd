extends StateBase

func start() -> void:
	#print("Enemy -> Idle")
	pass
func on_physics_process(delta: float) -> void:
	var e := controlled_node as EnemyDemon01
	if e == null:
		return
	if e.target != null:
		#print("Idle sees target -> switching to Chase")
		state_machine.change_to("EnemyStateChase")
		return
	e.decelerate_to_stop(delta)
