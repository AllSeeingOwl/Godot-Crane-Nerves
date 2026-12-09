# API Documentation

The main scripts, singletons and public methods in Godot-Crane-Nerves, as implemented.

## Singletons (Autoloads)

All three are registered in `project.godot` and load before any scene, in this order.

### `GameState` (`scripts/Singletons/GameState.gd`)
Stress, the current level, level unlocks and saved progress.

**Constants:**
- `MIN_STRESS = 0.0`, `MAX_STRESS = 100.0`: Stress range. Reaching `MAX_STRESS` loses the level.
- `MIN_LEVEL_ID = 1`, `MAX_LEVEL_ID = 9`: The playable levels.
- `SAVE_FILE_PATH = "user://game_state.save"`: Where progress is saved by default.
- `SAVE_VERSION`: Save format version. Saves written by a newer version are ignored.
- `LEVEL_LOSE_REASONS`: Default failure message for each level.

**Properties:**
- `stress: float`: The patient's current stress (0-100). Each level starts at 0.
- `current_level_id: int`: The level being played.
- `highest_unlocked_level: int`: The highest level the player may start. Level 1 is always open; passing a level unlocks the next.
- `completed_levels: Array[int]`: Levels passed at least once.
- `is_game_over: bool`: Set when the level is lost; blocks further stress and wins until the next level starts.
- `save_path: String`: The save file in use. The test suite points it at a throwaway file.
- `autosave_enabled: bool`: When true (the default), progress is saved every time a level is passed.

**Signals:**
- `stress_changed(new_stress: float, delta: float)`: Stress changed.
- `level_completed(level_id: int)`: A level was passed.
- `level_won()`: A level was passed (LevelManager shows the "exam passed" screen from this).
- `game_over(reason: String)`: The level was lost, with a reason to show the player.

**Methods:**
- `add_stress(amount)`: Adds (or with a negative amount, removes) stress, clamped to 0-100. Reaching 100 calls `lose_level()`.
- `set_stress(value)` / `reset_stress()`: Sets stress directly / back to 0.
- `set_current_level(level_id)`: Sets the current level (clamped to 1-9) and unlocks it.
- `win_level()`: Marks the current level passed, unlocks the next, autosaves, and emits `level_completed` and `level_won`.
- `lose_level(reason = "")`: Sets `is_game_over` and emits `game_over` with `reason`, or the level's default reason.
- `next_level() -> bool`: Moves to the next level and clears stress. Returns false on the last level.
- `is_level_unlocked(level_id) -> bool`: Whether the player may start `level_id`.
- `dev_unlock_all: bool`: Developer backdoor. While true every level counts as unlocked. Never saved; `reset_state()` turns it off.
- `is_level_completed(level_id) -> bool`: Whether `level_id` has been passed.
- `reset_state()`: Resets everything in memory. The save file is left alone.
- `reset_progress()`: Resets everything and deletes the save file.
- `save_game_state() -> bool`: Writes progress (current level, unlocks, passed levels) to `save_path`. Stress isn't saved.
- `load_game_state() -> bool`: Reads progress from `save_path`; called automatically at startup. Returns false and changes nothing if there's no save, or it's unreadable or from a newer version. Out-of-range values are clamped or dropped, and the level after each passed level is always unlocked.

**Save file format** (JSON):
```json
{"version": 1, "current_level_id": 3, "highest_unlocked_level": 4, "completed_levels": [1, 2, 3]}
```
`user://` is the OS user-data folder on desktop and the browser's IndexedDB on the web build.

### `LevelManager` (`scripts/level_manager.gd`)
Scene changes between the menus and levels, and the win/lose screens.

- `LEVEL_SCENES`: Level id → scene path, for levels 1-9.
- `scene_changes_enabled: bool`: When false, scene changes and the win/lose screens are skipped (turned off in tests).
- `has_level(level_id) -> bool`: Whether a scene exists for the level.
- `load_level(level_id)`: Unpauses and switches to the level's scene. It doesn't check unlocks; the level select screen does.
- `restart_level()`: Reloads the current level.
- `go_to_main_menu()`: Unpauses, clears stress and returns to the main menu.
- On `GameState.level_won` it shows the overlay's "exam passed" screen (or "full exam complete" after level 9); on `GameState.game_over` it shows "exam failed" with the reason.
- `result_screen_delay: float` (1.2 s): How long it waits before showing either screen, so the patient's reaction (a 3D flop, say) plays out before the pause. Nothing is shown if the scene changed meanwhile.

