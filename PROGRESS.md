# Project Progress

## Completed Features
- Setup Godot 4.1.3 project structure and 3D environment ("Sterile Doctor's Office")
- Initialized project repositories, unit tests (GUT framework), and CI/CD workflows
- Defined game mechanics, math utilities, and level outlines
- Global Game State management (`GameState` singleton with stress tracking and signals)
- Game HUD per level (stress bar, level info) and a shared `LevelOverlay`: Restart / Menu buttons, Esc pause menu, and exam passed / failed / complete screens
- Level Manager (`LevelManager`) for level routing and transitions
- Base Level template (`BaseLevel`)
- Saved progress and level unlocks: passing a level unlocks the next and autosaves; the level select shows locked / passed levels and can reset progress
- "Skinny Guy" ragdoll physics model, extended into a seated active-ragdoll patient (`PatientRagdoll`)
- 3D doctor's office scene, shown through the reusable `ExamStage3D` (Levels 8 and 9 are the pilots)
- Level 1: Olfactory (Smell) - QWER/AD finger & arm controls with speed/proximity stress tracking
- Level 2: Optic (Vision) - Independently steered eyeballs (WASD / Arrows / gamepad sticks) read a shaky Snellen chart with double vision
- Level 3: Eye Movement - QWOP/OP arm controls tracing 'H' pattern
- Level 4: Trigeminal (Sensation) - Sharp/Soft facial sensation test with severe mouse lag
- Level 5: Facial Nerve (Expression) - Face muscle group controls (1-0 keys) to match facial expressions
- Level 6: Vestibulocochlear (Hearing) - Power meter timing & floaty tuning fork placement
- Level 7: Gag Reflex (IX & X) - WASD arm + mouse-angled tongue depressor in a randomly snapping mouth
- Level 8: Accessory (XI) - Mouse-button doctor pressure vs arrow-key patient resistance (shrug + head turns)
- Level 9: Hypoglossal (XII) - Mouse-guided spring-physics tongue that drifts to one side, five hold targets
- GUT test suite runs in CI
- Audio, all generated from scratch in code (copyright-free): room tone, menu music, a stress-paced heart monitor, cartoon SFX for every level, pass / fail stings, and deadpan doctor / patient captions with murmured voices (`AudioManager`, `tools/generate_audio.py`)
- Shared code-drawn art (PatientKit): exam-room backdrop and an expressive patient used by all 9 levels

## Not Started / To Do
- Moving levels 1-7 onto the 3D exam stage (Levels 8 and 9 are done; the rest still use the 2D PatientKit exam room)
- "The Thick Girl" physics model and jiggle physics
- Character select (Skinny Guy / Thick Girl for both doctor and patient)
- Audio polish: real whispered ASMR voices (current voices are wordless murmurs under captions), equipment rustling, and volume sliders in a settings menu
- "Window of Distraction" environmental vignettes
- Settings menu (the main menu button is a placeholder)
- A full-exam run through all 9 levels with an end-of-run summary
- Level 1 controls still differ from the design doc (vial picking + laggy mouse rather than per-finger Q/W/E/R grasping)

## Blockers
- None at this time.
