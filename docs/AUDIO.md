# Audio

All audio in the game is **made from scratch in code** by `tools/generate_audio.py`: sine waves, noise and envelopes, with no samples, recordings or third-party sound libraries. Nothing in `assets/audio/` is copyrighted by anyone else, so it needs no licence, credit or clearance.

**Rule for new sounds:** keep it that way. Either generate the sound in `tools/generate_audio.py`, or use a recording you made yourself. Don't drop in downloaded sounds or music, even "free" ones, without agreeing it first and recording the licence here.

The design document's musical gags (a famous 80s synth-pop song in the mouth, games-console and operating-system startup sounds on failure) are replaced by **original stand-ins** that only nod to the idea: `mouth_groove`, `fail_reboot` and `fail_shutdown` use their own notes and sounds and quote nothing.

## Feel

From the design doc: "ambient dread". Quiet and calm, never loud or aggressive, no jump scares. The calm audio is meant to clash comically with the chaos on screen. Effects are cartoonish (a rubber-duck squeak for an eye poke, a *boink* for the tuning fork), and characters react to disasters with deadpan understatement.

## What plays when

| When | What |
| :--- | :--- |
| Main menu, level select | `menu_theme` (calm music-box loop) |
| In a level | `room_tone` (air + faint fluorescent hum) and a heart-monitor `monitor_beep` that speeds up with stress (about 1.1 s apart at 0 stress, 0.38 s at 100; silent while paused) |
| Level starts | The doctor's intro line as a caption, with a murmur under it |
| Any button | `ui_click` |
| Stress jumps by 4 or more at once | `wrong` (a soft rubbery bonk) |
| Level passed | `pass_chime` + a doctor line (`exam_complete` + a special line after Level 9) |
| Level failed | `fail_shutdown` + a patient line, unless the level chose a special failure (below) |
| **M** key | Mute / unmute everything |

Per level:

| Level | Sounds |
| :--- | :--- |
| 1 Olfactory | `whoosh` (hand too fast), `blech` (surströmming too close), `sniff` + `correct` (smell identified) |
| 2 Optic | `correct` (letter read), `wrong` (eyes off the chart / cross-eyed) |
| 3 Eye Movement | `correct` (point traced), `whoosh` (too fast), `wrong` (near the eye), `squeak` + eye-poke failure |
| 4 Trigeminal | `pin_tink` / `cotton_pat` (touching the target with the sharp / soft end), `correct`; a miss gets the stress-spike bonk |
| 5 Facial Nerve | `squish` (each muscle toggle), `correct` |
| 6 Vestibulocochlear | `boink` (every strike), `fork_hum` (good strike), `correct` (placement) |
| 7 Gag Reflex | `mouth_groove` loops from the moment the depressor enters the mouth; `chomp`, `wrong`, `correct`, `gag` (success), `splat` + vomit failure (`fail_reboot`) |
| 8 Accessory | `strain` (overpowering), `correct` (part passed), `pop` + dislocation / neck failures |
| 9 Hypoglossal | `spit` (whipping), `gulp` (gurgling, swallowing), `slurp` + `correct` (target held), swallowed-tongue failure |

## Dialogue

There are no recorded voices. Lines appear as captions at the bottom of the screen ("Doctor: ..."), with a wordless murmur (`murmur_doctor` / `murmur_patient`) under them. All lines are in `scripts/audio/dialogue.gd`: level intros, win lines, generic failure lines, and the special failures (`EYE_POKE`, `VOMIT`, `DISLOCATION`, `NECK_CRACK`, `SWALLOWED_TONGUE`). The eye-poke and vomit lines come from the design doc.

## Files and mixing

```
assets/audio/
  ambience/  room_tone (loop), monitor_beep
  music/     menu_theme (loop), mouth_groove (loop), pass_chime, exam_complete, fail_shutdown, fail_reboot
  sfx/       ui_click, correct, wrong, squeak, boink, fork_hum, sniff, blech, whoosh, pin_tink,
             cotton_pat, squish, chomp, gag, pop, strain, slurp, spit, gulp, splat
  voice/     murmur_doctor, murmur_patient
```

22.05 kHz mono 16-bit WAV, about 2.8 MB in total. Looping is switched on in code (`AudioManager.LOOPING`), not in Godot's import settings, because `.import` files aren't committed.

Audio buses (`default_bus_layout.tres`): **Music** (-4 dB), **Ambience** (-8 dB), **SFX** (0 dB), **Voice** (-2 dB), all into **Master**. Adjust the overall mix there; adjust a single sound's loudness with its `peak_db` in the generator.

## Changing or adding a sound

1. Edit or add a function in `tools/generate_audio.py`, decorated with `@sound("<folder>", peak_db=..., loop=...)`.
2. Regenerate (needs Python 3 and numpy):
   ```bash
   python3 tools/generate_audio.py            # everything
   python3 tools/generate_audio.py boink      # just one
   ```
3. For a new sound, add it to `AudioManager.SOUNDS` (and `LOOPING` if it loops), then play it with `AudioManager.play_sfx("name")`. A test fails if a file in `assets/audio/` isn't registered.
4. Commit the script change and the WAV together.

To replace a generated sound with your own recording, save it over the WAV with the same name and stop regenerating that one (`python3 tools/generate_audio.py <the others>`).

## AudioManager API

See [API.md](API.md#audiomanager-scriptssingletonsaudiomanagergd).
