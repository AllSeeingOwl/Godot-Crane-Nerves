class_name Level8Accessory
extends BaseLevel

## Level 8: Accessory Nerve (XI) - Shoulder Shrug & Head Turn Against Resistance
## You play both sides at once: the doctor's hands (mouse) and the patient's muscles (arrow keys).
## Mechanics:
## - Left / Right mouse button: doctor presses on the patient's left / right side (hold to ramp up).
## - Left / Right arrow: patient pushes back with the left / right side (hold to ramp up).
## - Each side's displacement drifts toward (patient force - doctor force).
##   Keep every active side within BALANCE_TOLERANCE while the doctor applies at least
##   MIN_TEST_FORCE, for HOLD_TIME seconds, to pass a part.
## - Part 1 (Shrug): both shoulders at once. Part 2 (Turn Left) and Part 3 (Turn Right): one side.
## - The patient's muscles twitch at random. Overpowering either way adds stress; pressing the
##   shoulders unevenly adds stress; overpowering the patient badly is an instant loss.

enum Phase { SHRUG, TURN_LEFT, TURN_RIGHT, COMPLETED, FAILED }

const LEFT: int = 0
const RIGHT: int = 1

# --- Forces (0-100) ---
const PRESS_RATE: float = 70.0
const RELEASE_RATE: float = 90.0
const DISPLACEMENT_RESPONSIVENESS: float = 3.0

# --- Rules ---
const MIN_TEST_FORCE: float = 40.0
const BALANCE_TOLERANCE: float = 10.0
const HOLD_TIME: float = 2.5
const HOLD_DECAY_RATE: float = 0.5
const STRAIN_LIMIT: float = 30.0
const CATASTROPHE_LIMIT: float = 60.0
const UNBALANCED_LIMIT: float = 35.0

# --- Stress ---
const OVERPOWER_STRESS_PER_SEC: float = 12.0
const OVERSHOOT_STRESS_PER_SEC: float = 12.0
const UNBALANCED_STRESS_PER_SEC: float = 10.0

# --- Patient twitches ---
const TWITCH_INTERVAL_MIN: float = 1.0
const TWITCH_INTERVAL_MAX: float = 3.0
const TWITCH_STRENGTH_MIN: float = 15.0
const TWITCH_STRENGTH_MAX: float = 30.0
const TWITCH_DECAY_RATE: float = 25.0

## How far the shoulders / head move per point of displacement (40 = full shrug or turn).
const POSE_RANGE: float = 40.0
## Shove (N*s) per point of a new twitch, so the noodle-patient visibly jerks.
const TWITCH_SHOVE: float = 0.012
const BAR_BASES: Array[Vector2] = [Vector2(150, 560), Vector2(912, 560)]

const PHASE_TITLES: Dictionary = {
	Phase.SHRUG: "PART 1: Shrug both shoulders against your hands",
	Phase.TURN_LEFT: "PART 2: Turn head LEFT against your hand",
	Phase.TURN_RIGHT: "PART 3: Turn head RIGHT against your hand",
	Phase.COMPLETED: "EXAM COMPLETE",
	Phase.FAILED: "EXAM FAILED",
}

var phase: Phase = Phase.SHRUG
var doctor_force: Array[float] = [0.0, 0.0]
var patient_force: Array[float] = [0.0, 0.0]
var twitch: Array[float] = [0.0, 0.0]
var displacement: Array[float] = [0.0, 0.0]
var hold_progress: float = 0.0
var twitch_timer: float = 0.0
var feedback_text: String = ""

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## The 3D exam room with the ragdoll patient.
var stage: ExamStage3D
var _last_twitch: Array[float] = [0.0, 0.0]

@onready var phase_label: Label = $UI/PhaseLabel if has_node("UI/PhaseLabel") else null
@onready var feedback_label: Label = $UI/FeedbackLabel if has_node("UI/FeedbackLabel") else null
@onready var hold_bar: ProgressBar = $UI/HoldBox/HoldBar if has_node("UI/HoldBox/HoldBar") else null


