class_name ExamStage3D
extends SubViewportContainer
## The 3D exam room: the doctor's office with a ragdoll patient sitting on the table, seen from
## the doctor's side, plus the doctor's gloved hands. It renders into its own viewport (with its
## own physics world), so a 2D level shows it as a backdrop and keeps drawing its HUD on top.
##
## Levels add one with BaseLevel.add_exam_stage(), then pose the patient (stage.patient) and the
## hands each frame.

const OFFICE_SCENE: String = "res://scenes/environments/doctors_office.tscn"

## Where the patient sits: the middle of the table's front half, on top of the paper roll.
const SEAT: Vector3 = Vector3(0.2, 0.97, 0.42)
## Table top collider (the office's CSG has no collision).
const TABLE_CENTER: Vector3 = Vector3(0.2, 0.91, 0.3)
const TABLE_SIZE: Vector3 = Vector3(2.6, 0.12, 1.0)

## Camera framings: [eye position, look-at point].
const FRAMING_UPPER_BODY: Array[Vector3] = [Vector3(0.2, 1.8, 3.3), Vector3(0.2, 1.42, 0.42)]
## Close-up of the face (mouth slightly below the centre, clear of the HUD).
const FRAMING_FACE: Array[Vector3] = [Vector3(0.2, 1.95, 1.15), Vector3(0.2, 1.885, 0.5)]
## How far the camera drifts with the mouse (metres), like the prototype's parallax.
const PARALLAX: Vector2 = Vector2(0.12, 0.05)
## Gentler drift for close-ups.
const PARALLAX_CLOSE: Vector2 = Vector2(0.02, 0.01)

const GLOVE := Color(0.5, 0.36, 0.86)
const SLEEVE := Color(0.95, 0.96, 0.98)
const GLOVE_RADIUS: float = 0.075

var viewport: SubViewport
var office: Node3D
var patient: PatientRagdoll
var camera: Camera3D
## The doctor's hands: [0] = screen-left, [1] = screen-right.
var hands: Array[Node3D] = []

var _eye: Vector3
var _look_at: Vector3
var _parallax: Vector2 = PARALLAX


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.handle_input_locally = false
	add_child(viewport)

	office = load(OFFICE_SCENE).instantiate()
	# The office's own camera rig and static people aren't used here.
	office.set_process(false)
	for static_person in ["PatientCharacter", "DoctorCharacter"]:
		var node := office.get_node_or_null(static_person) as Node3D
		if node:
			node.visible = false
	viewport.add_child(office)
	_relight_office()

	viewport.add_child(_make_table_collider())

	patient = PatientRagdoll.new()
	patient.name = "Patient"
	patient.position = SEAT
	viewport.add_child(patient)

	camera = Camera3D.new()
	camera.fov = 45.0
	viewport.add_child(camera)
	camera.current = true
	set_framing(FRAMING_UPPER_BODY)

	for i in 2:
		var hand := _make_hand()
		hand.visible = false
		viewport.add_child(hand)
		hands.append(hand)


## Points the camera: framing = [eye, look-at]. parallax = how far it drifts with the mouse.
func set_framing(framing: Array[Vector3], parallax: Vector2 = PARALLAX) -> void:
	_parallax = parallax
	_eye = framing[0]
	_look_at = framing[1]
	# Set the transform directly: look_at() needs the camera to be in the tree already.
	camera.transform = Transform3D(Basis(), _eye).looking_at(_look_at, Vector3.UP)


## Shows hand `index` with the glove at `at` (world space), the sleeve running off toward
## `from_direction`. pressure (0-100) squashes the glove a little.
func place_hand(index: int, at: Vector3, from_direction: Vector3, pressure: float = 0.0) -> void:
	var hand := hands[index]
	hand.visible = true
	hand.position = at
	var dir := from_direction.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.BACK
	hand.basis = Basis.looking_at(-dir, up)
	var squash := 1.0 - clampf(pressure, 0.0, 100.0) / 100.0 * 0.25
	hand.get_node("Glove").scale = Vector3(1.0 + (1.0 - squash) * 0.5, squash, 1.0)


func hide_hands() -> void:
	for hand in hands:
		hand.visible = false


## Screen position (in this control's pixels) of a world point, for 2D overlays.
func to_screen(world: Vector3) -> Vector2:
	var view := camera.unproject_position(world)
	var vp_size := Vector2(viewport.size)
	return view / vp_size * size if vp_size.x > 0.0 else view


func _process(_delta: float) -> void:
	# Gentle parallax with the mouse, always looking at the patient.
	var mouse := get_viewport().get_mouse_position() if is_inside_tree() else Vector2.ZERO
	var rel := (mouse / size - Vector2(0.5, 0.5)) * 2.0 if size.x > 0.0 else Vector2.ZERO
	var target := _eye + Vector3(rel.x * _parallax.x, -rel.y * _parallax.y, 0.0)
	var eye := camera.position.lerp(target, 0.05)
	camera.transform = Transform3D(Basis(), eye).looking_at(_look_at, Vector3.UP)


## The office's directional lights point straight in from the camera, which flattens and
## washes out a close shot. Angle them from above and soften the ambient light.
func _relight_office() -> void:
	var main := office.get_node_or_null("MainLight") as DirectionalLight3D
	if main:
		main.rotation_degrees = Vector3(-52, 28, 0)
		main.light_energy = 0.95
	var fill := office.get_node_or_null("FillLight") as DirectionalLight3D
	if fill:
		fill.rotation_degrees = Vector3(-18, -55, 0)
		fill.light_energy = 0.3
	for omni in [["Room/CeilingLightMain", 2.4], ["WarmKeyLight", 2.2], ["WindowLight", 1.6]]:
		var light := office.get_node_or_null(omni[0]) as OmniLight3D
		if light:
			light.light_energy = omni[1]
	var env_node := office.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node and env_node.environment:
		var env := env_node.environment.duplicate() as Environment
		env.ambient_light_energy = 0.32
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 1.05
		env_node.environment = env


func _make_table_collider() -> StaticBody3D:
	var table := StaticBody3D.new()
	table.name = "TableCollider"
	table.collision_layer = PatientRagdoll.WORLD_LAYER
	table.position = TABLE_CENTER
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = TABLE_SIZE
	shape.shape = box
	table.add_child(shape)
	# A floor, so a limp patient who slides off lands somewhere.
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(12, 0.1, 12)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0, -TABLE_CENTER.y - 0.05, 0)
	table.add_child(floor_shape)
	return table


## A gloved hand: glove ball at the origin, sleeve running back along +z (local).
func _make_hand() -> Node3D:
	var hand := Node3D.new()
	var glove := MeshInstance3D.new()
	glove.name = "Glove"
	var gm := SphereMesh.new()
	gm.radius = GLOVE_RADIUS
	gm.height = GLOVE_RADIUS * 1.6
	glove.mesh = gm
	glove.material_override = PatientRagdoll._material(GLOVE)
	hand.add_child(glove)
	var sleeve := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.06
	sm.bottom_radius = 0.065
	sm.height = 1.2
	sleeve.mesh = sm
	sleeve.material_override = PatientRagdoll._material(SLEEVE)
	sleeve.rotation.x = PI / 2.0
	sleeve.position = Vector3(0, 0, 0.62)
	hand.add_child(sleeve)
	return hand
