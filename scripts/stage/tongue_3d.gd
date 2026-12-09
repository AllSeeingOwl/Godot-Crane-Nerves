class_name Tongue3D
extends Node3D
## A soft, tapering 3D tongue drawn through a list of points (root first, tip last), all in
## this node's parent space. It has no physics of its own: a level moves the points each
## frame (Level 9 runs its own springy tongue simulation and maps it here).

const COLOR := Color(0.9, 0.42, 0.5)
const ROOT_RADIUS: float = 0.02
const TIP_RADIUS: float = 0.012

var _balls: Array[MeshInstance3D] = []
var _links: Array[MeshInstance3D] = []
var _material: StandardMaterial3D


func _init(point_count: int = 10) -> void:
	name = "Tongue"
	_material = StandardMaterial3D.new()
	_material.albedo_color = COLOR
	_material.roughness = 0.35  # Wet.
	for i in point_count:
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 16
		sphere.rings = 8
		ball.mesh = sphere
		ball.material_override = _material
		add_child(ball)
		_balls.append(ball)
		if i > 0:
			var link := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 1.0
			cylinder.bottom_radius = 1.0
			cylinder.height = 1.0
			cylinder.radial_segments = 16
			link.mesh = cylinder
			link.material_override = _material
			add_child(link)
			_links.append(link)


func point_count() -> int:
	return _balls.size()


## Radius at point i: thick at the root, thinner toward the tip.
func radius_at(i: int) -> float:
	return lerpf(ROOT_RADIUS, TIP_RADIUS, float(i) / float(maxi(_balls.size() - 1, 1)))


## Moves the tongue through `points` (root first). Must have point_count() entries.
func set_points(points: Array[Vector3]) -> void:
	for i in _balls.size():
		var r := radius_at(i)
		_balls[i].position = points[i]
		_balls[i].scale = Vector3.ONE * r
	for i in _links.size():
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		var link := _links[i]
		link.visible = length > 0.0005
		if not link.visible:
			continue
		var r := (radius_at(i) + radius_at(i + 1)) * 0.5
		link.transform = Transform3D(PatientRagdoll._basis_along(b - a), (a + b) * 0.5)
		link.scale = Vector3(r, length, r)


## The tip, in parent space.
func tip() -> Vector3:
	return _balls[-1].position
