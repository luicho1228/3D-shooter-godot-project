class_name EnemyDemon01
extends CharacterBody3D

@onready var DetectionArea: Area3D = $DetectionArea
@onready var AttackArea: Area3D = $AttackArea
@onready var animationtree: AnimationTree = $Enemy_demon_01/AnimationTree
@onready var skin: Node3D = %Enemy_demon_01
@onready var hitbox:CollisionShape3D = $Enemy_demon_01/Armature/Skeleton3D/rightHandAttachment/RightHitBox/CollisionShape3D
@export var animation_blendPath: StringName = &"parameters/Enemy_locomotion/blend_position"
@onready var playback: AnimationNodeStateMachinePlayback = animationtree.get("parameters/playback")
@onready var hitArea: Area3D = $Enemy_demon_01/Armature/Skeleton3D/rightHandAttachment/RightHitBox
@onready var skeleton: Skeleton3D = $Enemy_demon_01/Armature/Skeleton3D
@onready var skinMesh := $Enemy_demon_01/Armature/Skeleton3D/char1 
@onready var rootBoneTarget := $Enemy_demon_01/Armature/Skeleton3D/hipsTrackAttachment 
#@onready var rootMotionTracker: Node3D = $Enemy_demon_01/Armature/Skeleton3D/rootMotionTracker

@export var speed = 5.0
@export var acceleration = 2.0
@export var desacceleration = 4.0
@export var turnSpeed = 10.0
@export var move_threshold := 0.05

var target: Node3D = null
var is_attacking = false
var targetDirTemp = Vector3.ZERO
var is_moving = false;
var prevSkeletonPos = Vector3.ZERO
var rootBonePosVector = Vector3.ZERO

func _ready() -> void:
	hitbox.disabled = true
	DetectionArea.body_entered.connect(_on_detection_area_entered)
	DetectionArea.body_exited.connect(_on_detection_area_exited)
	AttackArea.body_entered.connect(_on_attack_area_entered)
	AttackArea.body_exited.connect(_on_attack_area_exited)
	hitArea.body_entered.connect(_connect_hit)
	prevSkeletonPos = skin.global_position

# ✅ Remove chasing logic from here. The StateMachine will call states.
# func _physics_process(delta: float) -> void:
#     pass

# ---- Helpers states can call ----

func follow_target(delta: float) -> void:
	if target == null:
		return

	var target_dir := target.global_position - global_position
	target_dir.y = 0.0
	var distance := target_dir.length()
	if distance > 0.001:
		target_dir = target_dir / distance

	var desired_velocity = target_dir * speed

	if distance > 3.0:
		velocity.x = move_toward(velocity.x, desired_velocity.x, acceleration * delta)
		velocity.z = move_toward(velocity.z, desired_velocity.z, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, desacceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, desacceleration * delta)
	targetDirTemp = target_dir
	move_and_slide()
	update_animation()
	rotate_towards(target_dir, delta)

func decelerate_to_stop(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, desacceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, desacceleration * delta)
	move_and_slide()
	update_animation()

func rotate_towards(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	# If your model faces -Z, use atan2(dir.x, -dir.z)
	var desired_yaw := atan2(dir.x, dir.z)
	var current_yaw := global_rotation.y
	var t := clampf(turnSpeed * delta, 0.0, 1.0)
	global_rotation.y = lerp_angle(current_yaw, desired_yaw, t)

func update_animation() -> void:
	var velocity2D := Vector2(velocity.x, velocity.z).length()
	var blend := 0.0
	if speed > 0.0:
		blend = clampf(velocity2D / speed, 0.0, 1.0)
	if velocity2D < move_threshold:
		blend = 0.0
	animationtree.set(animation_blendPath, blend)

func _on_detection_area_entered(body: Node) -> void:
	if body.is_in_group("player"):
		#print("ENTER:", body.name, " type=", body.get_class())
		target = body as Node3D

func _on_detection_area_exited(body: Node) -> void:
	if body == target:
		target = null
		
func _on_attack_area_entered(body:Node) ->void:
	if body.is_in_group("player"):
		#print("detecting body in attack area")
		is_attacking = true;

func _on_attack_area_exited(body: Node) -> void:
	if body.is_in_group("player"):
		is_attacking = false
		hitbox.disabled = true
		velocity = Vector3.ZERO
		print("exiting attack area")

func _attack(delta:float):
	hitbox.disabled=false
	#print("current position: ", global_position)
	#print("rootmotion position: " , animationtree.get_root_motion_position())
	playback.travel("attack_combo_test")
	print(playback.is_playing())

	#rootBonePosVector = rootBoneTarget.global_position
	#var attackDir = global_position - rootBonePosVector
	#velocity.x = move_toward(global_position.x, attackDir.x,delta)
	#velocity.z = move_toward(global_position.z, attackDir.z,delta)
	#velocity.y = move_toward(global_position.y, attackDir.y,delta)
	
	move_and_slide()

	
func _connect_hit(body:Node) -> void:
	if(body.is_in_group("player")):
		print("connected hit")
	
	
