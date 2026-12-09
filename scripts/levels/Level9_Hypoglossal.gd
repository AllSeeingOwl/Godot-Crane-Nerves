class_name Level9Hypoglossal
extends BaseLevel

## Level 9: Hypoglossal Nerve (XII) - Tongue Movement Exam
## A close-up of the 3D patient's open mouth. The tongue is simulated in "mouth-local" units
## (origin = centre of the mouth, +x = screen-right, +y = down/out, roughly one screen pixel
## each) and shown as a 3D tongue attached to the ragdoll's head (see to_head_space()).
## Mechanics:
## - The tongue tip chases the mouse on a soft spring: laggy, wobbly and prone to overshoot.
##   The rest of the tongue is a chain of springy segments that flop along behind it.
## - The patient's tongue deviates toward one (random) side, as with real XII palsy.
## - Hit TARGETS in order (out, left, right, left, right) by holding the tip still
##   (speed <= MAX_HOLD_SPEED) inside TARGET_RADIUS for HOLD_TIME seconds.
## - Stretching past MAX_REACH or whipping the tongue around adds stress.
## - Curling the tongue back into the throat makes the patient gurgle (stress);
##   too far and they swallow it (instant loss).

enum Phase { EXAMINING, COMPLETED, FAILED }

const ROOT: Vector2 = Vector2(0, -20)
const SEGMENT_COUNT: int = 8

const TARGETS: Array[Dictionary] = [
	{"name": "Stick it OUT", "position": Vector2(0, 120)},
	{"name": "Touch the LEFT corner", "position": Vector2(-110, 20)},
	{"name": "Touch the RIGHT corner", "position": Vector2(110, 20)},
	{"name": "LEFT again", "position": Vector2(-110, 20)},
	{"name": "RIGHT again", "position": Vector2(110, 20)},
]
const TARGET_RADIUS: float = 25.0
const HOLD_TIME: float = 0.6
const MAX_HOLD_SPEED: float = 150.0

# --- Tongue physics ---
const TIP_STIFFNESS: float = 40.0
const TIP_DAMPING: float = 4.0
const SEGMENT_STIFFNESS: float = 120.0
const SEGMENT_DAMPING: float = 8.0
const SAG: float = 12.0
const MAX_REACH: float = 160.0
const DEVIATION_FORCE: float = 1400.0  # ~35px steady drift against TIP_STIFFNESS

# --- Hazards ---
const OVERSTRETCH_STRESS_PER_SEC: float = 15.0
const WHIP_SPEED: float = 1000.0
const WHIP_STRESS: float = 5.0
const WHIP_COOLDOWN: float = 0.5
const GURGLE_Y: float = -45.0
const GURGLE_STRESS_PER_SEC: float = 20.0
const SWALLOW_Y: float = -90.0
const SWALLOW_REASON: String = "The patient swallowed their own tongue! Somehow."

# --- 3D view ---
## Metres per mouth-local unit.
const TONGUE_SCALE: float = 0.0007
## Sticking the tongue out (+y) carries it forward and droops it down; reaching to the sides
## brings it forward a little so it clears the cheeks.
const OUT_FORWARD: float = 0.8
const OUT_DROP: float = 0.6
const SIDE_FORWARD: float = 0.25
## How far the head tilts back (radians) while the patient gurgles.
const GURGLE_TILT: float = 0.3
const WHIP_SHOVE: float = 0.25

var phase: Phase = Phase.EXAMINING
var current_target_index: int = 0
var hold_progress: float = 0.0
var feedback_text: String = ""

## -1 = tongue drifts left, 1 = drifts right, 0 = no deviation.
var deviation_dir: float = 0.0

var tip_pos: Vector2 = ROOT + Vector2(0, 40)
var tip_vel: Vector2 = Vector2.ZERO
var segment_pos: Array[Vector2] = []
var segment_vel: Array[Vector2] = []

var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var stage: ExamStage3D
var tongue: Tongue3D

var _whip_cooldown: float = 0.0

@onready var target_label: Label = $UI/TargetLabel if has_node("UI/TargetLabel") else null
@onready var feedback_label: Label = $UI/FeedbackLabel if has_node("UI/FeedbackLabel") else null
@onready var hold_bar: ProgressBar = $UI/HoldBox/HoldBar if has_node("UI/HoldBox/HoldBar") else null