func _ready() -> void:
	level_id = 8
	level_title = "Level 8: Accessory Nerve"
	rng.randomize()
	twitch_timer = _next_twitch_interval()
	stage = add_exam_stage()
	super._ready()
	_update_ui()
	_update_stage()


func _process(delta: float) -> void:
	if not is_active():
		return

	apply_inputs(
		[
			Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),
			Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT),
		],
		[Input.is_key_pressed(KEY_LEFT), Input.is_key_pressed(KEY_RIGHT)],
		delta
	)
	step(delta)
	_update_ui()
	_update_stage()
	queue_redraw()


func is_active() -> bool:
	return not GameState.is_game_over and phase != Phase.COMPLETED and phase != Phase.FAILED


## Sides that matter in the current phase.
func active_sides() -> Array:
	match phase:
		Phase.SHRUG:
			return [LEFT, RIGHT]
		Phase.TURN_LEFT:
			return [LEFT]
		Phase.TURN_RIGHT:
			return [RIGHT]
	return []


## Ramps forces up while held and down while released. Arrays are [left, right].
func apply_inputs(doctor_held: Array, patient_held: Array, delta: float) -> void:
	for side in [LEFT, RIGHT]:
		doctor_force[side] = _ramp(doctor_force[side], doctor_held[side], delta)
		patient_force[side] = _ramp(patient_force[side], patient_held[side], delta)


func effective_patient_force(side: int) -> float:
	return clampf(patient_force[side] + twitch[side], 0.0, 100.0)


## Advances the simulation one tick: twitches, displacement and exam rules.
func step(delta: float) -> void:
	if not is_active() or delta <= 0.0:
		return

	_update_twitches(delta)

	var weight := 1.0 - exp(-DISPLACEMENT_RESPONSIVENESS * delta)
	for side in [LEFT, RIGHT]:
		var target: float = effective_patient_force(side) - doctor_force[side]
		displacement[side] = lerpf(displacement[side], target, weight)

	_evaluate(delta)


func _ramp(value: float, held: bool, delta: float) -> float:
	if held:
		return minf(value + PRESS_RATE * delta, 100.0)
	return maxf(value - RELEASE_RATE * delta, 0.0)


func _update_twitches(delta: float) -> void:
	for side in [LEFT, RIGHT]:
		twitch[side] = move_toward(twitch[side], 0.0, TWITCH_DECAY_RATE * delta)

	twitch_timer -= delta
	if twitch_timer <= 0.0:
		var side: int = rng.randi_range(LEFT, RIGHT)
		var strength: float = rng.randf_range(TWITCH_STRENGTH_MIN, TWITCH_STRENGTH_MAX)
		twitch[side] += strength if rng.randf() < 0.5 else -strength
		twitch_timer = _next_twitch_interval()


func _evaluate(delta: float) -> void:
	var sides: Array = active_sides()
	var balanced := true
	var problem := ""

	for side in sides:
		var disp: float = displacement[side]
		if disp < -CATASTROPHE_LIMIT:
			AudioManager.play_sfx("pop")
			AudioManager.set_failure(
				Dialogue.DISLOCATION if phase == Phase.SHRUG else Dialogue.NECK_CRACK
			)
			_collapse(side)
			_fail(_catastrophe_reason())
			return
		if disp < -STRAIN_LIMIT:
			problem = _overpower_text()
			GameState.add_stress(OVERPOWER_STRESS_PER_SEC * delta)
			AudioManager.play_sfx("strain", 0.9)
		elif disp > STRAIN_LIMIT:
			problem = _overshoot_text()
			GameState.add_stress(OVERSHOOT_STRESS_PER_SEC * delta)

		if absf(disp) > BALANCE_TOLERANCE or doctor_force[side] < MIN_TEST_FORCE:
			balanced = false

	if phase == Phase.SHRUG:
		if absf(doctor_force[LEFT] - doctor_force[RIGHT]) > UNBALANCED_LIMIT:
			problem = "Unbalanced pressure! The patient tilts like a leaning tower."
			GameState.add_stress(UNBALANCED_STRESS_PER_SEC * delta)
			balanced = false

	if not is_active():
		return

	if balanced:
		hold_progress = minf(hold_progress + delta, HOLD_TIME)
		feedback_text = "Steady... good resistance."
		if hold_progress >= HOLD_TIME:
			_advance_phase()
	else:
		hold_progress = maxf(hold_progress - HOLD_DECAY_RATE * delta, 0.0)
		feedback_text = problem if not problem.is_empty() else _hint_text()


