extends Node3D
class_name SaltStroke

@onready var mesh_instance: MeshInstance3D = %SaltMesh
var mesh: ImmediateMesh
var points: Array[Vector3] = []
var total_length: float = 0.0

func _ready() -> void:
	mesh = mesh_instance.mesh as ImmediateMesh
	_redraw()

func add_point(p: Vector3) -> void:
	if points.size() > 0:
		total_length += points[-1].distance_to(p)
	points.append(p)
	_redraw()

func close_loop() -> void:
	if points.size() < 2:
		return
	points.append(points[0])
	_redraw()

func _redraw() -> void:
	if not mesh:
		return
	mesh.clear_surfaces()
	if points.size() < 2:
		return

	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	mesh.surface_set_color(Color.WHITE)
	for v in points:
		mesh.surface_add_vertex(v)
	mesh.surface_end()
