extends GutTest

## The seated active-ragdoll patient: built correctly, holds still, poses, and flops.

var _world: Node3D
var _patient: PatientRagdoll


func before_each():
	_world = Node3D.new()
	add_child(_world)
	var table := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 0.12, 1.0)
	shape.shape = box
	table.add_child(shape)
	table.position = Vector3(0, -0.06, -0.12)
	_world.add_child(table)
	_patient = PatientRagdoll.new()
	_world.add_child(_patient)


func after_each():
	_world.free()


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func test_builds_every_part_and_joint():
	for spec in PatientRagdoll.PARTS:
		assert_true(_patient.get_node_or_null(spec["name"]) is RigidBody3D, spec["name"])
	for spec in PatientRagdoll.JOINTS:
		assert_not_null(_patient.get_node_or_null("Joints/" + spec[0]), spec[0])
	# RagdollCharacter's own references resolve too.
	assert_not_null(_patient.torso, "torso")
	assert_not_null(_patient.shoulder_l, "shoulder_l")
	assert_not_null(_patient.knee_r, "knee_r")


func test_legs_are_frozen_and_upper_body_moves():
	assert_true(_patient.get_node("UpperLegL").freeze, "Legs are fixed: he's sitting")
	assert_false(_patient.torso.freeze, "The torso is free")
	assert_false(_patient.head.freeze, "The head is free")


func test_holds_the_sitting_pose():
	var head_start := _patient.head.global_position
	var hand_start := _patient.hand_l.global_position
	await _settle(150)
	assert_lt(_patient.head.global_position.distance_to(head_start), 0.03, "Head stays put")
	assert_lt(_patient.hand_l.global_position.distance_to(hand_start), 0.06, "Hand stays put")


func test_shrug_raises_and_lowers_a_shoulder():
	await _settle(30)
	var start := _patient.part_point("ClavicleL")
	_patient.set_shrug(0, 1.0)
	await _settle(90)
	assert_gt(_patient.part_point("ClavicleL").y, start.y + 0.02, "Shrug up raises the tip")
	_patient.set_shrug(0, -1.0)
	await _settle(90)
	assert_lt(_patient.part_point("ClavicleL").y, start.y - 0.02, "Shrug down lowers it")


func test_head_turn_points_the_face_sideways():
	_patient.set_head_turn(1.0)
	await _settle(90)
	assert_gt(_patient.head.global_transform.basis.z.x, 0.4, "+1 turns toward screen-right")
	_patient.set_head_turn(-1.0)
	await _settle(120)
	assert_lt(_patient.head.global_transform.basis.z.x, -0.4, "-1 turns toward screen-left")


func test_recovers_from_a_shove():
	var head_start := _patient.head.global_position
	_patient.poke("Head", Vector3(1.5, 0, 0))
	await _settle(120)
	assert_lt(_patient.head.global_position.distance_to(head_start), 0.04, "Springs back")


func test_going_limp_makes_him_flop():
	var head_start := _patient.head.global_position
	_patient.go_limp()
	await _settle(150)
	assert_lt(_patient.head.global_position.y, head_start.y - 0.2, "Head drops when limp")


func test_reset_pose_brings_him_back():
	_patient.go_limp()
	_patient.reset_pose()
	for part in _patient.muscles:
		assert_eq(_patient.muscles[part]["strength"], 1.0, "%s muscle back on" % part)


func test_ragdoll_api_still_works():
	watch_signals(_patient)
	_patient.push_body_part("Torso", Vector3(0, 0.1, 0))
	assert_signal_emitted(_patient, "ragdoll_manipulated")
	var state := _patient.get_ragdoll_state()
	assert_true(state["bodies"].has("ClavicleL"), "State includes the extra parts")


func test_does_not_add_stress_by_itself():
	GameState.reset_stress()
	_patient.poke("Head", Vector3(3, 0, 0))
	await _settle(30)
	assert_eq(GameState.stress, 0.0, "Stress is the level's job, not the ragdoll's")


func test_mouth_opens_and_closes():
	_patient.mouth_open = 1.0
	_patient._process(0.0)
	var open_mouth := _patient.head.get_node("OpenMouth") as Node3D
	assert_true(open_mouth.visible, "Open mouth shows")
	_patient.mouth_open = 0.0
	_patient._process(0.0)
	assert_false(open_mouth.visible, "Closed again")
	assert_almost_eq(
		_patient.mouth_point(),
		_patient.head.global_transform * PatientRagdoll.MOUTH,
		Vector3.ONE * 0.0001
	)
