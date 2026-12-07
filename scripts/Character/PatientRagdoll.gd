class_name PatientRagdoll
extends RagdollCharacter
## The "Skinny Guy" patient, sitting on the exam table, as an active ragdoll.
##
## Built in code with the same body parts and joints as RagdollCharacter (so push_body_part(),
## set_frozen() and the state helpers all work), plus two clavicles so he can shrug, and a face.
## Every upper-body part has a "muscle": a spring that pulls it toward its sitting pose. The
## springs are deliberately weak, so he holds the pose but wobbles like a noodle when pushed,
## and when a muscle is switched off (go_limp) that part just flops.
##
## Coordinates: the origin is where he sits on the table top; +y is up and he faces +z.
## "L" parts are on the screen-left as you face him (-x), matching Level 8's left mouse button.

## Muscle stiffness (rad/s^2 per rad) and damping. ~2-3 Hz wobble, a little underdamped.
const STIFFNESS: float = 220.0
const DAMPING: float = 16.0
## Caps the torque any muscle can apply (as angular acceleration, rad/s^2).
const MAX_ACCEL: float = 160.0
## Random shaking at full stress (as angular acceleration, rad/s^2).
const TREMBLE_ACCEL: float = 40.0
## Shrug and head-turn targets at amount = 1 (radians).
const SHRUG_ANGLE: float = 0.5
const HEAD_TURN_ANGLE: float = 0.75
## Half the distance between a clavicle's cap centres.
const CLAVICLE_HALF: float = 0.075

const BODY_LAYER: int = 2
const WORLD_LAYER: int = 1

const SKIN := Color(0.86, 0.62, 0.47)
const FLUSH := Color(0.93, 0.38, 0.33)
const GOWN := Color(0.55, 0.74, 0.84)
const PANTS := Color(0.24, 0.28, 0.34)
const SHOE := Color(0.13, 0.13, 0.15)
const HAIR := Color(0.25, 0.17, 0.1)
const DARK := Color(0.08, 0.06, 0.06)
const LIP := Color(0.72, 0.36, 0.36)
const MOUTH_DARK := Color(0.25, 0.05, 0.07)
const TEETH := Color(0.96, 0.94, 0.88)
## Centre of the mouth opening on the face, in the head's local space.
const MOUTH: Vector3 = Vector3(0, -0.06, 0.122)

## Body parts: name -> shape spec. Capsules go from "a" to "b" (cap centres) with radius "r".
## "leg" parts are frozen: he's sitting, only the upper body moves.
const PARTS: Array[Dictionary] = [
	{"name": "Torso", "a": Vector3(0, 0.22, 0), "b": Vector3(0, 0.56, 0), "r": 0.15, "m": 8.0},
	{"name": "Head", "sphere": Vector3(0, 0.88, 0.01), "r": 0.13, "m": 3.0},
	{"name": "ClavicleL", "a": Vector3(-0.04, 0.66, 0), "b": Vector3(-0.19, 0.66, 0), "r": 0.045},
	{"name": "ClavicleR", "a": Vector3(0.04, 0.66, 0), "b": Vector3(0.19, 0.66, 0), "r": 0.045},
	{"name": "UpperArmL", "a": Vector3(-0.24, 0.60, 0), "b": Vector3(-0.26, 0.38, 0.02), "r": 0.05},
	{"name": "UpperArmR", "a": Vector3(0.24, 0.60, 0), "b": Vector3(0.26, 0.38, 0.02), "r": 0.05},
	{
		"name": "LowerArmL",
		"a": Vector3(-0.26, 0.31, 0.05),
		"b": Vector3(-0.18, 0.24, 0.2),
		"r": 0.04
	},
	{"name": "LowerArmR", "a": Vector3(0.26, 0.31, 0.05), "b": Vector3(0.18, 0.24, 0.2), "r": 0.04},
	{"name": "HandL", "sphere": Vector3(-0.16, 0.21, 0.27), "r": 0.05, "m": 0.4},
	{"name": "HandR", "sphere": Vector3(0.16, 0.21, 0.27), "r": 0.05, "m": 0.4},
	{
		"name": "UpperLegL",
		"a": Vector3(-0.09, 0.07, 0),
		"b": Vector3(-0.09, 0.07, 0.4),
		"r": 0.075,
		"leg": true
	},
	{
		"name": "UpperLegR",
		"a": Vector3(0.09, 0.07, 0),
		"b": Vector3(0.09, 0.07, 0.4),
		"r": 0.075,
		"leg": true
	},
	{
		"name": "LowerLegL",
		"a": Vector3(-0.09, 0.0, 0.46),
		"b": Vector3(-0.09, -0.34, 0.46),
		"r": 0.055,
		"leg": true
	},
	{
		"name": "LowerLegR",
		"a": Vector3(0.09, 0.0, 0.46),
		"b": Vector3(0.09, -0.34, 0.46),
		"r": 0.055,
		"leg": true
	},
	{
		"name": "FootL",
		"box": Vector3(0.1, 0.07, 0.22),
		"at": Vector3(-0.09, -0.43, 0.52),
		"leg": true
	},
	{
		"name": "FootR",
		"box": Vector3(0.1, 0.07, 0.22),
		"at": Vector3(0.09, -0.43, 0.52),
		"leg": true
	},
]