func _advance_phase() -> void:
	AudioManager.play_sfx("correct")
	hold_progress = 0.0
	doctor_force.fill(0.0)
	patient_force.fill(0.0)
	twitch.fill(0.0)
	displacement.fill(0.0)

	match phase:
		Phase.SHRUG:
			phase = Phase.TURN_LEFT
			feedback_text = "Shoulders pass! Now the head turn."
		Phase.TURN_LEFT:
			phase = Phase.TURN_RIGHT
			feedback_text = "Left turn passes! Now the other way."
		Phase.TURN_RIGHT:
			phase = Phase.COMPLETED
			feedback_text = "Strong and symmetrical. Cranial nerve XI checks out!"
			if stage:
				stage.hide_hands()
				stage.patient.reset_pose()
				stage.patient.smile = 1.0
				stage.patient.strain = 0.0
			win_level()


func _fail(reason: String) -> void:
	phase = Phase.FAILED
	feedback_text = reason
	lose_level(reason)


func _catastrophe_reason() -> String:
	if phase == Phase.SHRUG:
		return "*POP* You dislocated the patient's shoulder."
	return "*CRACK* Necks are not supposed to turn that way."


func _overpower_text() -> String:
	if phase == Phase.SHRUG:
		return "Too hard! You're crushing the shoulder."
	return "Too hard! You're wrenching the patient's head."


func _overshoot_text() -> String:
	if phase == Phase.SHRUG:
		return "The shoulder shoots up and clips your chin!"
	return "The patient's head whips round and headbutts your hand!"


func _hint_text() -> String:
	if phase == Phase.SHRUG:
		return "Press both shoulders firmly while the patient shrugs back evenly."
	return "Push against the cheek while the patient turns into your hand."


func _next_twitch_interval() -> float:
	return rng.randf_range(TWITCH_INTERVAL_MIN, TWITCH_INTERVAL_MAX)


func _update_ui() -> void:
	if info_label:
		info_label.text = "Level 8: Accessory Nerve (XI)"

	if phase_label:
		phase_label.text = PHASE_TITLES[phase]

	if feedback_label:
		feedback_label.text = feedback_text

	if hold_bar:
		hold_bar.value = hold_progress / HOLD_TIME * 100.0


func _draw() -> void:
	# The room and patient are 3D (the stage); only the force meters are drawn here.
	_draw_force_bars(active_sides())
	draw_hud_bands(145.0, 0.0)
	draw_rect(Rect2(Vector2(30, 214), Vector2(70, 220)), Color(0.06, 0.08, 0.07, 0.72))


## Poses the ragdoll patient and the doctor's hands from the exam state.
func _update_stage() -> void:
	if stage == null or not is_active():
		return
	var patient := stage.patient
	var sides: Array = active_sides()

	var strain := 0.0
	for side in sides:
		strain = maxf(strain, effective_patient_force(side) / 100.0)
	patient.strain = clampf((strain - 0.3) / 0.7, 0.0, 1.0)
	patient.stress = GameState.stress

	# Shoulders follow their displacement in the shrug; the head turns in parts 2 and 3.
	for side in [LEFT, RIGHT]:
		var shrug: float = displacement[side] / POSE_RANGE if phase == Phase.SHRUG else 0.0
		patient.set_shrug(side, shrug)
	var turn := 0.0
	if phase == Phase.TURN_LEFT:
		turn = -displacement[LEFT] / POSE_RANGE
	elif phase == Phase.TURN_RIGHT:
		turn = displacement[RIGHT] / POSE_RANGE
	patient.set_head_turn(turn)

	# A new twitch jerks that side of him.
	for side in [LEFT, RIGHT]:
		var kick: float = twitch[side] - _last_twitch[side]
		if absf(kick) > 5.0:
			var part := (
				"Head" if phase != Phase.SHRUG else ("ClavicleL" if side == LEFT else "ClavicleR")
			)
			var outward := -1.0 if side == LEFT else 1.0
			patient.poke(part, Vector3(outward * 0.3, signf(kick), 0.4) * absf(kick) * TWITCH_SHOVE)
		_last_twitch[side] = twitch[side]

	_place_doctor_hands(sides)


