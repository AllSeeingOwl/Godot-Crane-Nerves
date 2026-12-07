class_name Dialogue
extends RefCounted

## Deadpan lines shown as captions (with a murmur under them) by AudioManager.say().
## The tone is calm understatement, whatever just happened. All lines are original to
## this project; the two marked "design doc" come from docs/migration/00_Game_Design_Document.md.

const DOCTOR: String = "doctor"
const PATIENT: String = "patient"

## Said by the doctor as each level starts.
const LEVEL_INTRO: Dictionary = {
	1: "Just a few smells today. Nothing to worry about.",
	2: "If you could just look at the chart. With both eyes, ideally.",
	3: "Follow the light. Please don't follow it into your eye.",
	4: "Tell me if this feels sharp. Or soft. Or anything at all.",
	5: "Let's see a few expressions. Any expression, really.",
	6: "This won't hurt. Most likely.",
	7: "Open wide. Wider than that. Lovely.",
	8: "Push against my hand. Gently. Gently.",
	9: "Stick your tongue out, please. Further. That's plenty.",
}

const WIN_LINES: Array[String] = [
	"Splendid. Entirely within normal limits.",
	"Textbook. I may write it in a textbook.",
	"Well, that went better than the last one.",
	"Excellent. Nobody needs to know about the middle part.",
]

const EXAM_COMPLETE_LINE: String = "Full marks. You may put your face back to normal now."

## Said by the patient after an ordinary failure (stress maxed out).
const FAIL_LINES: Array[String] = [
	"I'm terribly sorry. I seem to have come over all peculiar.",
	"Is it meant to feel like this? Never mind. I'll just lie down.",
	"I think I'll wait in the corridor, if that's all the same.",
	"Not to worry. I've had worse. I can't recall when.",
]

## Special failures: stinger to play and who says what.
const EYE_POKE: Dictionary = {
	"stinger": "fail_shutdown",
	"speaker": PATIENT,
	# design doc
	"line": "Oh, pardon me. I seem to have something in my eye. Do carry on.",
}
const VOMIT: Dictionary = {
	"stinger": "fail_reboot",
	"speaker": DOCTOR,
	# design doc
	"line": "Hmm, an atypical gastric response. Very interesting.",
}
const DISLOCATION: Dictionary = {
	"stinger": "fail_shutdown",
	"speaker": PATIENT,
	"line": "Ah. That arm used to point the other way, didn't it.",
}
const NECK_CRACK: Dictionary = {
	"stinger": "fail_shutdown",
	"speaker": DOCTOR,
	"line": "Well. You can certainly see behind you now.",
}
const SWALLOWED_TONGUE: Dictionary = {
	"stinger": "fail_shutdown",
	"speaker": PATIENT,
	"line": "Mmf. Mmmf mf. (I believe I've swallowed it.)",
}


static func intro_for(level_id: int) -> String:
	return LEVEL_INTRO.get(level_id, "")


static func pick(lines: Array[String]) -> String:
	return lines[randi() % lines.size()] if not lines.is_empty() else ""
