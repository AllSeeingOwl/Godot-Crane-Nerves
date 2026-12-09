# Architecture

This document describes the high-level system design, data flow, and interactions between systems in the Godot-Crane-Nerves project.

## Overview

Godot-Crane-Nerves is a Godot 4.1 game ported from a React prototype. It is a physics-based comedy game where the player performs cranial nerve exams. The primary mechanic revolves around managing "stress" and correctly executing deliberately awkward controls.

**Current state:** the 9 playable levels are `Node2D` scenes. Levels 8 (Accessory) and 9 (Hypoglossal) are the 3D pilots: they show the 3D doctor's office (`scenes/environments/doctors_office.tscn`) with a physics ragdoll patient (`PatientRagdoll`) through `ExamStage3D`, and draw their HUD in 2D on top. Level 8 frames the upper body and poses the ragdoll; Level 9 is a close-up of the face with a 3D tongue on the ragdoll's head. The other 7 levels still use the 2D PatientKit art; moving them onto the stage is planned (see [PROGRESS.md](../PROGRESS.md)). The old 3D test scene (`scenes/Main.tscn` with `scripts/player.gd`) is not used by the game.

The architecture emphasizes:
- **Global State Management:** Autoloads track the current level, stress, unlocks and saved progress.
- **Level Modules:** Each level is its own scene and script, so levels can be developed and tested independently.
- **Shared Level Plumbing:** `BaseLevel` gives every level the stress bar, the restart/pause/result overlay, and the shared art.

## High-Level Components

### 1. Game State (`GameState` autoload)
The equivalent of the prototype's `GameEngine.tsx`. `scripts/Singletons/GameState.gd` tracks:
- The current level ID and the patient's stress (0-100).
- Win/lose: `win_level()` and `lose_level(reason)`, plus the `level_won` and `game_over` signals.
- Progress: which levels are unlocked and passed.

