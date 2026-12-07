extends GutTest

## AudioManager: the sound registry, playback rules, captions and how it reacts to the game.

var _captions: Array = []


func before_each():
	GameState.reset_progress()
	AudioManager.clear_caption()
	AudioManager.set_failure({})
	AudioManager._last_played.clear()
	_captions.clear()
	AudioManager.caption_shown.connect(_on_caption)
	# Keep the real LevelManager from reacting to wins and losses.
	var lm = get_tree().root.get_node_or_null("LevelManager")
	if lm and GameState.game_over.is_connected(lm._on_game_over):
		GameState.game_over.disconnect(lm._on_game_over)
	if lm and GameState.level_won.is_connected(lm._on_level_won):
		GameState.level_won.disconnect(lm._on_level_won)


func after_each():
	AudioManager.caption_shown.disconnect(_on_caption)
	AudioManager.heartbeat_enabled = false
	AudioManager.set_muted(false)
	AudioManager.stop_music()
	AudioManager.stop_ambience()
	AudioManager.clear_caption()
	GameState.reset_progress()
	var lm = get_tree().root.get_node_or_null("LevelManager")
	if lm and not GameState.game_over.is_connected(lm._on_game_over):
		GameState.game_over.connect(lm._on_game_over)
	if lm and not GameState.level_won.is_connected(lm._on_level_won):
		GameState.level_won.connect(lm._on_level_won)


func _on_caption(speaker: String, text: String) -> void:
	_captions.append([speaker, text])


func test_every_registered_sound_loads():
	for sound_name in AudioManager.SOUNDS:
		var stream: AudioStream = AudioManager.get_stream(sound_name)
		assert_not_null(stream, "Sound '%s' should load" % sound_name)
		if stream:
			assert_gt(stream.get_length(), 0.0, "Sound '%s' should not be empty" % sound_name)


func test_every_audio_file_is_registered():
	for folder in ["sfx", "music", "ambience", "voice"]:
		var dir := DirAccess.open("res://assets/audio/" + folder)
		assert_not_null(dir, "assets/audio/%s should exist" % folder)
		if dir == null:
			continue
		for file in dir.get_files():
			if file.ends_with(".wav"):
				var sound_name := file.get_basename()
				assert_eq(
					AudioManager.SOUNDS.get(sound_name, ""),
					folder,
					"%s/%s should be in AudioManager.SOUNDS" % [folder, file]
				)


func test_loops_are_set_to_loop():
	for sound_name in AudioManager.LOOPING:
		var stream := AudioManager.get_stream(sound_name) as AudioStreamWAV
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s should loop" % sound_name)
		assert_gt(stream.loop_end, 0, "%s should have a loop end" % sound_name)


func test_one_shots_do_not_loop():
	var stream := AudioManager.get_stream("squeak") as AudioStreamWAV
	assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "Effects should not loop")


func test_audio_buses_exist():
	for bus in ["Music", "Ambience", "SFX", "Voice"]:
		assert_ne(AudioServer.get_bus_index(bus), -1, "Bus '%s' should exist" % bus)


func test_unknown_sound_is_skipped():
	assert_false(AudioManager.play_sfx("no_such_sound"), "Unknown sounds should be skipped")
	assert_null(AudioManager.get_stream("no_such_sound"), "Unknown sounds have no stream")


func test_cooldown_stops_repeats():
	assert_true(AudioManager.play_sfx("correct", 5.0), "First play goes through")
	assert_false(AudioManager.play_sfx("correct", 5.0), "A repeat within the cooldown is skipped")
	assert_true(AudioManager.play_sfx("wrong", 5.0), "Other sounds are unaffected")


func test_heart_monitor_speeds_up_with_stress():
	var calm := AudioManager.beep_interval(0.0)
	var mid := AudioManager.beep_interval(50.0)
	var panic := AudioManager.beep_interval(100.0)
	assert_gt(calm, mid, "Beeps get faster as stress rises")
	assert_gt(mid, panic, "Beeps get faster as stress rises")
	assert_eq(AudioManager.beep_interval(500.0), panic, "Stress beyond 100 is clamped")


func test_say_shows_a_caption():
	AudioManager.say(Dialogue.DOCTOR, "Hello.")
	assert_eq(AudioManager.caption_text(), "Doctor: Hello.", "Caption names the speaker")
	assert_eq(_captions, [[Dialogue.DOCTOR, "Hello."]], "caption_shown is emitted")


func test_entering_a_level_starts_the_heart_monitor_and_intro():
	AudioManager.enter_level(4)
	assert_true(AudioManager.heartbeat_enabled, "The heart monitor runs in a level")
	assert_eq(_captions, [[Dialogue.DOCTOR, Dialogue.intro_for(4)]], "The doctor introduces it")


func test_entering_a_menu_stops_the_heart_monitor():
	AudioManager.enter_level(1)
	AudioManager.enter_menu()
	assert_false(AudioManager.heartbeat_enabled, "No heart monitor on menus")


func test_failure_uses_a_generic_patient_line():
	GameState.current_level_id = 2
	GameState.lose_level()
	assert_eq(_captions.size(), 1, "One caption on failure")
	assert_eq(_captions[0][0], Dialogue.PATIENT, "The patient speaks")
	assert_has(Dialogue.FAIL_LINES, _captions[0][1], "It's one of the generic failure lines")
	assert_false(AudioManager.heartbeat_enabled, "The heart monitor stops")


func test_special_failure_is_used_once():
	AudioManager.set_failure(Dialogue.VOMIT)
	GameState.lose_level("vomit")
	assert_eq(_captions[-1], [Dialogue.DOCTOR, Dialogue.VOMIT["line"]], "The special line plays")

	GameState.is_game_over = false
	GameState.lose_level("again")
	assert_has(Dialogue.FAIL_LINES, _captions[-1][1], "The next failure is generic again")


func test_passing_a_level_and_the_whole_exam():
	GameState.current_level_id = 3
	GameState.win_level()
	assert_has(Dialogue.WIN_LINES, _captions[-1][1], "A win line after passing a level")

	GameState.current_level_id = GameState.MAX_LEVEL_ID
	GameState.win_level()
	assert_eq(_captions[-1][1], Dialogue.EXAM_COMPLETE_LINE, "A special line after the last")


func test_mute_toggles_the_master_bus():
	var master := AudioServer.get_bus_index("Master")
	AudioManager.toggle_mute()
	assert_true(AudioServer.is_bus_mute(master), "M mutes")
	AudioManager.toggle_mute()
	assert_false(AudioServer.is_bus_mute(master), "M again unmutes")


func test_every_level_has_an_intro_line():
	for level_id in range(GameState.MIN_LEVEL_ID, GameState.MAX_LEVEL_ID + 1):
		assert_ne(Dialogue.intro_for(level_id), "", "Level %d needs an intro line" % level_id)


func test_special_failures_name_real_stingers():
	for failure in [
		Dialogue.EYE_POKE,
		Dialogue.VOMIT,
		Dialogue.DISLOCATION,
		Dialogue.NECK_CRACK,
		Dialogue.SWALLOWED_TONGUE
	]:
		assert_true(AudioManager.SOUNDS.has(failure["stinger"]), "%s exists" % failure["stinger"])
		assert_true(failure["speaker"] in [Dialogue.DOCTOR, Dialogue.PATIENT], "Speaker is known")


func test_base_level_lose_sets_game_over():
	var level := BaseLevel.new()
	add_child(level)
	level.lose_level("test")
	assert_true(GameState.is_game_over, "Losing a level sets the game-over flag")
	level.free()
