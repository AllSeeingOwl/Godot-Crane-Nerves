extends GutTest

## The 3D exam room a level can put behind its HUD.

var _stage: ExamStage3D


func before_each():
	_stage = ExamStage3D.new()
	_stage.size = Vector2(1152, 648)
	add_child(_stage)


func after_each():
	_stage.free()


func test_builds_office_patient_and_camera():
	assert_not_null(_stage.office, "Office")
	assert_not_null(_stage.patient, "Patient")
	assert_true(_stage.camera.current, "Its camera is active in its own viewport")
	assert_true(_stage.viewport.own_world_3d, "Own physics world, separate from other stages")
	assert_eq(_stage.patient.position, ExamStage3D.SEAT, "Patient sits on the table")


func test_office_static_people_are_hidden():
	assert_false(_stage.office.get_node("PatientCharacter").visible, "Old static patient hidden")
	assert_false(_stage.office.get_node("DoctorCharacter").visible, "Old static doctor hidden")


func test_hands_can_be_placed_and_hidden():
	assert_false(_stage.hands[0].visible, "Hands start hidden")
	_stage.place_hand(0, Vector3(0, 1.6, 0.4), Vector3(0, 1, 1), 50.0)
	assert_true(_stage.hands[0].visible, "Placed hand shows")
	assert_eq(_stage.hands[0].position, Vector3(0, 1.6, 0.4), "...where asked")
	_stage.hide_hands()
	assert_false(_stage.hands[0].visible, "hide_hands hides them")


func test_patient_sits_in_front_of_the_camera():
	var head := _stage.to_screen(_stage.patient.part_point("Head"))
	assert_between(head.x, 400.0, 750.0, "Head is near the middle horizontally")
	assert_between(head.y, 100.0, 330.0, "Head is in the upper half, below the HUD")