### `AudioManager` (`scripts/Singletons/AudioManager.gd`)
Music, room ambience, sound effects, the heart-monitor beep and captions. See [Audio](AUDIO.md) for what plays when and how sounds are made.

**Constants:** `SOUNDS` (sound name → `assets/audio/` folder), `LOOPING` (sounds that loop).

**Properties:** `enabled` (false makes play calls no-ops), `heartbeat_enabled` (the stress-paced monitor beep; on in levels), `muted`.

**Signals:** `caption_shown(speaker: String, text: String)`.

**Methods:**
- `play_sfx(name, cooldown = 0.08, pitch_jitter = 0.06) -> bool`: Plays a one-shot effect. The same sound within `cooldown` seconds is skipped, so it's safe to call every frame. Returns false if skipped.
- `play_music(name)` / `stop_music()` / `current_music()`: Music track; looping sounds loop. Calling `play_music` with the track already playing does nothing.
- `play_stinger(name)`: A one-off cue (pass chime, failure sting); stops the music.
- `start_ambience(name = "room_tone")` / `stop_ambience()`.
- `say(speaker, text)`: Caption ("Doctor: ...") with the speaker's murmur under it. `speaker` is `Dialogue.DOCTOR` or `Dialogue.PATIENT`.
- `enter_menu()`: Called by the menus: menu music, no room tone or heart monitor.
- `enter_level(level_id)`: Called by `BaseLevel._ready()`: room tone, heart monitor, the doctor's intro line.
- `set_failure(failure)`: Choose the sting and line for the next failure (a `Dialogue` entry such as `Dialogue.VOMIT`). Call just before `lose_level()`.
- `toggle_mute()` / `set_muted(value)`: Mutes the Master bus (also the **M** key).
- `beep_interval(stress) -> float` (static): Seconds between heart-monitor beeps.

On its own it plays the pass / fail stings and lines (from `GameState.level_won` / `game_over`), a bonk on stress jumps of 4 or more, and a click for every button.

### `Dialogue` (`scripts/audio/dialogue.gd`)
Caption text: `LEVEL_INTRO`, `WIN_LINES`, `EXAM_COMPLETE_LINE`, `FAIL_LINES`, and the special failures `EYE_POKE`, `VOMIT`, `DISLOCATION`, `NECK_CRACK`, `SWALLOWED_TONGUE` (each `{"stinger", "speaker", "line"}`). `intro_for(level_id)` and `pick(lines)` helpers.

## Base Classes

### `BaseLevel` (`scripts/levels/BaseLevel.gd`)
Every level script extends this (`Node2D`).

**Properties:**
- `level_id: int`, `level_title: String` (exported): Set in each level's scene.
- `viewport_size_override: Vector2`: Fixed play-area size; tests set this.

**Methods:**
- `_ready()`: Sets `GameState.current_level_id`, clears stress and the game-over flag, connects the stress bar, adds a `LevelOverlay`, and calls `AudioManager.enter_level()`. Levels that override `_ready()` must call `super()`.
- `get_play_area_size() -> Vector2`: Size of the area the level lays out in (1152x648 by default).
- `add_exam_stage() -> ExamStage3D`: Puts the 3D exam room behind the level (call it before `super._ready()`); the level keeps drawing its HUD on top. Used by Levels 8 and 9.
- `draw_backdrop()` / `draw_hud_bands(top_h, bottom_h)`: Draw the shared 2D exam room and the bands behind HUD text (see PatientKit below).
- `react(face, seconds)` / `patient_face(base) -> Dictionary`: Short patient reactions layered over a level's base expression.
- `win_level()`: Calls `GameState.win_level()`.
- `lose_level(reason)`: Calls `GameState.lose_level(reason)`. For a special failure sound and line, call `AudioManager.set_failure(...)` first.

## 3D Exam Stage

### `ExamStage3D` (`scripts/stage/exam_stage_3d.gd`)
A `SubViewportContainer` with its own 3D world: the doctor's office, a `PatientRagdoll` sitting on the table, a camera on the doctor's side (with gentle mouse parallax), and two gloved hands.