## Joints: name -> [parent part, child part, anchor]. Names match RagdollCharacter's.
const JOINTS: Array[Array] = [
	["HipL", "UpperLegL", "Torso", Vector3(-0.09, 0.09, 0)],
	["HipR", "UpperLegR", "Torso", Vector3(0.09, 0.09, 0)],
	["Neck", "Torso", "Head", Vector3(0, 0.74, 0)],
	["ClavL", "Torso", "ClavicleL", Vector3(-0.04, 0.66, 0)],
	["ClavR", "Torso", "ClavicleR", Vector3(0.04, 0.66, 0)],
	["ShoulderL", "ClavicleL", "UpperArmL", Vector3(-0.23, 0.65, 0)],
	["ShoulderR", "ClavicleR", "UpperArmR", Vector3(0.23, 0.65, 0)],
	["ElbowL", "UpperArmL", "LowerArmL", Vector3(-0.26, 0.34, 0.03)],
	["ElbowR", "UpperArmR", "LowerArmR", Vector3(0.26, 0.34, 0.03)],
	["WristL", "LowerArmL", "HandL", Vector3(-0.17, 0.22, 0.24)],
	["WristR", "LowerArmR", "HandR", Vector3(0.17, 0.22, 0.24)],
	["KneeL", "UpperLegL", "LowerLegL", Vector3(-0.09, 0.03, 0.46)],
	["KneeR", "UpperLegR", "LowerLegR", Vector3(0.09, 0.03, 0.46)],
	["AnkleL", "LowerLegL", "FootL", Vector3(-0.09, -0.39, 0.46)],
	["AnkleR", "LowerLegR", "FootR", Vector3(0.09, -0.39, 0.46)],
]

## Joints that start locked solid, so each arm rides on its collarbone (a shrug lifts the whole
## arm). A chain of springy links per arm fights itself and drifts, and the exam only needs the
## torso, head and shoulders to move. go_limp() unlocks them so the arms flop.
const WELDED: Array[String] = ["ShoulderL", "ShoulderR", "ElbowL", "ElbowR", "WristL", "WristR"]

## Muscle per moving part: [part, parent part]. The torso is held relative to the (frozen) legs.
## Arms have none: shoulders, elbows and wrists are locked (see WELDED) until he goes limp.
const MUSCLES: Array[Array] = [
	["Torso", "UpperLegL"],
	["Head", "Torso"],
	["ClavicleL", "Torso"],
	["ClavicleR", "Torso"],
]

## Overall muscle strength. Lower = floppier.
@export var tone: float = 1.0

## Stress (0-100) shown as flushed skin and trembling.
var stress: float = 0.0
## Face: 0 = relaxed, 1 = straining (brows down, grimace).
var strain: float = 0.0
## Face: 0 = neutral, 1 = smiling.
var smile: float = 0.0
## 0 = closed, 1 = wide open (for the tongue exam).
var mouth_open: float = 0.0

## Muscle state, by part name: {body, parent, rest (Basis, parent-relative), offset (Basis),
## strength (0-1), inertia (scalar)}.
var muscles: Dictionary = {}

var _skin_material: StandardMaterial3D
var _brow_l: MeshInstance3D
var _brow_r: MeshInstance3D
var _mouth: MeshInstance3D
var _open_mouth: Node3D
var _rng := RandomNumberGenerator.new()
var _gravity: Vector3 = (
	Vector3.DOWN * float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
)


func _init() -> void:
	# Bodies and joints are built here, before _ready, so RagdollCharacter's @onready
	# references ($Torso, $Joints/ShoulderL...) find them.
	stress_sensitivity = 0.0
	_skin_material = _material(SKIN)
	for spec in PARTS:
		add_child(_build_part(spec))
	var joints := Node3D.new()
	joints.name = "Joints"
	add_child(joints)
	for spec in JOINTS:
		joints.add_child(_build_joint(spec))
	_build_face(get_node("Head"))