## Gloves on both shoulders for the shrug, on one side of the head for a turn.
func _place_doctor_hands(sides: Array) -> void:
	stage.hide_hands()
	for side in sides:
		var outward := -1.0 if side == LEFT else 1.0
		if phase == Phase.SHRUG:
			var tip := stage.patient.part_point("ClavicleL" if side == LEFT else "ClavicleR")
			var at := tip + Vector3(0, ExamStage3D.GLOVE_RADIUS + 0.03, 0.02)
			stage.place_hand(side, at, Vector3(outward * 0.3, 1.0, 0.8), doctor_force[side])
		else:
			var head := stage.patient.part_point("Head")
			var at := head + Vector3(outward * (0.13 + ExamStage3D.GLOVE_RADIUS), -0.02, 0.03)
			stage.place_hand(side, at, Vector3(outward, 0.2, 0.9), doctor_force[side])


## The catastrophic overpower: a shoulder pops, or the neck goes, and he flops.
func _collapse(side: int) -> void:
	if stage == null:
		return
	var patient := stage.patient
	var outward := -1.0 if side == LEFT else 1.0
	stage.hide_hands()
	patient.strain = 0.0
	if phase == Phase.SHRUG:
		var clavicle := "ClavicleL" if side == LEFT else "ClavicleR"
		patient.go_limp([clavicle])
		patient.set_joint_locked("Shoulder" + ("L" if side == LEFT else "R"), false)
		patient.set_joint_locked("Elbow" + ("L" if side == LEFT else "R"), false)
		patient.poke(clavicle, Vector3(outward * 0.5, -2.0, 0.3))
		patient.tone = 0.5
	else:
		patient.go_limp()
		patient.poke("Head", Vector3(-outward * 1.5, 0.3, 0.5))


## Doctor (blue) and patient (orange) force per side; frame turns green when balanced.
func _draw_force_bars(sides: Array) -> void:
	var font := ThemeDB.fallback_font
	for side in [LEFT, RIGHT]:
		var base: Vector2 = BAR_BASES[side]
		var frame := Rect2(base + Vector2(-6, -232), Vector2(102, 260))
		draw_rect(frame, Color(0.06, 0.08, 0.07, 0.72))
		var bar_color := Color(0.4, 0.4, 0.4)
		if side in sides:
			var ok: bool = absf(displacement[side]) <= BALANCE_TOLERANCE
			bar_color = Color(0.3, 0.9, 0.3) if ok else Color(0.9, 0.3, 0.3)
		draw_rect(Rect2(base + Vector2(0, -200), Vector2(90, 200)), bar_color, false, 2.0)
		var doc_h: float = doctor_force[side] * 2.0
		var pat_h: float = effective_patient_force(side) * 2.0
		draw_rect(Rect2(base + Vector2(5, -doc_h), Vector2(35, doc_h)), Color(0.4, 0.6, 1.0))
		draw_rect(Rect2(base + Vector2(50, -pat_h), Vector2(35, pat_h)), Color(1.0, 0.6, 0.2))
		var title := "LEFT" if side == LEFT else "RIGHT"
		draw_string(
			font, base + Vector2(0, -210), title, HORIZONTAL_ALIGNMENT_CENTER, 90, 16, Color.WHITE
		)
		draw_string(font, base + Vector2(0, 20), "DOC  PT", HORIZONTAL_ALIGNMENT_CENTER, 90, 14)
