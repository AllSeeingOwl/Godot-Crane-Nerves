## Global GameState singleton managing game state, stress, level progression, and persistence.
extends Node

# --- Signals ---
## Emitted when stress value changes.
signal stress_changed(new_stress: float, delta: float)

## Emitted when a level is completed / won.
signal level_completed(level_id: int)

## Emitted when a level is won (for backwards compatibility).
signal level_won

## Emitted when game over / level lost occurs with a descriptive failure reason.
signal game_over(reason: String)

# --- Constants ---
const MIN_STRESS: float = 0.0
const MAX_STRESS: float = 100.0

const MIN_LEVEL_ID: int = 1
const MAX_LEVEL_ID: int = 9

const SAVE_FILE_PATH: String = "user://game_state.save"
## Bumped when the save format changes. Saves from a newer version are ignored.
const SAVE_VERSION: int = 1

const LEVEL_LOSE_REASONS: Dictionary = {
	1: "Patient got too stressed from the smells!",
	2: "Patient got too stressed from struggling to see!",
	3: "Patient got too stressed during the eye exam!",
	4: "Patient couldn't tolerate the facial exam!",
	5: "Patient couldn't follow the facial nerve commands!",
	6: "Patient became overwhelmed by the hearing exam!",
	7: "Patient got too stressed from the gag reflex test!",
	8: "Patient got too stressed from the resistance tests!",
	9: "Patient got too stressed from the tongue examination!",
	10: "Total systemic failure! The crisis was too much."
}

# --- Public Variables ---
var stress: float = 0.0
var current_level_id: int = 1
var highest_unlocked_level: int = 1
var completed_levels: Array[int] = []
var is_game_over: bool = false

## Where progress is saved. The test suite points this at a throwaway file.
var save_path: String = SAVE_FILE_PATH
## When true, progress is saved automatically each time a level is passed.
var autosave_enabled: bool = true
## Developer backdoor: opens every level for this session (toggled with Ctrl+Shift+U on the
## level select). Never saved, and it doesn't mark anything as passed.
var dev_unlock_all: bool = false


func _ready() -> void:
	load_game_state()


# --- Public Methods ---

## Adds or subtracts stress, clamping between 0.0 and 100.0.
func add_stress(amount: float) -> void:
	if is_game_over:
		return
	var old_stress: float = stress
	stress = clamp(stress + amount, MIN_STRESS, MAX_STRESS)
	var delta: float = stress - old_stress
	stress_changed.emit(stress, delta)

	if stress >= MAX_STRESS:
		lose_level()


## Explicitly sets stress to a target value.
func set_stress(value: float) -> void:
	var delta: float = value - stress
	add_stress(delta)


## Resets stress back to 0.0.
func reset_stress() -> void:
	var delta: float = -stress
	stress = 0.0
	stress_changed.emit(stress, delta)


## Sets the active level ID (MIN_LEVEL_ID to MAX_LEVEL_ID).
func set_current_level(level_id: int) -> void:
	current_level_id = clamp(level_id, MIN_LEVEL_ID, MAX_LEVEL_ID)
	if current_level_id > highest_unlocked_level:
		highest_unlocked_level = current_level_id


## Triggers level completion / win state.
func win_level() -> void:
	if is_game_over:
		return
	if not completed_levels.has(current_level_id):
		completed_levels.append(current_level_id)

	if current_level_id < MAX_LEVEL_ID:
		highest_unlocked_level = max(highest_unlocked_level, current_level_id + 1)

	if autosave_enabled:
		save_game_state()

	level_completed.emit(current_level_id)
	level_won.emit()


## Triggers level failure / lose state with a failure reason.
func lose_level(reason: String = "") -> void:
	if is_game_over:
		return
	is_game_over = true
	var fail_reason: String = reason
	if fail_reason.is_empty():
		fail_reason = LEVEL_LOSE_REASONS.get(
			current_level_id, "Patient got too stressed!"
		)
	game_over.emit(fail_reason)


## Advances to the next level if within bounds. Returns true if advanced.
func next_level() -> bool:
	if current_level_id < MAX_LEVEL_ID:
		set_current_level(current_level_id + 1)
		reset_stress()
		is_game_over = false
		return true
	return false


## True if the player may start `level_id`: level 1 always, any other once the one
## before it has been passed (or any level while dev_unlock_all is on).
func is_level_unlocked(level_id: int) -> bool:
	if level_id < MIN_LEVEL_ID or level_id > MAX_LEVEL_ID:
		return false
	return dev_unlock_all or level_id <= highest_unlocked_level


## True if `level_id` has been passed at least once.
func is_level_completed(level_id: int) -> bool:
	return completed_levels.has(level_id)


## Resets the entire game state to initial state (in memory only; the save is untouched).
func reset_state() -> void:
	reset_stress()
	current_level_id = MIN_LEVEL_ID
	highest_unlocked_level = MIN_LEVEL_ID
	completed_levels.clear()
	is_game_over = false
	dev_unlock_all = false


## Wipes all progress, in memory and on disk, so only level 1 is unlocked again.
func reset_progress() -> void:
	reset_state()
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)


## Saves progress (unlocked and completed levels) to `save_path`. Returns true on success.
## Stress isn't saved: every level starts at zero stress anyway.
func save_game_state() -> bool:
	var save_data: Dictionary = {
		"version": SAVE_VERSION,
		"current_level_id": current_level_id,
		"highest_unlocked_level": highest_unlocked_level,
		"completed_levels": completed_levels,
	}
	var file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if not file:
		push_warning("Could not save progress to %s" % save_path)
		return false
	file.store_string(JSON.stringify(save_data))
	return true


## Loads progress from `save_path`. Returns false, leaving the state untouched, if there is
## no save or it can't be read. Out-of-range values in the save are clamped or dropped.
func load_game_state() -> bool:
	if not FileAccess.file_exists(save_path):
		return false

	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if not file:
		return false

	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_warning("Ignoring unreadable save file %s" % save_path)
		return false

	var save_data: Variant = json.get_data()
	if typeof(save_data) != TYPE_DICTIONARY:
		return false
	if int(save_data.get("version", SAVE_VERSION)) > SAVE_VERSION:
		push_warning("Ignoring save file from a newer version of the game")
		return false

	completed_levels.clear()
	var comp: Variant = save_data.get("completed_levels", [])
	if typeof(comp) == TYPE_ARRAY:
		for lvl in comp:
			var id := int(lvl)
			if id >= MIN_LEVEL_ID and id <= MAX_LEVEL_ID and not completed_levels.has(id):
				completed_levels.append(id)
	completed_levels.sort()

	# Passing a level always unlocks the next, even if the saved value says otherwise.
	var unlocked := int(save_data.get("highest_unlocked_level", MIN_LEVEL_ID))
	for id in completed_levels:
		unlocked = max(unlocked, id + 1)
	highest_unlocked_level = clamp(unlocked, MIN_LEVEL_ID, MAX_LEVEL_ID)
	current_level_id = clamp(
		int(save_data.get("current_level_id", MIN_LEVEL_ID)), MIN_LEVEL_ID, highest_unlocked_level
	)
	return true
