extends Node3D
class_name SaltDrawer

signal attempt_started
signal stroke_started
signal stroke_ended(points: Array[Vector3])
signal attempt_reset(reason: String)
signal shape_closed(points: Array[Vector3])

# Drag SaltCircle.tscn here in the inspector
@export var salt_circle_scene: PackedScene

@export var draw_action: StringName = &"pour_salt"
@export var enemy_group: StringName = &"Enemy"
@export var enemy_center_height_offset: float = 0.8

# Sampling
@export var point_spacing: float = 0.20

# Resume / discard unfinished rule
@export var resume_snap_distance: float = 3
@export var discard_unfinished_if_far: bool = true

# Closing detection
@export var close_distance: float = 1.5
@export var min_points_to_close: int = 20
@export var min_total_length_to_close: float = 4.0

# Base circle lifetime (SaltCircle will scale by tightness/area)
@export var base_circle_lifetime: float = 8.0

# Overlap evaluation frequency
@export var membership_update_interval: float = 0.20

# Pass-through ribbon settings to circles
@export var ribbon_width: float = 0.18
@export var ribbon_y_offset: float = 0.01
@export var ribbon_uv_tile_per_meter: float = 1.5
@export var taper_length: float = 0.8
@export var taper_power: float = 1.6

@export var enable_debug: bool = false

@onready var floor_ray: RayCast3D = %FloorRay

var _is_drawing := false
var _total_length := 0.0
var _stroke_points: Array[Vector3] = []

# Keep untyped to avoid class_name registration issues
var _current_circle: Node = null
var _circles: Array[Node] = []

var _membership_timer: float = 0.0


func _ready() -> void:
	_debug("Ready (multi-circle, discard-unfinished, strongest-overlap).")
	if salt_circle_scene == null:
		push_error("[SaltDrawer] salt_circle_scene is NULL. Drag SaltCircle.tscn into the inspector field on SaltDrawer.")


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed(draw_action):
		_start_stroke()

	if Input.is_action_just_released(draw_action):
		_end_stroke()

	if _is_drawing and Input.is_action_pressed(draw_action):
		_try_add_point_from_floor()

	# membership updates (strongest circle wins)
	_membership_timer -= delta
	if _membership_timer <= 0.0:
		_membership_timer = membership_update_interval
		_update_enemy_bindings()

	# circle expiration cleanup
	_cleanup_expired_circles()


func _start_stroke() -> void:
	_is_drawing = true
	_stroke_points.clear()

	# Need floor start point to decide discard/resume
	floor_ray.force_raycast_update()
	if not floor_ray.is_colliding():
		_debug("Ray not colliding on stroke start.")
		return

	var start_p: Vector3 = floor_ray.get_collision_point()

	# If we have an unfinished circle, discard it if we restart too far
	if _current_circle != null and discard_unfinished_if_far:
		var pts: Array = _current_circle.get("points")
		if pts != null and pts.size() > 0:
			var last_p: Vector3 = pts[pts.size() - 1]
			var d := last_p.distance_to(start_p)
			if d > resume_snap_distance:
				_debug("Discarding unfinished circle (restart too far: %.2f)" % d)
				_current_circle.queue_free()
				_current_circle = null
				_total_length = 0.0
				emit_signal("attempt_reset", "Resumed too far from unfinished circle")

	# Spawn a new circle if needed
	if _current_circle == null:
		if salt_circle_scene == null:
			push_error("[SaltDrawer] Cannot start stroke: salt_circle_scene is NULL.")
			_is_drawing = false
			return

		_current_circle = salt_circle_scene.instantiate()
		if _current_circle == null:
			push_error("[SaltDrawer] instantiate() returned NULL.")
			_is_drawing = false
			return

		# Validate correct API (no class casting)
		if not (_current_circle.has_method("set_points") and _current_circle.has_method("finalize_closed")):
			push_error("[SaltDrawer] Instantiated scene missing set_points/finalize_closed. Attach SaltCircle.gd to ROOT of SaltCircle.tscn.")
			_current_circle = null
			_is_drawing = false
			return

		add_child(_current_circle)

		# Push render settings (only if properties exist)
		if "ribbon_width" in _current_circle:
			_current_circle.set("ribbon_width", ribbon_width)
		if "ribbon_y_offset" in _current_circle:
			_current_circle.set("ribbon_y_offset", ribbon_y_offset)
		if "ribbon_uv_tile_per_meter" in _current_circle:
			_current_circle.set("ribbon_uv_tile_per_meter", ribbon_uv_tile_per_meter)
		if "taper_length" in _current_circle:
			_current_circle.set("taper_length", taper_length)
		if "taper_power" in _current_circle:
			_current_circle.set("taper_power", taper_power)

		_total_length = 0.0
		emit_signal("attempt_started")
		_debug("New circle started.")

	emit_signal("stroke_started")


