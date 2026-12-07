## Global AudioManager singleton: music, room ambience, sound effects, the heart-monitor beep
## and deadpan captions. Every sound is a WAV made from scratch by tools/generate_audio.py.
##
## It reacts to GameState on its own (level passed / failed, stress spikes) and clicks for every
## Button in the game, so most levels only call play_sfx() for their own signature sounds.
## Press M anywhere to mute or unmute.
extends Node

## Emitted when a caption is shown: who is speaking and what they say.
signal caption_shown(speaker: String, text: String)

## Every sound, by name, and the assets/audio/ folder it lives in.
const SOUNDS: Dictionary = {
	"room_tone": "ambience",
	"monitor_beep": "ambience",
	"menu_theme": "music",
	"pass_chime": "music",
	"exam_complete": "music",
	"fail_shutdown": "music",
	"fail_reboot": "music",
	"mouth_groove": "music",
	"ui_click": "sfx",
	"correct": "sfx",
	"wrong": "sfx",
	"squeak": "sfx",
	"boink": "sfx",
	"fork_hum": "sfx",
	"sniff": "sfx",
	"blech": "sfx",
	"whoosh": "sfx",
	"pin_tink": "sfx",
	"cotton_pat": "sfx",
	"squish": "sfx",
	"chomp": "sfx",
	"gag": "sfx",
	"pop": "sfx",
	"strain": "sfx",
	"slurp": "sfx",
	"spit": "sfx",
	"gulp": "sfx",
	"splat": "sfx",
	"murmur_doctor": "voice",
	"murmur_patient": "voice",
}
## Sounds that loop when played as music or ambience.
const LOOPING: Array[String] = ["room_tone", "menu_theme", "mouth_groove"]

const SFX_VOICES: int = 8
## Same sound played again within this many seconds is skipped (stops per-frame spam).
const DEFAULT_COOLDOWN: float = 0.08
## A single stress jump at least this big plays the "wrong" bonk.
const STRESS_SPIKE: float = 4.0
const STRESS_SPIKE_COOLDOWN: float = 0.4
## Heart-monitor beep interval at 0 and 100 stress (seconds).
const BEEP_INTERVAL_CALM: float = 1.1
const BEEP_INTERVAL_PANIC: float = 0.38
const CAPTION_SECONDS: float = 3.8
const CAPTION_FADE: float = 0.4

## Off makes play requests no-ops (useful when a test wants silence; captions still work).
var enabled: bool = true
## True while in a level: the heart monitor beeps faster as stress rises.
var heartbeat_enabled: bool = false
var muted: bool = false

var _streams: Dictionary = {}
var _last_played: Dictionary = {}
var _sfx: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _stinger: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _beep: AudioStreamPlayer
var _beep_timer: float = 0.0
var _pending_failure: Dictionary = {}

var _caption_layer: CanvasLayer
var _caption_panel: PanelContainer
var _caption_label: Label
var _caption_time_left: float = 0.0


func _ready() -> void:
	# Keep playing (and captioning) while the tree is paused for the result screens.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = _make_player("Music")
	_stinger = _make_player("Music")
	_ambience = _make_player("Ambience")
	_voice = _make_player("Voice")
	_beep = _make_player("Ambience")
	for i in SFX_VOICES:
		_sfx.append(_make_player("SFX"))
	_build_caption()

	GameState.level_won.connect(_on_level_won)
	GameState.game_over.connect(_on_game_over)
	GameState.stress_changed.connect(_on_stress_changed)
	get_tree().node_added.connect(_on_node_added)


# --- Playback ---


## The stream for a named sound, or null if there's no such sound.
func get_stream(sound_name: String) -> AudioStream:
	if _streams.has(sound_name):
		return _streams[sound_name]
	if not SOUNDS.has(sound_name):
		push_warning("AudioManager: unknown sound '%s'" % sound_name)
		return null
	var stream := load(sound_path(sound_name)) as AudioStream
	if stream is AudioStreamWAV and LOOPING.has(sound_name):
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	_streams[sound_name] = stream
	return stream


static func sound_path(sound_name: String) -> String:
	return "res://assets/audio/%s/%s.wav" % [SOUNDS.get(sound_name, "sfx"), sound_name]


## Plays a one-shot effect. Returns false if it was skipped (cooldown, unknown, disabled).
## `pitch_jitter` varies the pitch a little each time so repeats don't sound robotic.
func play_sfx(
	sound_name: String, cooldown: float = DEFAULT_COOLDOWN, pitch_jitter: float = 0.06
) -> bool:
	if not enabled or not _cooldown_ready(sound_name, cooldown):
		return false
	var stream := get_stream(sound_name)
	if stream == null:
		return false
	var player := _free_sfx_player()
	player.stream = stream
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.play()
	return true


## Plays a music track, looping if it's a loop. Does nothing if it's already playing.
func play_music(sound_name: String) -> void:
	if not enabled or (_music.playing and current_music() == sound_name):
		return
	var stream := get_stream(sound_name)
	if stream:
		_music.stream = stream
		_music.play()


func stop_music() -> void:
	_music.stop()


## Name of the music track playing, or "".
func current_music() -> String:
	return _name_of(_music.stream) if _music.playing else ""


## A one-off musical cue (pass chime, failure sting). Stops the music track first.
func play_stinger(sound_name: String) -> void:
	stop_music()
	if not enabled:
		return
	var stream := get_stream(sound_name)
	if stream:
		_stinger.stream = stream
		_stinger.play()


func start_ambience(sound_name: String = "room_tone") -> void:
	if not enabled or (_ambience.playing and _name_of(_ambience.stream) == sound_name):
		return
	var stream := get_stream(sound_name)
	if stream:
		_ambience.stream = stream
		_ambience.play()


