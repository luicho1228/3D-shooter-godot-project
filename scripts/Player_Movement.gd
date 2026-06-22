extends CharacterBody3D

@onready var cameraPivot: Node3D = %CameraCenterPivot
@onready var springArm: SpringArm3D = %SpringArm3D
@onready var camera: Camera3D = %Camera3D
@onready var CharacterSkin2: MeshInstance3D = %MateoSkin2
@onready var _animationTree: AnimationTree = %AnimationTree
@onready var armature: Node3D = %Armature
@onready var righthandik: LookAtModifier3D = %LookAtModifier3D3
@onready var lefthandik: LookAtModifier3D = %LookAtModifier3D4
@export_group("Camera Settings")
@export var mouseSensitivity = 0.003
@export var turn_threshold_deg := 35.0      # how far camera can drift before body rotates
@export var exploreTargetLength = 1
@export var aimingTargetLength := 0.5
@export var explore_fov := 70.0
@export var aim_fov := 65.0
@export var running_fov = 80.0
@export var aimingLerpSpeed := 10.0
@export var runningLerpSpeed = 0.2
@export var exploreLerpSpeed = 0.5

@export_group("Movement Settings")
@export var accel := 5.0
@export var decel := 10.0
@export var jumpVelocity = 4.5
@export var turn_speed := 12.0
@export var exploreMoveSpeed = 5.0
@export var aimMoveSpeed = 2.5
@export var body_turn_speed := 5.0         # how fast the body catches up (bigger = faster)
@export var blend_smooth := 5
@export var locomotion_blent_position: StringName =  &"parameters/locomotion/blend_position"
@export var pistol_aim_locomotion_blent_position: StringName =  &"parameters/Pistol_Aiming_Locomotion/blend_position"
@onready var playback: AnimationNodeStateMachinePlayback =_animationTree.get("parameters/playback")

var yaw = 0.0                  #rotate the camera left or right
var pitch = 0.0                #rotate the camera up or down
var cameraForward= 0.0         #where the camera is pointing. the center of the camera
var cameraHorizontal= 0.0      # the X-axis of the camera(it changes depending the angle it rotates)
var is_aiming = false
var mouseInput = Vector2.ZERO
var cameraBasis = Vector3.ZERO
var velocityVector := Vector3.ZERO
var blend_pos = Vector2.ZERO
var is_moving = false

func _ready() -> void:
	_animationTree.active = true
	righthandik.active = false
	lefthandik.active = false
	
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("Aim"):
		is_aiming = true
		playback.travel("Pistol_Aiming_Locomotion")
		righthandik.active = true
		lefthandik.active = true
	elif event.is_action_released("Aim"):
		is_aiming = false
		righthandik.active = false
		lefthandik.active = false
		playback.travel("locomotion")
		

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("left_click"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		mouseInput = event.screen_relative * mouseSensitivity
		yaw -= mouseInput.y
		pitch -= mouseInput.x
		mouseInput = Vector2.ZERO
		yaw = clamp(yaw, deg_to_rad(-40), deg_to_rad(70))             #limit the angle the camera can turn up and down.

func _process(delta: float) -> void:
		cameraPivot.rotation.x  = yaw
		cameraPivot.rotation.y = pitch

func _physics_process(delta: float) -> void:
	"""
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta
	# Handle jump.
	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = jumpVelocity
	"""
	cameraBasis = cameraPivot.global_basis
	cameraForward = -cameraBasis.z
	cameraForward.y = 0.0
	cameraHorizontal = cameraBasis.x
	cameraForward = cameraForward.normalized()
	cameraHorizontal = cameraHorizontal.normalized()
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var animationDir = input_dir
	animationDir.y *= -1.0
	blend_pos = blend_pos.lerp(animationDir,blend_smooth * delta)
	_animationTree.set(locomotion_blent_position, blend_pos)
	_animationTree.set(pistol_aim_locomotion_blent_position,blend_pos)
	var move_dir = (cameraForward * input_dir.y) + (-cameraHorizontal * input_dir.x)
	var speed = aimMoveSpeed if is_aiming else exploreMoveSpeed
	var target_velocity = move_dir * speed                     #total speed in the x,y,z axis. velocity is a vector3D
	velocityVector = target_velocity                           #total speed the character is going. assigned to velocityVector to access in another function
	_change_camera_fov(delta)                                  #Change camera Fov when running, aiming or exploring
	if move_dir.length() > 0.01:
		is_moving = true
		velocity.x = move_toward(velocity.x, target_velocity.x, accel * delta)
		velocity.z = move_toward(velocity.z, target_velocity.z, accel * delta)
	else:
		is_moving = false
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)
		velocity.z = move_toward(velocity.z, 0.0, decel * delta)
	move_and_slide()
	_rotate_character(move_dir,delta)
	_aim_camera_framing(delta)                                #change camera to aim mode when is_aiming = true
	
func _rotate_character(move_dir:Vector3, delta:float):
	var current_Armature_rot = armature.global_rotation.y
	if cameraForward.length() > 0.01:
		cameraForward = -cameraForward.normalized()
		var targetRotation = atan2(cameraForward.x,cameraForward.z)
		var rotation_diff = wrapf(targetRotation - current_Armature_rot,-PI,PI)
		var threshold := deg_to_rad(turn_threshold_deg)
		if is_moving == false and is_aiming == false:
			if abs(rotation_diff) > threshold:
				armature.global_rotation.y = lerp_angle(current_Armature_rot, targetRotation, body_turn_speed * delta)
		else:
			armature.global_rotation.y = lerp_angle(current_Armature_rot, targetRotation, body_turn_speed * delta)
func _aim_camera_framing(delta:float):
	var targetAim:float = aimingTargetLength if is_aiming else exploreTargetLength
	springArm.spring_length = lerp(springArm.spring_length, targetAim, aimingLerpSpeed * delta)
	_change_camera_fov(delta)                          #Change camera Fov when running, aiming or exploring
	
func 	_change_camera_fov(delta:float):
	var targetFOV = 0.0
	var lerpSpeed = 0.0
	if is_aiming:
		targetFOV = aim_fov
		lerpSpeed = aimingLerpSpeed
	elif velocityVector.length() > 4.5:
		targetFOV = running_fov
		lerpSpeed = runningLerpSpeed
	else:
		targetFOV = explore_fov
		lerpSpeed = 5.0
	camera.fov = lerp(camera.fov, targetFOV, lerpSpeed * delta)
	
	
