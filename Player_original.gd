extends CharacterBody3D

# =========================================================
# Player Movement + Camera + Upper-body Aim (Godot 4)
# - Body rotates with movement (free movement)
# - Head/Spine aim toward camera center (mouse)
# - If aim is too extreme, body gently "catches up" ONLY then
# - Aim mode + salt drawing mode can still force full body to face camera (your original behavior)
# =========================================================

@export_group("Camera Exploring")
@export_range(0.0, 1.0) var mouse_sensitivity := 0.10
@export var min_pitch_deg := -30.0
@export var max_pitch_deg := 45.0

@export_group("Movement")
@export var move_speed := 8.0
@export var aim_move_speed := 2.5
@export var salt_move_speed := 3.0
@export var acceleration := 20.0
@export var rotation_speed := 12.0
@export var run_speed := 8.0
@export var model_yaw_offset := 0.0

@export_group("Camera Zoom")
@export var explore_arm_len := 1.0
@export var aim_arm_len := 0.5
@export var explore_fov := 75.0
@export var aim_fov := 60.0
@export var cam_lerp_speed := 12.0

@export_group("Salt Camera")
@export var salt_draw_action: StringName = &"pour_salt"
@export var salt_pivot_y_offset := -0.60
@export var salt_zoom_in := 0.20
@export var salt_shoulder_shift := 0.0
@export var salt_cam_lerp := 10.0
@export var face_camera_when_drawing := true
@export var draw_turn_speed_multiplier := 1.0

@export_group("Look / Upper Body Aim")
@export var head_bone_name: String = "neck"
@export var spine_bone_name: String = "Spine"

@export var max_head_yaw_deg := 65.0
@export var max_spine_yaw_deg := 25.0
@export var head_aim_speed := 10.0
@export var spine_aim_speed := 8.0

# Body helps only when camera goes beyond head limit (prevents owl-twist)
@export var catchup_only_when_exceeded := true
@export var body_catchup_speed := 3.5

var is_aiming := false
var right_shoulder := true
var _camera_input := Vector2.ZERO
var _last_move_dir := Vector3.BACK
var _springarm_base_pos := Vector3.ZERO

@onready var cam_pivot: Node3D = %CameraPivot
@onready var cam: Camera3D = %Camera3D
@onready var spring_arm: SpringArm3D = %SpringArm3D
@onready var skin: Node3D = %MateoSkin
@onready var anim_tree: AnimationTree = %MateoSkin.get_node("AnimationTree")
@onready var burst: Node3D = %MateoSkin.get_node("BurstAttack")

@onready var skeleton: Skeleton3D = skin.find_child("Skeleton3D", true, false) as Skeleton3D
var _head_bone := -1
var _spine_bone := -1


func _ready() -> void:
	anim_tree.active = true
	_springarm_base_pos = spring_arm.position

	if skeleton:
		_head_bone = skeleton.find_bone(head_bone_name)
		_spine_bone = skeleton.find_bone(spine_bone_name)

		# Helpful warnings if names are wrong
		if _head_bone == -1:
			push_warning("Head bone not found: " + head_bone_name)
		if _spine_bone == -1:
			push_warning("Spine bone not found: " + spine_bone_name)
	else:
		push_warning("Skeleton3D not found under MateoSkin. Check your rig node paths.")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("left_click"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event.is_action_pressed("Aim"):
		is_aiming = true
	elif event.is_action_released("Aim"):
		is_aiming = false

	if event.is_action_pressed("swap_shoulder"):
		right_shoulder = !right_shoulder


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("SaltBurstAttack"):
		burst.burst()

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_camera_input = event.screen_relative * mouse_sensitivity


func _physics_process(delta: float) -> void:
	var drawing := Input.is_action_pressed(salt_draw_action)

	_update_camera_look(delta)

	var move_dir := _get_move_dir()
	_move(move_dir, _pick_speed(drawing), delta)
	_rotate_character(move_dir, drawing, delta)

	_update_anim()
	_update_camera_framing(drawing, delta)

	# Apply bone aim AFTER animation is set, every frame


# -------------------------
# Camera look
# -------------------------
func _update_camera_look(delta: float) -> void:
	cam_pivot.rotation.x += _camera_input.y * delta
	cam_pivot.rotation.y -= _camera_input.x * delta
	_camera_input = Vector2.ZERO

	cam_pivot.rotation.x = clamp(
		cam_pivot.rotation.x,
		deg_to_rad(min_pitch_deg),
		deg_to_rad(max_pitch_deg)
	)


# -------------------------
# Movement
# -------------------------
func _get_move_dir() -> Vector3:
	var raw := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := cam.global_basis.z * raw.y + cam.global_basis.x * raw.x
	dir.y = 0.0
	return dir.normalized()


func _pick_speed(drawing: bool) -> float:
	if is_aiming:
		return aim_move_speed
	if drawing:
		return salt_move_speed
	return move_speed


func _move(dir: Vector3, speed: float, delta: float) -> void:
	velocity = velocity.move_toward(dir * speed, acceleration * delta)
	move_and_slide()


# -------------------------
# Rotation
# -------------------------
func _rotate_character(move_dir: Vector3, drawing: bool, delta: float) -> void:
	# Your original "force face camera" modes
	var face_camera := is_aiming or (drawing and face_camera_when_drawing)
	if face_camera:
		var target_yaw := cam_pivot.global_rotation.y + PI + model_yaw_offset
		var turn := rotation_speed * (draw_turn_speed_multiplier if (drawing and not is_aiming) else 1.0)
		skin.global_rotation.y = lerp_angle(skin.global_rotation.y, target_yaw, turn * delta)
		if skeleton:
			skeleton.clear_bones_global_pose_override()
		return

	# Normal free movement: body follows movement direction
	if move_dir.length() > 0.2:
		_last_move_dir = move_dir

	var target_angle := Vector3.BACK.signed_angle_to(_last_move_dir, Vector3.UP)
	skin.global_rotation.y = lerp_angle(skin.global_rotation.y, target_angle, rotation_speed * delta)




# -------------------------
# Animation
# -------------------------
func _update_anim() -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var t = clamp(inverse_lerp(0.0, run_speed, speed), 0.0, 1.0)
	anim_tree.set("parameters/Locomotion/blend_amount", t)


# -------------------------
# Camera framing
# -------------------------
func _update_camera_framing(drawing: bool, delta: float) -> void:
	var aim_x := 0.45 if (is_aiming and right_shoulder) else (-0.45 if is_aiming else 0.0)

	var target_len := aim_arm_len if is_aiming else explore_arm_len
	var target_fov := aim_fov if is_aiming else explore_fov

	var target_pos := _springarm_base_pos
	target_pos.x = aim_x

	if drawing:
		target_pos.y = _springarm_base_pos.y + salt_pivot_y_offset
		target_pos.x += salt_shoulder_shift
		if salt_zoom_in > 0.0:
			target_len = max(target_len - salt_zoom_in, 0.1)

	spring_arm.position = spring_arm.position.lerp(target_pos, salt_cam_lerp * delta)
	spring_arm.spring_length = lerp(spring_arm.spring_length, target_len, cam_lerp_speed * delta)
	cam.fov = lerp(cam.fov, target_fov, cam_lerp_speed * delta)