func stop_ambience() -> void:
	_ambience.stop()


# --- Captions ---


## Shows a caption ("Doctor: ...") and plays that speaker's murmur under it.
func say(speaker: String, text: String) -> void:
	if text.is_empty():
		return
	_caption_label.text = "%s: %s" % [speaker.capitalize(), text]
	_caption_panel.visible = true
	_caption_panel.modulate.a = 1.0
	_caption_time_left = CAPTION_SECONDS
	caption_shown.emit(speaker, text)
	if enabled:
		var stream := get_stream("murmur_" + speaker)
		if stream:
			_voice.stream = stream
			_voice.pitch_scale = randf_range(0.95, 1.05)
			_voice.play()


func caption_text() -> String:
	return _caption_label.text if _caption_panel.visible else ""


func clear_caption() -> void:
	_caption_panel.visible = false
	_caption_time_left = 0.0


# --- Game flow ---


## Called by menus: calm music, no room tone or heart monitor.
func enter_menu() -> void:
	heartbeat_enabled = false
	_pending_failure = {}
	stop_ambience()
	_stinger.stop()
	play_music("menu_theme")


## Called by BaseLevel when a level starts: room tone, heart monitor, and the doctor's intro.
func enter_level(level_id: int) -> void:
	heartbeat_enabled = true
	_beep_timer = 0.0
	_pending_failure = {}
	stop_music()
	_stinger.stop()
	start_ambience("room_tone")
	say(Dialogue.DOCTOR, Dialogue.intro_for(level_id))


## Lets a level choose how its next failure sounds: a Dialogue entry such as Dialogue.VOMIT
## ({"stinger", "speaker", "line"}). Call it just before lose_level().
func set_failure(failure: Dictionary) -> void:
	_pending_failure = failure


## Interval between heart-monitor beeps at a given stress.
static func beep_interval(stress: float) -> float:
	return lerpf(BEEP_INTERVAL_CALM, BEEP_INTERVAL_PANIC, clampf(stress / 100.0, 0.0, 1.0))


func toggle_mute() -> void:
	set_muted(not muted)


func set_muted(value: bool) -> void:
	muted = value
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), muted)


func _process(delta: float) -> void:
	if _caption_time_left > 0.0:
		_caption_time_left -= delta
		_caption_panel.modulate.a = clampf(_caption_time_left / CAPTION_FADE, 0.0, 1.0)
		if _caption_time_left <= 0.0:
			_caption_panel.visible = false

	if heartbeat_enabled and enabled and not get_tree().paused:
		_beep_timer -= delta
		if _beep_timer <= 0.0:
			_beep_timer = beep_interval(GameState.stress)
			_beep.stream = get_stream("monitor_beep")
			_beep.play()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		toggle_mute()
		get_viewport().set_input_as_handled()


func _on_level_won() -> void:
	heartbeat_enabled = false
	_pending_failure = {}
	if GameState.current_level_id >= GameState.MAX_LEVEL_ID:
		play_stinger("exam_complete")
		say(Dialogue.DOCTOR, Dialogue.EXAM_COMPLETE_LINE)
	else:
		play_stinger("pass_chime")
		say(Dialogue.DOCTOR, Dialogue.pick(Dialogue.WIN_LINES))


func _on_game_over(_reason: String) -> void:
	heartbeat_enabled = false
	var failure := _pending_failure
	_pending_failure = {}
	play_stinger(failure.get("stinger", "fail_shutdown"))
	say(
		failure.get("speaker", Dialogue.PATIENT),
		failure.get("line", Dialogue.pick(Dialogue.FAIL_LINES))
	)


func _on_stress_changed(_new_stress: float, delta: float) -> void:
	if delta >= STRESS_SPIKE and not GameState.is_game_over:
		play_sfx("wrong", STRESS_SPIKE_COOLDOWN)


func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.pressed.is_connected(_on_button_pressed):
		node.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play_sfx("ui_click", 0.03, 0.0)


# --- Internals ---


func _make_player(bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


func _free_sfx_player() -> AudioStreamPlayer:
	for player in _sfx:
		if not player.playing:
			return player
	# All busy: cut off the one that has played longest.
	var oldest := _sfx[0]
	for player in _sfx:
		if player.get_playback_position() > oldest.get_playback_position():
			oldest = player
	return oldest


func _cooldown_ready(sound_name: String, cooldown: float) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound_name, -100000)) < int(cooldown * 1000.0):
		return false
	_last_played[sound_name] = now
	return true


func _name_of(stream: AudioStream) -> String:
	for sound_name in _streams:
		if _streams[sound_name] == stream:
			return sound_name
	return ""


func _build_caption() -> void:
	_caption_layer = CanvasLayer.new()
	_caption_layer.layer = 20
	add_child(_caption_layer)

	_caption_panel = PanelContainer.new()
	_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_panel.anchor_left = 0.15
	_caption_panel.anchor_right = 0.85
	_caption_panel.anchor_top = 1.0
	_caption_panel.anchor_bottom = 1.0
	_caption_panel.offset_top = -76
	_caption_panel.offset_bottom = -18
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.035, 0.82)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	_caption_panel.add_theme_stylebox_override("panel", style)
	_caption_layer.add_child(_caption_panel)

	_caption_label = Label.new()
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_label.add_theme_color_override("font_color", Color(0.93, 0.95, 0.9))
	_caption_label.add_theme_font_size_override("font_size", 20)
	_caption_panel.add_child(_caption_label)
	_caption_panel.visible = false
