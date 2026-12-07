extends GutTest

const LEVEL_SELECT_SCENE: String = "res://scenes/ui/level_select.tscn"

var _screen


func before_each():
	GameState.reset_progress()


func after_each():
	if is_instance_valid(_screen):
		_screen.free()
	GameState.reset_progress()


func _open_screen():
	_screen = load(LEVEL_SELECT_SCENE).instantiate()
	add_child(_screen)
	return _screen


func _button(level_id: int) -> Button:
	return _screen.get_node("MarginContainer/VBoxContainer/GridContainer/%d" % level_id)


func test_fresh_game_only_level_one_is_open():
	_open_screen()
	assert_false(_button(1).disabled, "Level 1 is always playable")
	for level_id in range(2, GameState.MAX_LEVEL_ID + 1):
		assert_true(_button(level_id).disabled, "Level %d starts locked" % level_id)
	assert_eq(_button(2).tooltip_text, "Pass level 1 to unlock", "Locked levels say how to unlock")


func test_passed_levels_are_marked_and_the_next_is_open():
	GameState.highest_unlocked_level = 3
	GameState.completed_levels.assign([1, 2])
	_open_screen()
	assert_string_ends_with(_button(1).text, "[PASSED]", "Level 1 is marked passed")
	assert_string_ends_with(_button(2).text, "[PASSED]", "Level 2 is marked passed")
	assert_false(_button(3).disabled, "Level 3 is unlocked")
	assert_false(_button(3).text.ends_with("[PASSED]"), "Level 3 isn't passed yet")
	assert_true(_button(4).disabled, "Level 4 is still locked")


func test_reset_progress_relocks_levels():
	GameState.highest_unlocked_level = 5
	GameState.completed_levels.assign([1, 2, 3, 4])
	_open_screen()
	_screen._on_reset_confirmed()
	assert_true(_button(2).disabled, "Level 2 is locked again after a reset")
	assert_false(_button(1).text.ends_with("[PASSED]"), "The passed mark is cleared")
	assert_eq(GameState.highest_unlocked_level, 1, "GameState progress is wiped")


func test_refreshing_twice_does_not_repeat_the_passed_mark():
	GameState.completed_levels.assign([1])
	GameState.highest_unlocked_level = 2
	_open_screen()
	_screen.refresh()
	assert_eq(_button(1).text.count("[PASSED]"), 1, "The mark is added once")