func _ready() -> void:
	level_id = 9
	level_title = "Level 9: Hypoglossal Nerve"
	rng.randomize()
	deviation_dir = -1.0 if rng.randf() < 0.5 else 1.0
	feedback_text = (
		"This patient's tongue drifts to the %s." % ("LEFT" if deviation_dir < 0.0 else "RIGHT")
	)
	_reset_segments()
	stage = add_exam_stage()
	stage.set_framing(ExamStage3D.FRAMING_FACE, ExamStage3D.PARALLAX_CLOSE)
	tongue = Tongue3D.new(SEGMENT_COUNT + 2)
	stage.patient.head.add_child(tongue)
	super._ready()
	_update_ui()
	_update_stage()


func _process(delta: float) -> void:
	if not is_active():
		return

	step(delta, screen_to_mouth(get_global_mouse_position()))
	_update_ui()
	_update_stage()
	queue_redraw()


func is_active() -> bool:
	return not GameState.is_game_over and phase == Phase.EXAMINING


## Advances the tongue one tick toward `target` (mouth-local) and applies the exam rules.
func step(delta: float, target: Vector2) -> void:
	if not is_active() or delta <= 0.0:
		return

	_whip_cooldown = maxf(_whip_cooldown - delta, 0.0)

	var overstretched := target.distance_to(ROOT) > MAX_REACH
	_move_tip(delta, target)
	_move_segments(delta)

	if tip_pos.y < SWALLOW_Y:
		AudioManager.play_sfx("gulp")
		AudioManager.set_failure(Dialogue.SWALLOWED_TONGUE)
		_fail(SWALLOW_REASON)
		return

	if tip_pos.y < GURGLE_Y:
		feedback_text = "*Gurgle* Too far back! The patient is choking."
		AudioManager.play_sfx("gulp", 1.2)
		GameState.add_stress(GURGLE_STRESS_PER_SEC * delta)
	elif overstretched:
		feedback_text = "The tongue doesn't go that far!"
		GameState.add_stress(OVERSTRETCH_STRESS_PER_SEC * delta)

	if tip_vel.length() > WHIP_SPEED and _whip_cooldown <= 0.0:
		feedback_text = "*Splat* Spit flies across the room."
		AudioManager.play_sfx("spit")
		GameState.add_stress(WHIP_STRESS)
		if stage:
			stage.patient.poke("Head", Vector3(signf(tip_vel.x) * WHIP_SHOVE, 0, 0))
		_whip_cooldown = WHIP_COOLDOWN

	if is_active():
		_check_target(delta)


func _move_tip(delta: float, target: Vector2) -> void:
	var accel := (target - tip_pos) * TIP_STIFFNESS + Vector2(deviation_dir * DEVIATION_FORCE, 0)
	tip_vel += accel * delta
	tip_vel = tip_vel.lerp(Vector2.ZERO, clampf(TIP_DAMPING * delta, 0.0, 1.0))
	tip_pos += tip_vel * delta

	# The tongue can only stretch so far from its root.
	var offset := tip_pos - ROOT
	if offset.length() > MAX_REACH:
		tip_pos = ROOT + offset.normalized() * MAX_REACH
		tip_vel = tip_vel.slide(offset.normalized())


func _move_segments(delta: float) -> void:
	var damping := clampf(SEGMENT_DAMPING * delta, 0.0, 1.0)
	for i in range(SEGMENT_COUNT):
		var t := float(i + 1) / float(SEGMENT_COUNT + 1)
		var rest := ROOT.lerp(tip_pos, t) + Vector2(0, sin(t * PI) * SAG)
		segment_vel[i] += (rest - segment_pos[i]) * SEGMENT_STIFFNESS * delta
		segment_vel[i] = segment_vel[i].lerp(Vector2.ZERO, damping)
		segment_pos[i] += segment_vel[i] * delta


func _check_target(delta: float) -> void:
	var target_info: Dictionary = TARGETS[current_target_index]
	var target_pos: Vector2 = target_info["position"]
	var on_target := tip_pos.distance_to(target_pos) <= TARGET_RADIUS
	var steady := tip_vel.length() <= MAX_HOLD_SPEED

	if on_target and steady:
		hold_progress = minf(hold_progress + delta, HOLD_TIME)
		if hold_progress >= HOLD_TIME:
			_advance_target()
	else:
		hold_progress = 0.0


func _advance_target() -> void:
	AudioManager.play_sfx("slurp")
	AudioManager.play_sfx("correct")
	hold_progress = 0.0
	current_target_index += 1
	if current_target_index >= TARGETS.size():
		phase = Phase.COMPLETED
		feedback_text = "Strong, symmetrical and slimy. Cranial nerve XII checks out!"
		_update_stage()
		win_level()
	else:
		feedback_text = "Good! Next: %s" % TARGETS[current_target_index]["name"]