func _ready() -> void:
	super._ready()
	_rng.randomize()
	for spec in MUSCLES:
		var body: RigidBody3D = get_node(spec[0])
		var parent: RigidBody3D = get_node(spec[1])
		muscles[spec[0]] = {
			"body": body,
			"parent": parent,
			"rest": parent.transform.basis.inverse() * body.transform.basis,
			"offset": Basis(),
			"strength": 1.0,
			"inertia": _inertia_of(body),
			# Joint position in the parent's frame, and the parts it holds up.
			"anchor": parent.transform.affine_inverse() * _joint_anchor(spec[0]),
			"carried": _subtree(spec[0]).map(func(n): return get_node(n)),
		}


## Replaces RagdollCharacter's velocity-based stress: here the level decides the stress.
func _physics_process(_delta: float) -> void:
	if _is_frozen:
		return
	for part in muscles:
		_drive_muscle(muscles[part])


# --- Posing ---


## Raises (amount > 0) or lowers (< 0) one shoulder. side: 0 = screen-left, 1 = screen-right.
func set_shrug(side: int, amount: float) -> void:
	var part := "ClavicleL" if side == 0 else "ClavicleR"
	# Rotating about +z lowers the right clavicle's tip and raises the left's, so flip per side.
	var angle := clampf(amount, -1.0, 1.0) * SHRUG_ANGLE * (-1.0 if side == 0 else 1.0)
	set_muscle_offset(part, Basis(Vector3.BACK, angle))


## Turns the head: -1 = fully toward screen-left, +1 = toward screen-right.
func set_head_turn(amount: float) -> void:
	set_muscle_offset("Head", Basis(Vector3.UP, clampf(amount, -1.0, 1.0) * HEAD_TURN_ANGLE))


## Extra rotation (in the parent part's frame) on top of a part's sitting pose.
func set_muscle_offset(part: String, offset: Basis) -> void:
	if muscles.has(part):
		muscles[part]["offset"] = offset


## Back to the plain sitting pose, all muscles on.
func reset_pose() -> void:
	for part in muscles:
		muscles[part]["offset"] = Basis()
		muscles[part]["strength"] = 1.0
	for joint_name in WELDED:
		set_joint_locked(joint_name, true)


func set_muscle_strength(part: String, strength: float) -> void:
	if muscles.has(part):
		muscles[part]["strength"] = clampf(strength, 0.0, 1.0)


## Switches muscles off so those parts flop. No parts = everything above the waist, and the
## shoulders, elbows and wrists come unlocked too.
func go_limp(parts: Array = []) -> void:
	for part in parts if not parts.is_empty() else muscles.keys():
		set_muscle_strength(part, 0.0)
	if parts.is_empty():
		for joint_name in WELDED:
			set_joint_locked(joint_name, false)


## Locks (or frees) a shoulder, elbow or wrist.
func set_joint_locked(joint_name: String, locked: bool) -> void:
	var joint := get_node_or_null("Joints/" + joint_name) as Generic6DOFJoint3D
	if joint:
		joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, locked)
		joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, locked)
		joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, locked)


## A shove at a part (world-space impulse, N*s).
func poke(part: String, impulse: Vector3) -> void:
	var body := get_node_or_null(part) as RigidBody3D
	if body and not body.freeze:
		body.apply_central_impulse(impulse)


## Where a part is (world space): the outer tip for clavicles (where the doctor's hand goes),
## the centre for anything else.
func part_point(part: String) -> Vector3:
	var body := get_node(part) as Node3D
	if part.begins_with("Clavicle"):
		# Clavicles are built from the neck outward, so their +Y axis points at the tip.
		return body.global_position + body.global_transform.basis.y.normalized() * CLAVICLE_HALF
	return body.global_position


# --- Muscles ---


