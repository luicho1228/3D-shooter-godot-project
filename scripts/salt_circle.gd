extends Node3D
class_name SaltCircle

# --- Lifetime ---
var expires_at: float = 0.0
var is_closed: bool = false

# --- Geometry ---
var points: Array[Vector3] = []
var polygon_xz: PackedVector2Array = PackedVector2Array()

# Higher = stronger (used for overlap priority)
var strength: float = 0.0

# --- Rendering settings ---
@export var ribbon_width: float = 0.18
@export var ribbon_y_offset: float = 0.01
@export var ribbon_uv_tile_per_meter: float = 1.5
@export var taper_length: float = 0.8
@export var taper_power: float = 1.6

# --- Lifetime tuning (wide = faster, tight = longer) ---
@export var min_lifetime: float = 2.0
@export var max_lifetime: float = 20.0

# Tune these by reading printed "area" values:
# - "tight_area" should be around the area of a "tight" circle you want to last long
# - "wide_area" should be around the area of a "wide" circle you want to disappear fast
@export var tight_area: float = 4.0
@export var wide_area: float = 80.0

# >1 makes wide circles die even faster, <1 makes it more gentle
@export var lifetime_curve_power: float = 1.3

# Debug prints when a circle closes
@export var debug_close_print: bool = true

@onready var mesh_instance: MeshInstance3D = $SaltMesh
var _mesh: ImmediateMesh


func _ready() -> void:
	# Inspector-driven setup (no creating nodes/materials in code)
	if mesh_instance == null:
		push_error("[SaltCircle] Missing child MeshInstance3D named 'SaltMesh' in SaltCircle.tscn.")
		return

	if mesh_instance.mesh == null:
		push_error("[SaltCircle] SaltMesh.mesh is EMPTY. Set Mesh -> New ImmediateMesh in the inspector.")
		return

	var shared := mesh_instance.mesh as ImmediateMesh
	if shared == null:
		push_error("[SaltCircle] SaltMesh.mesh is NOT ImmediateMesh. In inspector set Mesh -> New ImmediateMesh.")
		return

	# ✅ CRITICAL: make mesh unique per instance so circles don't overwrite each other
	_mesh = shared.duplicate() as ImmediateMesh
	mesh_instance.mesh = _mesh

	# We feed WORLD positions into the mesh
	mesh_instance.top_level = true


func set_points(new_points: Array[Vector3]) -> void:
	points = new_points
	_rebuild_ribbon()


func finalize_closed(base_lifetime_seconds: float) -> void:
	is_closed = true

	# Build polygon for containment (remove duplicate closure point if present)
	var pts := points
	if pts.size() >= 2 and pts[0].distance_to(pts[pts.size() - 1]) < 0.001:
		pts = pts.slice(0, pts.size() - 1)

	var poly := PackedVector2Array()
	for p in pts:
		poly.append(Vector2(p.x, p.z))
	polygon_xz = poly

	# Strength still used for overlap priority
	strength = _compute_strength(poly)

	# --- Lifetime from AREA (wide = shorter, tight = longer) ---
	var area := absf(_polygon_area(poly))

	# Normalize: 1 = tight, 0 = wide
	var t := 1.0 - inverse_lerp(tight_area, wide_area, area)
	t = clampf(t, 0.0, 1.0)
	t = pow(t, lifetime_curve_power)

	# Tight => ~1.8x base, wide => ~0.4x base
	var lifetime := base_lifetime_seconds * lerpf(0.4, 1.8, t)
	lifetime = clampf(lifetime, min_lifetime, max_lifetime)

	expires_at = Time.get_ticks_msec() / 1000.0 + lifetime

	if debug_close_print:
		print("[SaltCircle] area=%.2f strength=%.2f t=%.2f lifetime=%.2f (base=%.2f)" % [area, strength, t, lifetime, base_lifetime_seconds])


func contains_world_point(world_pos: Vector3) -> bool:
	if not is_closed or polygon_xz.size() < 3:
		return false
	return Geometry2D.is_point_in_polygon(Vector2(world_pos.x, world_pos.z), polygon_xz)


func is_expired(now_s: float) -> bool:
	return is_closed and now_s >= expires_at


# -------------------------
# Strength / polygon math
# -------------------------
func _compute_strength(poly: PackedVector2Array) -> float:
	# Inverse area = tighter => stronger, clamped for sanity
	var area := absf(_polygon_area(poly))
	var inv = 1.0 / max(area, 0.25)
	return clampf(inv, 0.2, 10.0)

func _polygon_area(poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n < 3:
		return 0.0
	var sum := 0.0
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		sum += (a.x * b.y) - (b.x * a.y)
	return 0.5 * sum


# -------------------------
# Ribbon rendering
# -------------------------
func _rebuild_ribbon() -> void:
	if _mesh == null:
		return

	_mesh.clear_surfaces()
	if points.size() < 2:
		return

	# cumulative distance for taper and UVs
	var n := points.size()
	var dist: Array[float] = []
	dist.resize(n)
	dist[0] = 0.0
	for i in range(1, n):
		dist[i] = dist[i - 1] + points[i - 1].distance_to(points[i])

	var total_len := dist[n - 1]
	var taper := clampf(taper_length, 0.0, max(total_len * 0.5, 0.0))
	var half_w_base := ribbon_width * 0.5

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	_mesh.surface_set_color(Color.WHITE)

	var prev_perp := Vector3(1, 0, 0)

	for i in range(n):
		var p := points[i]
		p.y += ribbon_y_offset

		# tangent (stable corners)
		var tangent := Vector3.ZERO
		if i == 0:
			tangent = (points[i + 1] - points[i])
		elif i == n - 1:
			tangent = (points[i] - points[i - 1])
		else:
			tangent = (points[i + 1] - points[i - 1])

		tangent.y = 0.0
		tangent = tangent.normalized() if tangent.length() > 0.0001 else Vector3(0, 0, 1)

		var perp := Vector3(-tangent.z, 0.0, tangent.x)
		perp = perp.normalized() if perp.length() > 0.0001 else prev_perp
		prev_perp = perp

		# taper at ends
		var w_scale := 1.0
		if taper > 0.001:
			var edge = min(dist[i], total_len - dist[i])
			w_scale = clampf(edge / taper, 0.0, 1.0)
			w_scale = pow(w_scale, taper_power)

		var half_w := half_w_base * w_scale
		var v := dist[i] * ribbon_uv_tile_per_meter

		var left_v := p - perp * half_w
		var right_v := p + perp * half_w

		_mesh.surface_set_uv(Vector2(0.0, v))
		_mesh.surface_add_vertex(left_v)

		_mesh.surface_set_uv(Vector2(1.0, v))
		_mesh.surface_add_vertex(right_v)

	_mesh.surface_end()