func _fail(reason: String) -> void:
	phase = Phase.FAILED
	feedback_text = reason
	if stage:
		# He swallowed it: no tongue, and he slumps.
		_update_stage()
		stage.patient.go_limp()
		stage.patient.poke("Head", Vector3(0, 0, -0.6))
	lose_level(reason)


func _reset_segments() -> void:
	segment_pos.clear()
	segment_vel.clear()
	for i in range(SEGMENT_COUNT):
		var t := float(i + 1) / float(SEGMENT_COUNT + 1)
		segment_pos.append(ROOT.lerp(tip_pos, t))
		segment_vel.append(Vector2.ZERO)


func _update_ui() -> void:
	if info_label:
		info_label.text = (
			"Level 9: Hypoglossal Nerve (XII)\nTargets: %d / %d"
			% [current_target_index, TARGETS.size()]
		)

	if target_label:
		if current_target_index < TARGETS.size():
			target_label.text = "Target: %s" % TARGETS[current_target_index]["name"]
		else:
			target_label.text = "All targets done!"

	if feedback_label:
		feedback_label.text = feedback_text

	if hold_bar:
		hold_bar.value = hold_progress / HOLD_TIME * 100.0


## Where a mouth-local point sits in the ragdoll head's local space.
static func to_head_space(p: Vector2) -> Vector3:
	var offset := Vector3(p.x, -p.y * OUT_DROP, p.y * OUT_FORWARD + absf(p.x) * SIDE_FORWARD)
	return PatientRagdoll.MOUTH + offset * TONGUE_SCALE


## Screen position (level canvas pixels) of a mouth-local point.
func mouth_to_screen(p: Vector2) -> Vector2:
	return stage.to_screen(stage.patient.head.global_transform * to_head_space(p))


## The mouth-local point under a screen position, so the tongue tip chases the cursor.
## Uses the mouth's current on-screen position and scale (the head and camera both move).
func screen_to_mouth(screen: Vector2) -> Vector2:
	var origin := mouth_to_screen(Vector2.ZERO)
	var x_axis := (mouth_to_screen(Vector2(100, 0)) - mouth_to_screen(Vector2(-100, 0))) / 200.0
	var y_axis := (mouth_to_screen(Vector2(0, 100)) - origin) / 100.0
	var to_screen := Transform2D(x_axis, y_axis, origin)
	if absf(to_screen.determinant()) < 0.0001:
		return screen - origin
	return to_screen.affine_inverse() * screen


## Poses the 3D patient and tongue from the simulation.
func _update_stage() -> void:
	if stage == null:
		return
	var patient := stage.patient
	var gurgling := tip_pos.y < GURGLE_Y
	patient.stress = GameState.stress
	patient.mouth_open = 1.0 if phase == Phase.EXAMINING else 0.0
	patient.smile = 1.0 if phase == Phase.COMPLETED else 0.0
	var stretched := tip_pos.distance_to(ROOT) > MAX_REACH - 5.0
	patient.strain = 1.0 if gurgling else (0.6 if stretched else 0.15)
	if phase == Phase.EXAMINING:
		patient.set_muscle_offset("Head", Basis(Vector3.RIGHT, -GURGLE_TILT if gurgling else 0.0))
	tongue.visible = phase == Phase.EXAMINING
	var points: Array[Vector3] = [to_head_space(ROOT)]
	for segment in segment_pos:
		points.append(to_head_space(segment))
	points.append(to_head_space(tip_pos))
	tongue.set_points(points)


func _draw() -> void:
	# The current target, drawn over the 3D mouth.
	if phase == Phase.EXAMINING and current_target_index < TARGETS.size():
		var target_pos: Vector2 = TARGETS[current_target_index]["position"]
		var centre := mouth_to_screen(target_pos)
		var scale := (mouth_to_screen(target_pos + Vector2(TARGET_RADIUS, 0)) - centre).length()
		var pulse := 1.0 + 0.12 * sin(Time.get_ticks_msec() / 150.0)
		var ring := Color(0.4, 1, 0.4).lerp(Color(1, 1, 0.4), hold_progress / HOLD_TIME)
		draw_arc(centre, maxf(scale, 8.0) * pulse, 0.0, TAU, 32, ring, 3.0)

	draw_hud_bands(145.0, 0.0)
	draw_rect(Rect2(Vector2(30, 214), Vector2(80, 220)), Color(0.06, 0.08, 0.07, 0.72))