func _drive_muscle(m: Dictionary) -> void:
	var body: RigidBody3D = m["body"]
	var parent: RigidBody3D = m["parent"]
	var strength: float = m["strength"] * tone
	if body.freeze or strength <= 0.0:
		return
	var parent_basis := parent.global_transform.basis.orthonormalized()
	var target: Basis = parent_basis * m["offset"] * m["rest"]
	var current := body.global_transform.basis.orthonormalized()
	var error := _rotation_vector(target * current.inverse())
	var relative_spin := body.angular_velocity - parent.angular_velocity
	var accel := error * STIFFNESS * strength - relative_spin * DAMPING * sqrt(strength)
	if stress > 0.0:
		var shake := Vector3(
			_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)
		)
		accel += shake * TREMBLE_ACCEL * (stress / 100.0)
	accel = accel.limit_length(MAX_ACCEL)
	var torque: Vector3 = accel * float(m["inertia"])
	torque += _gravity_hold(m, _gravity) * minf(strength, 1.0)
	body.apply_torque(torque)
	if not parent.freeze:
		parent.apply_torque(-torque)


## Axis * angle (radians) of a rotation, taking the short way round.
static func _rotation_vector(rotation: Basis) -> Vector3:
	var q := rotation.get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var s := sqrt(maxf(1.0 - q.w * q.w, 0.0))
	if s < 0.0001:
		return Vector3.ZERO
	return Vector3(q.x, q.y, q.z) / s * (2.0 * acos(clampf(q.w, -1.0, 1.0)))


## Rough moment of inertia of one part about its joint: a rod (capsule) or ball.
static func _inertia_of(body: RigidBody3D) -> float:
	var length: float = body.get_meta("length", 0.2)
	return body.mass * length * length / 3.0 + 0.002


## Torque that exactly cancels gravity on everything a muscle holds up, about its joint.
static func _gravity_hold(m: Dictionary, gravity: Vector3) -> Vector3:
	var parent: RigidBody3D = m["parent"]
	var anchor: Vector3 = parent.global_transform * (m["anchor"] as Vector3)
	var torque := Vector3.ZERO
	for body in m["carried"]:
		torque -= (body.global_position - anchor).cross(gravity * body.mass)
	return torque


## The part and every part hanging off it through joints (away from the legs).
static func _subtree(part: String) -> Array[String]:
	var out: Array[String] = [part]
	var i := 0
	while i < out.size():
		for spec in JOINTS:
			if spec[1] == out[i] and not out.has(spec[2]):
				out.append(spec[2])
		i += 1
	return out


## Where a part's muscle pivots: the joint between it and its muscle parent.
static func _joint_anchor(part: String) -> Vector3:
	for spec in JOINTS:
		if spec[2] == part:
			return spec[3]
	return Vector3.ZERO


# --- Face ---


func _process(_delta: float) -> void:
	_skin_material.albedo_color = SKIN.lerp(FLUSH, clampf(stress / 100.0, 0.0, 1.0) * 0.7)
	var frown := clampf(strain, 0.0, 1.0)
	for brow in [_brow_l, _brow_r]:
		var sign := -1.0 if brow == _brow_l else 1.0
		brow.position.y = 0.055 - frown * 0.02
		brow.rotation.z = sign * frown * 0.35
	_mouth.scale = Vector3(1.0 + smile * 0.4 - frown * 0.2, 1.0 + frown * 1.6, 1.0)
	_mouth.position.y = -0.055 + smile * 0.006
	var open := clampf(mouth_open, 0.0, 1.0)
	_open_mouth.visible = open > 0.01
	_mouth.visible = not _open_mouth.visible
	_open_mouth.scale = Vector3(1.0, maxf(open, 0.01), 1.0)


## World position of the centre of the mouth opening.
func mouth_point() -> Vector3:
	return head.global_transform * MOUTH


# --- Building ---


func _build_part(spec: Dictionary) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = spec["name"]
	body.collision_layer = BODY_LAYER
	body.collision_mask = WORLD_LAYER
	body.angular_damp = 1.5
	body.linear_damp = 0.3
	var shape := CollisionShape3D.new()
	var mesh := MeshInstance3D.new()
	var length := 0.2

	if spec.has("sphere"):
		body.position = spec["sphere"]
		var sphere := SphereShape3D.new()
		sphere.radius = spec["r"]
		shape.shape = sphere
		var sm := SphereMesh.new()
		sm.radius = spec["r"]
		sm.height = spec["r"] * 2.0
		mesh.mesh = sm
		length = spec["r"] * 1.5
	elif spec.has("box"):
		body.position = spec["at"]
		var box := BoxShape3D.new()
		box.size = spec["box"]
		shape.shape = box
		var bm := BoxMesh.new()
		bm.size = spec["box"]
		mesh.mesh = bm
	else:
		var a: Vector3 = spec["a"]
		var b: Vector3 = spec["b"]
		length = a.distance_to(b) + spec["r"]
		body.transform = Transform3D(_basis_along(b - a), (a + b) * 0.5)
		var capsule := CapsuleShape3D.new()
		capsule.radius = spec["r"]
		capsule.height = a.distance_to(b) + spec["r"] * 2.0
		shape.shape = capsule
		var cm := CapsuleMesh.new()
		cm.radius = spec["r"]
		cm.height = capsule.height
		cm.radial_segments = 16
		cm.rings = 6
		mesh.mesh = cm

	body.mass = spec.get("m", 1.0 if not spec.has("box") else 0.5)
	body.set_meta("length", length)
	mesh.material_override = _part_material(spec["name"])
	body.add_child(shape)
	body.add_child(mesh)
	if spec.get("leg", false):
		body.freeze = true
		body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	return body