func _end_stroke() -> void:
	if not _is_drawing:
		return
	_is_drawing = false
	emit_signal("stroke_ended", _stroke_points.duplicate())


func _try_add_point_from_floor() -> void:
	if _current_circle == null:
		return

	floor_ray.force_raycast_update()
	if not floor_ray.is_colliding():
		return

	var p: Vector3 = floor_ray.get_collision_point()

	var pts: Array = _current_circle.get("points")
	if pts == null:
		push_error("[SaltDrawer] Current circle has no 'points' property. Is SaltCircle.gd attached to the root?")
		_is_drawing = false
		return

	# spacing check
	if pts.size() > 0 and (pts[pts.size() - 1] as Vector3).distance_to(p) < point_spacing:
		_check_close(p, pts)
		return

	# update total length
	if pts.size() > 0:
		_total_length += (pts[pts.size() - 1] as Vector3).distance_to(p)

	pts.append(p)
	_current_circle.set("points", pts)

	# update visuals
	_current_circle.call("set_points", pts)

	_stroke_points.append(p)

	_check_close(p, pts)


func _check_close(current_point: Vector3, pts: Array) -> void:
	if _current_circle == null:
		return

	# is_closed check
	var closed := false
	if "is_closed" in _current_circle:
		closed = bool(_current_circle.get("is_closed"))
	if closed:
		return

	if pts.size() < min_points_to_close:
		return
	if _total_length < min_total_length_to_close:
		return

	var start: Vector3 = pts[0] as Vector3
	if current_point.distance_to(start) <= close_distance:
		# close visually
		pts.append(start)
		_current_circle.set("points", pts)
		_current_circle.call("set_points", pts)

		# finalize (SaltCircle will compute strength + scaled lifetime)
		_current_circle.call("finalize_closed", base_circle_lifetime)

		_circles.append(_current_circle)

		emit_signal("shape_closed", pts.duplicate())
		_debug("Circle closed. Active circles: %d" % _circles.size())

		_current_circle = null
		_is_drawing = false


func _cleanup_expired_circles() -> void:
	var now_s := Time.get_ticks_msec() / 1000.0

	for i in range(_circles.size() - 1, -1, -1):
		var c := _circles[i]
		if c == null:
			_circles.remove_at(i)
			continue

		if c.has_method("is_expired") and bool(c.call("is_expired", now_s)):
			c.queue_free()
			_circles.remove_at(i)
			_debug("Circle expired. Remaining: %d" % _circles.size())


func _update_enemy_bindings() -> void:
	var enemies := get_tree().get_nodes_in_group(enemy_group)
	if enemies.is_empty():
		return

	for e in enemies:
		if not (e is Node3D):
			continue

		var enemy3d := e as Node3D
		var pos := enemy3d.global_position
		pos.y += enemy_center_height_offset

		var best_strength := 0.0
		for c in _circles:
			if c == null:
				continue
			if c.has_method("contains_world_point") and bool(c.call("contains_world_point", pos)):
				var s := 0.0
				if "strength" in c:
					s = float(c.get("strength"))
				best_strength = max(best_strength, s)

		# Enemy must implement set_salt_binding(strength)
		if e.has_method("set_salt_binding"):
			e.call("set_salt_binding", best_strength)


func clear_all_salt() -> void:
	# Clear active draw
	if _current_circle != null:
		_current_circle.queue_free()
		_current_circle = null

	# Clear closed circles
	for c in _circles:
		if c != null:
			c.queue_free()
	_circles.clear()

	_is_drawing = false
	_total_length = 0.0
	_stroke_points.clear()
	emit_signal("attempt_reset", "Cleared manually")
	_debug("Cleared all salt.")


func _debug(msg: String) -> void:
	if enable_debug:
		print("[SaltDrawer] ", msg)
