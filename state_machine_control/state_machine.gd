class_name StateMachine extends Node

@onready var controlled_node: Node = get_parent()
@export var default_state: StateBase
var current_state:StateBase = null

func _ready():
	call_deferred("_state_default_start")

func _state_default_start() -> void:
	if default_state == null:
		push_error("StateMachine: default_state is not set.")
		return
	current_state = default_state
	_state_start()

func _state_start() -> void:
	current_state.controlled_node = controlled_node
	current_state.state_machine = self
	current_state.start()
	
func change_to(new_state: String) -> void:
	if current_state and current_state.has_method("end"):
		current_state.end()

	var next := get_node_or_null(new_state) as StateBase
	if next == null:
		push_error("StateMachine: Can't find state node: " + new_state)
		push_error("Children: " + str(get_children()))
		return

	current_state = next
	_state_start()
	
func _process(delta: float) -> void:
	if current_state and current_state.has_method("on_process"):
		current_state.on_process(delta)
func _physics_process(delta: float) -> void:
	if current_state and current_state.has_method("on_physics_process"):
		current_state.on_physics_process(delta)
func _input(event: InputEvent) -> void:
	if current_state and current_state.has_method("on_input"):
		current_state.on_input(event)
func _unhandled_input(event: InputEvent) -> void:
	if current_state and current_state.has_method("on_unhandled_input"):
		current_state.on_unhandled_input(event)
func _unhandled_key_input(event: InputEvent) -> void:
	if current_state and current_state.has_method("on_unhandled_key_input"):
		current_state.on_unhandled_key_input(event)
	
