extends CharacterBody3D
@export_group("Enemy Movement")
@export var move_speed := 4.0
@export var accel := 14.0
@export var turn_speed := 10.0
@export var stop_distance := 1.3
@export var slow_distance := 3.0
@export var blend_path: StringName = &"parameters/BlendSpace1D/blend_position"
@export_group("Stagger Settingst")
@export var stagger_time := 0.5
@export var stagger_push_force := 6.0

@onready var pivot: Node3D = $PossesedMan
@onready var anim_tree: AnimationTree = $PossesedMan/PossesedManSkin/AnimationTree
@onready var detection_area: Area3D = $PossesedMan/PossesedManSkin/DetectionArea
@onready var playback: AnimationNodeStateMachinePlayback = anim_tree.get("parameters/playback")

var target: Node3D = null

var _is_staggered := false
var _is_bound := false
var _bound_token := 0

var _salt_strength := 0.0
var _is_salt_bound := false


func _ready() -> void:
	anim_tree.active = true
	detection_area.body_entered.connect(_on_detection_entered)
	detection_area.body_exited.connect(_on_detection_exited)
	_set_blend(0.0)


func _physics_process(delta: float) -> void:
	# Salt bind / bind: stop and idle anim
	if _is_salt_bound or _is_bound:
		_stop(delta)
		return

	# Stagger: keep physics/knockback motion only
	if _is_staggered:
		move_and_slide()
		return

	# No target: slow down and animate by speed
	if target == null:
		_brake(delta)
		move_and_slide()
		_set_blend(_h_speed() / move_speed)
		return

	_follow_target(delta)

# -------------------------
# Movement / Follow
# -------------------------
func _follow_target(delta: float) -> void:
	var to_player := target.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()

	if dist < 0.2:
		_brake(delta)
		move_and_slide()
		_set_blend(_h_speed() / move_speed)
		return

	var dir = to_player / max(dist, 0.0001)
	_face_dir(dir, delta)

	# Arrive slowdown
	var denom = max(slow_distance - stop_distance, 0.001)
	var ramp := clampf((dist - stop_distance) / denom, 0.0, 1.0)
	var desired = dir * (move_speed * ramp)

	velocity.x = move_toward(velocity.x, desired.x, accel * delta)
	velocity.z = move_toward(velocity.z, desired.z, accel * delta)

	move_and_slide()
	_set_blend(_h_speed() / move_speed)


func _stop(delta: float) -> void:
	_brake(delta)
	move_and_slide()
	_set_blend(0.0)


func _brake(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, accel * delta)
	velocity.z = move_toward(velocity.z, 0.0, accel * delta)


func _face_dir(dir: Vector3, delta: float) -> void:
	var forward := pivot.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	var current_yaw := atan2(forward.x, forward.z)
	var desired_yaw := atan2(dir.x, dir.z)

	pivot.rotation.y = lerp_angle(current_yaw, desired_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _h_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


# -------------------------
# Animation
# -------------------------
func _set_blend(value_0_to_1: float) -> void:
	anim_tree.set(blend_path, clampf(value_0_to_1, 0.0, 1.0))


# -------------------------
# Salt binding (from SaltDrawer strongest-circle rule)
# -------------------------
func set_salt_binding(strength: float) -> void:
	_salt_strength = max(strength, 0.0)
	_is_salt_bound = _salt_strength > 0.0

	if _is_salt_bound:
		velocity = Vector3.ZERO
		playback.travel("Stagger") # placeholder for "Bound"
	else:
		playback.travel("BlendSpace1D")


# Optional timed bind (if you still use it somewhere)
func bind_salt(duration: float) -> void:
	_is_staggered = false
	_is_bound = true
	_bound_token += 1
	var token := _bound_token

	target = null
	velocity = Vector3.ZERO
	playback.travel("Stagger")

	await get_tree().create_timer(duration).timeout
	if token != _bound_token:
		return

	_is_bound = false
	playback.travel("BlendSpace1D")


# -------------------------
# Stagger / Knockback
# -------------------------
func stagger(from_position: Vector3) -> void:
	if _is_staggered:
		return

	_is_staggered = true
	playback.travel("Stagger")

	velocity = Vector3.ZERO
	var push_dir := global_position - from_position
	push_dir.y = 0.0
	push_dir = push_dir.normalized()

	velocity.x = push_dir.x * stagger_push_force
	velocity.z = push_dir.z * stagger_push_force

	await get_tree().create_timer(stagger_time).timeout
	playback.travel("BlendSpace1D")
	_is_staggered = false


# -------------------------
# Detection
# -------------------------
func _on_detection_entered(body: Node) -> void:
	if body.is_in_group("Player"):
		target = body as Node3D


func _on_detection_exited(body: Node) -> void:
	if body == target:
		target = null
