extends GutTest

## Saving progress and unlocking levels. Saves go to the throwaway file set up by
## tests/pre_run_hook.gd, never the player's real save.


func before_each():
	GameState.reset_progress()
	# Keep the real LevelManager from reacting (e.g. win_level() advancing to the next level).
	var lm = get_tree().root.get_node_or_null("LevelManager")
	if lm and GameState.game_over.is_connected(lm._on_game_over):
		GameState.game_over.disconnect(lm._on_game_over)
	if lm and GameState.level_won.is_connected(lm._on_level_won):
		GameState.level_won.disconnect(lm._on_level_won)


func after_each():
	GameState.reset_progress()
	var lm = get_tree().root.get_node_or_null("LevelManager")
	if lm and not GameState.game_over.is_connected(lm._on_game_over):
		GameState.game_over.connect(lm._on_game_over)
	if lm and not GameState.level_won.is_connected(lm._on_level_won):
		GameState.level_won.connect(lm._on_level_won)


func test_save_and_load_game_state():
	GameState.set_current_level(2)
	GameState.add_stress(35.0)
	GameState.win_level()

	assert_true(GameState.save_game_state(), "save_game_state() should succeed")

	GameState.reset_state()
	assert_eq(GameState.current_level_id, 1, "Level reset")
	assert_eq(GameState.highest_unlocked_level, 1, "Unlocks reset")

	var loaded = GameState.load_game_state()
	assert_true(loaded, "load_game_state() should return true")
	assert_eq(GameState.current_level_id, 2, "Saved level ID should be restored")
	assert_eq(GameState.highest_unlocked_level, 3, "Saved unlocks should be restored")
	assert_true(GameState.completed_levels.has(2), "Saved completed levels should be restored")
	assert_eq(GameState.stress, 0.0, "Stress is per-level and isn't restored")


func test_winning_a_level_autosaves():
	GameState.set_current_level(1)
	GameState.win_level()
	GameState.reset_state()

	assert_true(GameState.load_game_state(), "A save should exist after passing a level")
	assert_eq(GameState.highest_unlocked_level, 2, "The autosave should include the unlock")
	assert_true(GameState.is_level_completed(1), "The autosave should include the pass")


func test_level_unlocking():
	assert_true(GameState.is_level_unlocked(1), "Level 1 is always unlocked")
	assert_false(GameState.is_level_unlocked(2), "Level 2 starts locked")
	assert_false(GameState.is_level_unlocked(0), "Out-of-range levels are never unlocked")

	GameState.current_level_id = 1
	GameState.win_level()
	assert_true(GameState.is_level_unlocked(2), "Passing level 1 unlocks level 2")
	assert_false(GameState.is_level_unlocked(3), "Level 3 stays locked")
	assert_true(GameState.is_level_completed(1), "Level 1 is marked passed")
	assert_false(GameState.is_level_completed(2), "Level 2 isn't passed yet")


func test_losing_a_level_unlocks_nothing():
	GameState.current_level_id = 1
	GameState.lose_level("oops")
	assert_false(GameState.is_level_unlocked(2), "Failing level 1 must not unlock level 2")
	assert_false(GameState.is_level_completed(1), "Failing level 1 must not mark it passed")


func test_reset_progress_wipes_the_save():
	GameState.current_level_id = 1
	GameState.win_level()
	assert_true(FileAccess.file_exists(GameState.save_path), "Passing a level writes a save")

	GameState.reset_progress()
	assert_false(FileAccess.file_exists(GameState.save_path), "reset_progress() deletes the save")
	assert_false(GameState.is_level_unlocked(2), "reset_progress() locks levels again")
	assert_false(GameState.load_game_state(), "There is nothing left to load")


func test_load_without_a_save_changes_nothing():
	GameState.reset_progress()
	GameState.highest_unlocked_level = 4
	assert_false(GameState.load_game_state(), "load_game_state() fails without a save")
	assert_eq(GameState.highest_unlocked_level, 4, "A failed load leaves progress untouched")


func test_load_ignores_a_corrupt_save():
	_write_save("this is not json {")
	GameState.highest_unlocked_level = 3
	assert_false(GameState.load_game_state(), "A corrupt save should not load")
	assert_eq(GameState.highest_unlocked_level, 3, "A corrupt save leaves progress untouched")


func test_load_ignores_a_save_from_a_newer_version():
	_write_save(
		JSON.stringify({"version": GameState.SAVE_VERSION + 1, "highest_unlocked_level": 9})
	)
	assert_false(GameState.load_game_state(), "A save from a newer version should not load")
	assert_eq(GameState.highest_unlocked_level, 1, "Progress stays as it was")


func test_load_cleans_up_out_of_range_values():
	_write_save(
		(
			JSON
			. stringify(
				{
					"highest_unlocked_level": 50,
					"current_level_id": -3,
					"completed_levels": [2, 2, 0, 12, "x"],
				}
			)
		)
	)
	assert_true(GameState.load_game_state(), "A save with odd values still loads")
	assert_eq(GameState.highest_unlocked_level, GameState.MAX_LEVEL_ID, "Unlocks are clamped")
	assert_eq(GameState.current_level_id, 1, "The current level is clamped")
	assert_eq(GameState.completed_levels, [2] as Array[int], "Bad and repeated ids are dropped")


func test_load_unlocks_the_level_after_each_passed_one():
	_write_save(JSON.stringify({"highest_unlocked_level": 1, "completed_levels": [1, 2, 3]}))
	assert_true(GameState.load_game_state(), "The save loads")
	assert_eq(GameState.highest_unlocked_level, 4, "Passing level 3 always unlocks level 4")


func _write_save(text: String) -> void:
	var file := FileAccess.open(GameState.save_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
