# Cranial Nerve Crisis - Godot Migration

![Godot Engine](https://img.shields.io/badge/Godot-4.x-blue?logo=godot-engine&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

## Project Description

**Cranial Nerve Crisis** is a physics-based comedy game about being a very clumsy doctor. You use awkward
controls to perform twelve steps of a cranial nerve exam, and simple-looking actions can go hilariously
wrong. The challenge is to stay in control while the patient and every limb around them react with exaggerated
physics.

The goal is not to make an exact medical simulation. The game deliberately makes procedures harder than
they should be, mixing quiet medical-asylum atmosphere with chaotic, absurd failures.

[Play the browser version](https://allseeingowl.github.io/Godot-Crane-Nerves/).

This repository is the Godot version of a game that began as a web prototype. The design and migration
documents below preserve the game's mechanics and "ambient dread" as the project is developed.

## Quick Start & Documentation

**New to the project? Start here:**
- 🚀 **[QUICK_START.md](QUICK_START.md)**: System requirements, cloning, and running the game.

**Comprehensive Documentation:**
- 🏗️ **[Architecture](docs/ARCHITECTURE.md)**: High-level system design and data flow.
- 🎮 **[Gameplay Mechanics](docs/GAMEPLAY.md)**: Rules, win/lose conditions, and level overviews.
- 🔊 **[Audio](docs/AUDIO.md)**: What plays when, and how the from-scratch sounds are generated.
- 🔌 **[API Reference](docs/API.md)**: Documentation of major scripts and singletons.
- 🐛 **[Debugging](docs/DEBUGGING.md)**: Common Godot 4 issues and how to use the profiler.
- ⚡ **[Performance](docs/PERFORMANCE.md)**: Optimization tips and known bottlenecks.
- 📦 **[Deployment](docs/DEPLOYMENT.md)**: Building and releasing the game.
- 📝 **[ADRs (Architecture Decision Records)](adr/)**: Technical decisions (e.g., why Godot over React).
- 📊 **[Project Progress](PROGRESS.md)**: Completed features, in-progress features, and blockers.

## Design & Migration Reference

To understand the core design, constraints, and source-of-truth logic extracted from the original React prototype, please refer to the following:
- 📖 **[Game Design Document](docs/GAME_DESIGN.md)**: The master plan and core feel of the game.
- 📂 **[Migration Documentation](docs/migration/)**: A directory containing all extracted mechanics, state transitions, math utils, and level logic used to guide the Godot implementation. These docs serve as the primary reference when implementing new features.

## Prerequisites

To run, test, and contribute to this project, you will need:
- **Godot Engine**: Version **4.1.3** is required. You can download it from [godotengine.org](https://godotengine.org/).
- **Git**: For version control and cloning the repository.

## Installation Instructions

1. **Clone the repository:**
   ```bash
   git clone https://github.com/AllSeeingOwl/Godot-Crane-Nerves.git
   cd Godot-Crane-Nerves
   ```

2. **Open the project in Godot:**
   - Launch the Godot Engine.
   - Click on the **Import** button in the Project Manager.
   - Navigate to the cloned `Godot-Crane-Nerves` folder.
   - Select the `project.godot` file in the cloned folder.
   - Click **Import & Edit**.

## How to Run and Test Locally

1. Once the project is open in the Godot Editor, navigate to the `FileSystem` dock.
2. Click the **Play Project** button (`F5`) to start from the main menu, or open a level scene (e.g. `scenes/levels/Level1_Olfactory.tscn`) and click **Play Current Scene** (`F6`) to jump straight into it.
3. Use the editor's debugging tools to inspect physics, stress parameters, and variables as you interact with the game.

**Saved progress:** in the game, only Level 1 is open at first; passing a level unlocks the next, and progress is saved to `user://game_state.save` (in Godot, **Project -> Open User Data Folder**). Use **Reset Progress** on the level select screen, or delete that file, to start over. Playing a level scene directly with `F6` skips the lock. **Developer backdoor:** press **Ctrl+Shift+U** on the level select screen to open every level for this session (marked `[DEV]`); it isn't saved and doesn't mark anything passed. Press it again to turn it off.

**Running the tests:** install Godot 4.1.3, then run `GODOT=/path/to/godot ./run_tests.sh`. It downloads the GUT test addon into `addons/gut` (gitignored) on first run. CI also runs `gdlint` (`pip install "gdtoolkit==4.*"`). Tests save to a separate throwaway file, so they never touch your progress.

## GitHub Pages Deployment (Play in Browser)

### Frequently Asked Questions (FAQ)

**Q: Why does my GitHub Pages link display the README file instead of the game?**
**A:** By default, GitHub Pages is set to serve the `main` branch, which renders `README.md`. To play the exported Godot game:
1. Go to your repository on GitHub: **Settings -> Pages**.
2. Under **Build and deployment -> Source**, select **Deploy from a branch**.
3. Under **Branch**, select `gh-pages` and `/ (root)`, then click **Save**.
4. Once saved, refresh your site URL (`https://<username>.github.io/<repository-name>/`) to play the game!

**Q: Do I need to download Godot into this repo?**
**A:** No, you do **not** need to download or commit Godot into the repository.
- **GitHub Pages:** GitHub Actions automatically downloads Godot and exports the game assets (`index.html`, `index.wasm`, etc.) to the `gh-pages` branch.
- **Local Development:** Download Godot Engine (v4.1.3) onto your local computer as a desktop application to open and test the project locally.

The project is configured to automatically export and deploy Web builds to **GitHub Pages**:

- **Automated Workflow**: On pushes to `main`, the `.github/workflows/godot-web-export.yml` CI/CD pipeline exports the HTML5/Web build, injects `coi-serviceworker` to enable `SharedArrayBuffer` Cross-Origin Isolation, creates a `.nojekyll` file, and deploys to the `gh-pages` branch.
- **Enabling GitHub Pages**: In your repository's **Settings** -> **Pages**, set **Source** to **Deploy from a branch**, choose the `gh-pages` branch and `/ (root)` directory, and click **Save**.
- **Play Online**: Once enabled, the game can be played directly in any modern browser at `https://<your-username>.github.io/<repository-name>/`.

## Project Folder Structure

The project is organized to maintain a clear separation between migration documentation and actual game assets:

```
Godot-Crane-Nerves/
├── docs/
│   ├── migration/                # Extracted React prototype logic (source of truth)
│   │   ├── 00_Game_Design_Document.md
│   │   ├── 01_GameEngine_State.md
│   │   ├── 02-05_Level*.md       # Prototype logic for Levels 1-4 only
│   │   ├── 06_DoctorsOffice3D_Layout.md
│   │   ├── 07_Math_Utils.md
│   │   └── 08_AI_PROMPTS.md
│   └── ...                       # Architecture, API, gameplay (all 9 levels), deployment docs
├── adr/                          # Architecture Decision Records
├── assets/                       # Fonts (VT323) and generated audio (assets/audio/); no sprites yet
├── resources/                    # Custom Godot resources (empty so far)
├── scenes/
│   ├── levels/                   # Level1_Olfactory.tscn ... Level9_Hypoglossal.tscn
│   ├── ui/                       # Main menu, level select, HUD
│   ├── environments/             # 3D doctor's office (not used by levels yet)
│   └── player/                   # Ragdoll character and 3D test player
├── scripts/
│   ├── Singletons/GameState.gd   # Autoload: stress, unlocks, saved progress
│   ├── Singletons/AudioManager.gd # Autoload: music, SFX, heart monitor, captions
│   ├── audio/dialogue.gd         # Deadpan caption lines
│   ├── level_manager.gd          # Autoload: scene changes, win/lose screens
│   ├── levels/                   # BaseLevel.gd + one script per level
│   ├── ui/level_overlay.gd       # Restart/Menu buttons, pause menu, result screens
│   ├── art/patient_kit.gd        # Shared code-drawn exam room and patient
│   └── Character/, environments/ # Ragdoll and 3D office scripts
├── tests/                        # GUT unit and integration tests (run_tests.sh)
├── tools/install_gut.sh          # Downloads the GUT addon
├── tools/generate_audio.py       # Generates every sound from scratch (numpy)
└── README.md                     # This file
```

*Note: The Markdown (`.md`) files in `docs/migration/` contain the extracted logic from the original React prototype, which only covers Levels 1-4. When implementing new features, refer to these documents as the primary source of truth for math and game logic; for Levels 5-9 the [Game Design Document](docs/migration/00_Game_Design_Document.md) and [Gameplay](docs/GAMEPLAY.md) are the reference.*

## Contribution Guidelines

We welcome contributions to help migrate the React prototype into a fully functional Godot game!

1. **Fork the repository** and create a new branch for your feature or bug fix (`git checkout -b feature/my-new-feature`).
2. **Read the Design Documents**: Before starting, review `docs/migration/00_Game_Design_Document.md` and the relevant level documentation to ensure your work aligns with the original vision.
3. **Use the AI Prompts**: If using an AI assistant to write code, leverage the instructions in `docs/migration/08_AI_PROMPTS.md` and the level-specific markdown files.
4. **Follow Godot Best Practices**: Use GDScript conventions, keep scenes modular, and avoid hardcoding values where possible.
5. **Commit your changes**: Write clear, descriptive commit messages.
6. **Push to the branch**: `git push origin feature/my-new-feature`.
7. **Open a Pull Request**: Describe your changes and link to any relevant issues.

## Licensing

This project is licensed under the MIT License. Feel free to use, modify, and distribute the code, but please provide appropriate attribution.
