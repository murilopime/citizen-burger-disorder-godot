# Citizen Burger Disorder — Godot port

Port of **Citizen Burger Disorder** (Kritz / Nick Blackburn, 2014) from Unity 4.5 to
**Godot 4.7** (GDScript), based on the restored source in
[ThisIsNotAPeople/Citizen-Burger-Disorder](https://github.com/ThisIsNotAPeople/Citizen-Burger-Disorder).
All rights to the original game remain with Nick Blackburn / Kritz.

## Layout

| Folder | What it is |
|---|---|
| `godot/` | The Godot project. Open `godot/project.godot` in Godot 4.7. |
| `godot/assets/` | Content converted from Unity: scenes, prefabs (`.tscn`), meshes (`.obj`), materials, textures, audio, fonts. Mirrors the Unity `Assets/` layout. |
| `godot/tools/` | Debug helpers: `check_scenes.gd` (load every scene headless) and `screenshot.gd` (render PNGs). |
| `godot/addons/godot_ai/` | [Godot AI](https://github.com/hi-godot/godot-ai) MCP plugin (MIT), used to drive the editor from Claude Code. |
| `tools/unity2godot/` | Python converter: Unity YAML scenes/prefabs/meshes/materials/audio → Godot. |
| `unity-original/` | Git submodule: the original Unity project, kept untouched as reference. |

## Status

- [x] Phase 1 — asset & scene conversion (all 49 scenes/prefabs load without errors)
- [ ] Phase 2 — single-player core
  - [x] First-person player with stretchy arms: grab, carry and drop objects
  - [ ] Food & cooking, grill, oven, sink, plates, register, burger stacking
- [ ] Phase 3 — AI: customers (NPC), rats
- [ ] Phase 4 — fire & physics polish
- [ ] Phase 5 — menus & UI (Unity `OnGUI` → Godot Control nodes)
- [ ] Phase 6 — multiplayer (Unity legacy networking → Godot high-level multiplayer, direct IP)
- [ ] Phase 7 — improvements and bug fixes

Unity scripts are not ported yet; each MonoBehaviour became a child `Node` named after
the script, with its serialized field values stored in `metadata/unity_fields`.

## Playing

Run the project (F5); the main scene is `godot/scenes/game.tscn`.

| Input | Action |
|---|---|
| WASD / arrows | Move |
| Mouse | Look |
| Shift / Ctrl | Run / walk slowly |
| Hold Q / E | Stretch out the left / right arm |
| Left mouse (with Q) / Right mouse or Alt (with E) | Grab with that hand; release to drop |
| Esc | Free the mouse (click to capture again) |

Tip: the arm points 30° above where you look (as in the original), so look
down at the counter to reach food lying on it.

## Re-running the converter

```sh
git submodule update --init
cd tools
uv run --no-project --with pyyaml --with numpy python -m unity2godot ../unity-original/Assets ../godot
```

Coordinates are converted from Unity's left-handed space by mirroring Z.
