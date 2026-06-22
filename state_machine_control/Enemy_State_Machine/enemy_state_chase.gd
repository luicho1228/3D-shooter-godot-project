extends StateBase

func start() -> void:
	#print("Enemy -> Chase")
	pass
func on_physics_process(delta: float) -> void:
	var e := controlled_node as EnemyDemon01
	if e == null:
		return
	if e.target == null:
		state_machine.change_to("EnemyStateIdle")
		return
	if e.is_attacking == true:
		state_machine.change_to("EnemyStateAttack")
	e.follow_target(delta)
