extends Control

## Level select. Level 1 is always open; each other level unlocks once the one before it has
## been passed. Passed levels are marked, and progress can be wiped with Reset Progress.

const PASSED_SUFFIX: String = "  [PASSED]"
const DEV_SUFFIX: String = "  [DEV]"
## Developer backdoor shortcut: Ctrl+Shift+U opens every level for this session.
const DEV_UNLOCK_KEY: Key = KEY_U

## Each level button's text as written in the scene, before any status suffix.
var _base_texts: Dictionary = {}

@onready var _grid: GridContainer = $MarginContainer/VBoxContainer/GridContainer
@onready var _reset_dialog: ConfirmationDialog = $ResetDialog


func _ready() -> void:
	AudioManager.enter_menu()
	$MarginContainer/VBoxContainer/BottomRow/BackButton.pressed.connect(_on_back_pressed)
	$MarginContainer/VBoxContainer/BottomRow/ResetButton.pressed.connect(
		_reset_dialog.popup_centered
	)
	_reset_dialog.confirmed.connect(_on_reset_confirmed)

	for button in level_buttons():
		var level_id: int = button.name.to_int()
		_base_texts[level_id] = button.text
		button.pressed.connect(_on_level_pressed.bind(level_id))
	refresh()


## The grid's level buttons (named after their level id).
func level_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child in _grid.get_children():
		if child is Button:
			buttons.append(child)
	return buttons


## Updates every button from the current progress: locked, open, or passed.
func refresh() -> void:
	for button in level_buttons():
		var level_id: int = button.name.to_int()
		var text: String = _base_texts.get(level_id, button.text)
		if not LevelManager.has_level(level_id):
			button.disabled = true
			button.tooltip_text = "Coming soon"
		elif not GameState.is_level_unlocked(level_id):
			button.disabled = true
			button.tooltip_text = "Pass level %d to unlock" % (level_id - 1)
		else:
			button.disabled = false
			button.tooltip_text = ""
			if GameState.is_level_completed(level_id):
				text += PASSED_SUFFIX
			elif GameState.dev_unlock_all and level_id > GameState.highest_unlocked_level:
				text += DEV_SUFFIX
		button.text = text


## Turns the developer backdoor on or off and updates the buttons.
func toggle_dev_unlock() -> void:
	GameState.dev_unlock_all = not GameState.dev_unlock_all
	refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if (
		key
		and key.pressed
		and not key.echo
		and key.keycode == DEV_UNLOCK_KEY
		and key.ctrl_pressed
		and key.shift_pressed
	):
		toggle_dev_unlock()
		get_viewport().set_input_as_handled()


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _on_level_pressed(level_id: int) -> void:
	LevelManager.load_level(level_id)


func _on_reset_confirmed() -> void:
	GameState.reset_progress()
	refresh()