func _build_joint(spec: Array) -> Joint3D:
	# Generic6DOFJoint3D locks all rotation by default: a weld until unlocked.
	var joint: Joint3D = Generic6DOFJoint3D.new() if spec[0] in WELDED else PinJoint3D.new()
	joint.name = spec[0]
	joint.position = spec[3]
	joint.node_a = NodePath("../../" + spec[1])
	joint.node_b = NodePath("../../" + spec[2])
	return joint


func _build_face(head: Node3D) -> void:
	var r := 0.13
	var front := r * 0.92
	for x in [-0.045, 0.045]:
		head.add_child(_face_part(SphereMesh.new(), Vector3(x, 0.02, front), 0.022, DARK))
	_brow_l = _face_part(BoxMesh.new(), Vector3(-0.047, 0.055, front - 0.005), 0.0, HAIR)
	_brow_r = _face_part(BoxMesh.new(), Vector3(0.047, 0.055, front - 0.005), 0.0, HAIR)
	for brow in [_brow_l, _brow_r]:
		(brow.mesh as BoxMesh).size = Vector3(0.05, 0.01, 0.02)
		head.add_child(brow)
	_mouth = _face_part(
		BoxMesh.new(), Vector3(0, -0.055, front - 0.012), 0.0, Color(0.55, 0.2, 0.22)
	)
	(_mouth.mesh as BoxMesh).size = Vector3(0.06, 0.012, 0.02)
	head.add_child(_mouth)
	_open_mouth = _build_open_mouth()
	head.add_child(_open_mouth)
	var nose := _face_part(SphereMesh.new(), Vector3(0, -0.012, r), 0.022, SKIN)
	nose.material_override = _skin_material
	head.add_child(nose)
	# Hair: a slightly bigger, flattened cap over the top and back of the head.
	var hair := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = r * 1.05
	hm.height = r * 1.05
	hm.is_hemisphere = true
	hair.mesh = hm
	hair.position = Vector3(0, r * 0.38, -0.02)
	hair.material_override = _material(HAIR)
	head.add_child(hair)


## The wide-open mouth: lips around a dark cavity with a row of top teeth. Scaled in y by
## mouth_open; hidden when closed.
func _build_open_mouth() -> Node3D:
	var mouth := Node3D.new()
	mouth.name = "OpenMouth"
	mouth.position = MOUTH
	mouth.visible = false
	var lips := _face_part(SphereMesh.new(), Vector3(0, 0, -0.006), 1.0, LIP)
	lips.scale = Vector3(0.05, 0.036, 0.012)
	mouth.add_child(lips)
	var cavity := _face_part(SphereMesh.new(), Vector3(0, 0, -0.003), 1.0, MOUTH_DARK)
	cavity.scale = Vector3(0.042, 0.029, 0.012)
	mouth.add_child(cavity)
	var teeth := _face_part(BoxMesh.new(), Vector3(0, 0.022, 0.006), 0.0, TEETH)
	(teeth.mesh as BoxMesh).size = Vector3(0.05, 0.008, 0.008)
	mouth.add_child(teeth)
	return mouth


func _face_part(mesh: Mesh, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
	if mesh is SphereMesh:
		mesh.radius = radius
		mesh.height = radius * 2.0
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = pos
	part.material_override = _material(color)
	return part


func _part_material(part: String) -> Material:
	if part in ["Head", "HandL", "HandR", "LowerArmL", "LowerArmR"]:
		return _skin_material
	if part.begins_with("Foot"):
		return _material(SHOE)
	if part.contains("Leg"):
		return _material(PANTS)
	return _material(GOWN)


static func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat


## A basis whose Y axis points along `dir` (capsules are built along Y).
static func _basis_along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var helper := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := helper.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)
