extends StateBase

var e = null
func start() -> void:
	pass
	
func on_physics_process(delta: float) -> void:
	e = controlled_node as EnemyDemon01
	if e == null:
		return
	if(e.is_attacking == true):
		var target = e.targetDirTemp
		#e.rotate_towards(target,delta)
		e._attack(delta)
	else :
		e.playback.travel("Enemy_locomotion")
		state_machine.change_to("EnemyStateIdle")
	
	if(e.is_attacking == false and e.target == null):
		state_machine.change_to("EnemyStateIdle")
	if(e.is_attacking == false and e.target != null):
		state_machine.change_to("EnemyStateChase")
	#if e.hitbox.disabled == false:
	#	print("hitbox is enable: ", e.hitbox.disabled)
