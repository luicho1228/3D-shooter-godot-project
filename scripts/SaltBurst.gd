extends Node3D

@export var enemy: Node3D = null;
@onready var burstArea: Area3D = %BurstArea
@onready var burstShape: CollisionShape3D = %burstCollision
@export var active_time: float = 0.15
var _burst_active := false
@onready var anim_tree: AnimationTree = %AnimationTree
func _ready() -> void:
	burstArea.body_entered.connect(_on_burst_area_body_entered)
	burstArea.monitoring = false
	
func burst() -> void:
	_burst_active = true
	burstArea.monitoring = true
	await get_tree().create_timer(active_time).timeout
	burstArea.monitoring= false
	_burst_active = false
	

func _on_burst_area_body_entered(body: Node3D) -> void:
	enemy = body
	if not _burst_active:
		return
	if body.is_in_group("Enemy"):
		anim_tree.set("parameters/Attack/request", 1)
		print("Detected")
		print("enemy hit ", enemy)
		if body.has_method("stagger"):
			body.stagger(global_position)
