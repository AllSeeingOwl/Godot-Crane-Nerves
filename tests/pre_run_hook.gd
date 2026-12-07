extends "res://addons/gut/hook_script.gd"

## Runs once before the whole GUT suite.

const TEST_SAVE_PATH: String = "user://test_game_state.save"


func run() -> void:
	# Level tests win and lose levels; don't let LevelManager swap out the test scene.
	var level_manager = gut.get_tree().root.get_node_or_null("LevelManager")
	if level_manager:
		level_manager.scene_changes_enabled = false

	# GameState loaded the real save when it started up. Point it at a throwaway file and
	# start from a clean slate, so tests neither see nor overwrite a player's progress.
	var game_state = gut.get_tree().root.get_node_or_null("GameState")
	if game_state:
		game_state.save_path = TEST_SAVE_PATH
		game_state.reset_progress()