- `patient: PatientRagdoll`, `camera: Camera3D`, `office: Node3D`, `hands: Array[Node3D]` ([0] screen-left, [1] screen-right).
- `place_hand(index, at, from_direction, pressure)`: Shows a glove at a world point, with its sleeve running off toward `from_direction`; pressure (0-100) squashes the glove.
- `hide_hands()`, `to_screen(world) -> Vector2` (for 2D overlays).
- `set_framing([eye, look_at], parallax = PARALLAX)`: Points the camera. Framings: `FRAMING_UPPER_BODY` (Level 8) and `FRAMING_FACE` (Level 9, with `PARALLAX_CLOSE`).

### `Tongue3D` (`scripts/stage/tongue_3d.gd`)
A tapering 3D tongue drawn through a chain of points (root first). No physics of its own: `set_points(points)` each frame, `tip()`, `point_count()`. Level 9 attaches one to the patient's head.

### `PatientRagdoll` (`scripts/Character/PatientRagdoll.gd`)
Extends `RagdollCharacter`. A seated active ragdoll built in code: frozen legs, and a torso, head, clavicles and arms that are rigid bodies held up by "muscles" (spring-damper torques toward a target pose). Weak or switched-off muscles let parts flop under real physics.

- `tone`, `stress`, `strain`, `smile` (0-1): Muscle strength and the face (flush, brows, mouth).
- `mouth_open` (0-1): Opens the mouth wide (lips, dark cavity, top teeth). `MOUTH` is the mouth's centre in head space; `mouth_point()` gives it in world space.
- `set_shrug(side, amount)` (side 0 = left, 1 = right; amount -1..1), `set_head_turn(amount)` (+1 = toward screen-right).
- `set_muscle_offset(part, basis)`, `set_muscle_strength(part, strength)`, `set_joint_locked(joint, locked)`.
- `poke(part, impulse)`: A shove; the muscles pull it back.
- `go_limp(parts = [])`: Switch muscles off (all, plus the arm joints, when empty). `reset_pose()` undoes it.
- `part_point(part) -> Vector3`: A part's world position (a clavicle's outer tip).
- It never adds stress itself; levels decide that.

## Level Art

### `PatientKit` (`scripts/art/patient_kit.gd`)
Static drawing helpers used by the 2D levels (1-7); there are no image assets. See [Architecture](ARCHITECTURE.md#level-art-patientkit).

- `draw_room(canvas, size)`: Exam-room backdrop.
- `draw_hud_bands(canvas, size, top_h, bottom_h)`: Translucent bands behind HUD text.
- `draw_patient(canvas, center, scale, face)`: Front-view patient with an expression.
- `feature_point(center, scale, feature) -> Vector2`: Where a landmark (`"nose"`, `"cheek_l"`...) is drawn.

## HUD / UI

Each level draws its own HUD labels and stress bar (the `UI` CanvasLayer in its scene).

### `LevelOverlay` (`scripts/ui/level_overlay.gd`)
Added to every level by `BaseLevel._ready()`.

- Always-visible **Restart** and **Menu** buttons (top left); **Esc** opens a pause menu (Resume / Restart / Main Menu).
- `show_passed(level_title, has_next)`: "Exam passed" screen (Next Level / Restart / Main Menu); after the last level it shows `show_complete()` instead (Play Again / Main Menu).
- `show_failed(reason)`: "Exam failed" screen with the reason (Retry / Main Menu).
- `find_in(tree)` (static): The overlay in the current scene, if any.
- The scene tree is paused while a panel is open (`pause_tree`, turned off in tests); **Enter** presses the highlighted button.

### Level select (`scenes/ui/level_select.gd`)
- Level 1 is always open. Locked levels are disabled with a "Pass level N to unlock" tooltip; passed levels show `[PASSED]`.
- **Ctrl+Shift+U** (`toggle_dev_unlock()`) toggles `GameState.dev_unlock_all`; levels it opens show `[DEV]`.
- `refresh()`: Re-reads progress from `GameState` and updates every button.
- **Reset Progress** asks for confirmation, then calls `GameState.reset_progress()`.

## Not built yet

- A settings menu (the main menu's Settings button is a placeholder), including volume sliders for the audio buses.