### 2. Saved Progress
`GameState` saves progress to `user://game_state.save` (JSON) every time a level is passed, and loads it when the game starts. Only progress is saved (current level, highest unlocked level, passed levels), not stress. Level 1 is always open; each other level unlocks when the one before it is passed. The level select screen shows locked and passed levels and has a Reset Progress button. See [API](API.md#gamestate-scriptssingletonsgamestategd) for the format.

### 3. Scene Flow (`LevelManager` autoload)
The game starts at the main menu (`scenes/ui/main_menu.tscn`), then the level select (`scenes/ui/level_select.tscn`), then a level. `scripts/level_manager.gd` swaps scenes with `change_scene_to_file()` and, when a level is won or lost, shows the result screen on the level's `LevelOverlay`.

### 4. Level Architecture
Each level (e.g. `scenes/levels/Level1_Olfactory.tscn` + `scripts/levels/Level1_Olfactory.gd`) extends `BaseLevel`:
- **Level script:** Reads input, runs the mechanic in `_process`, draws itself in `_draw()`, sends stress to `GameState`, and calls `win_level()` / `lose_level()`.
- **`UI` CanvasLayer:** Level-specific labels and the stress bar.
- **`LevelOverlay`:** Added at runtime by `BaseLevel`: Restart / Menu buttons, Esc pause menu, and the passed / failed / complete screens.

### 5. Audio (`AudioManager` autoload)
`scripts/Singletons/AudioManager.gd` plays music, room tone, effects, a heart-monitor beep paced by stress, and deadpan captions. It listens to `GameState` for wins, losses and stress spikes, and clicks for every button; levels call `AudioManager.play_sfx()` for their own sounds. Every sound is generated from scratch by `tools/generate_audio.py`. See [Audio](AUDIO.md).

### 6. Patient Stress System
Stress is the core fail state. Levels add stress every frame or on events.
- **Triggers:** Moving too fast, wrong choices, bumping the patient, taking too long.
- **Threshold:** When stress reaches 100, `GameState` triggers the lose condition with the level's failure reason. Some levels also have instant failures (poking an eye, inducing vomiting).

## The 3D Exam Stage

`BaseLevel.add_exam_stage()` adds an `ExamStage3D` in a `CanvasLayer` at layer -1, so it sits behind everything the level draws. The stage is a `SubViewportContainer` whose `SubViewport` has `own_world_3d`, so it has its own 3D physics world, separate from anything else in the scene.

Inside it:
- The office scene, re-lit for a close shot, with its static people hidden. A box collider stands in for the table top, plus a floor.
- `PatientRagdoll`, an **active ragdoll**. Each muscle applies a PD torque (`stiffness × angle error − damping × relative spin`, capped, scaled by the body's inertia) toward a target pose, plus a torque that holds up the weight of everything it carries; the opposite torque goes to the parent body. The shoulders, elbows and wrists are welded `Generic6DOFJoint3D`s; unlocking them lets the arm hang. The legs are frozen (he is sitting). Ragdoll bodies are on collision layer 2 and only collide with the world (layer 1), not each other.
- A camera on the doctor's side, and two gloved hands the level places each frame.

Level 9 keeps its tongue simulation in 2D "mouth-local" units and maps it into the head's 3D space (`to_head_space()`); the mouse is mapped back the other way using the mouth's current on-screen position, so the tip still chases the cursor while the head and camera move.

A level drives it each frame: it sets the patient's pose and face from its own mechanic, places the hands, and on a catastrophe switches muscles off so the patient flops. `LevelManager` waits `result_screen_delay` before showing the result screen (which pauses the tree and so stops physics), so the flop can be seen.

## Level Art: PatientKit

All exam levels share code-drawn art from `scripts/art/patient_kit.gd` (no external image assets):

- `PatientKit.draw_room()` draws the exam-room backdrop; `draw_hud_bands()` adds translucent bands behind HUD text.
- `PatientKit.draw_patient(canvas, center, scale, face)` draws a front-view patient. `face` sets the expression: eye look/closure, brows, nose wrinkle, cheek puff, smile per side, pucker, jaw open, and `stress` (flushes the skin, adds sweat).
- `PatientKit.feature_point(center, scale, "cheek_l")` returns where a landmark is drawn, so gameplay targets sit on the actual face.

`BaseLevel` wraps these: call `draw_backdrop()` first in a level's `_draw()`, `draw_hud_bands()` last, and use `react(face, seconds)` plus `patient_face(base)` for short reactions (wince, grin) that also pick up the current stress.

The project renders at a 1152x648 base resolution and scales to the window (`canvas_items` stretch, `keep` aspect), so levels can lay out in fixed design pixels.

## Data Flow Diagram

```mermaid
graph TD
    Input[Player Input] --> Level[Level script]
    Level --> |add_stress| GameState[GameState autoload]
    GameState --> |stress_changed| HUD[Level stress bar]
    GameState --> |Stress >= 100: game_over| LevelManager[LevelManager autoload]
    Level --> |Goal met: win_level| GameState
    GameState --> |Autosave| Save[(user://game_state.save)]
    Save --> |Load at startup| GameState
    GameState --> |level_won| LevelManager
    LevelManager --> Overlay[LevelOverlay result screens]
    GameState --> |Won / lost / stress| Audio[AudioManager autoload]
    Level --> |play_sfx, set_failure| Audio
    Overlay --> |Next / Retry / Menu| LevelManager
    GameState --> |Unlocked / passed levels| Select[Level select]
    Select --> |load_level| LevelManager
```

## Migration Considerations (React to Godot)

1. **Re-renders vs. Game Loop:** In React, state changes triggered re-renders, causing optimization issues (e.g., the Bolt Optimization notes). In Godot, state changes are handled in `_process(delta)` or `_physics_process(delta)`, updating properties directly without "re-rendering" the scene tree.
2. **Component to Node:** React components translate to Godot Scenes (`.tscn`) and Nodes.
3. **State Management:** Props drilling is replaced by Signals and Autoloads. The `GameState` Singleton will emit a `stress_changed` signal, which the HUD listens to.
