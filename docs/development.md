# How to Build

## Layout

| Folder | What it is |
|---|---|
| `godot/` | The Godot project. Open `godot/project.godot` in Godot 4.8. |
| `godot/assets/` | Content converted from Unity: scenes, prefabs (`.tscn`), meshes (`.obj`), materials, textures, audio, fonts. Mirrors the Unity `Assets/` layout. |
| `godot/tools/` | Debug helpers: `check_scenes.gd` (load every scene headless) and `screenshot.gd` (render PNGs). |
| `godot/addons/godot_ai/` | [Godot AI](https://github.com/hi-godot/godot-ai) MCP plugin (MIT), used to drive the editor from Claude Code. |
| `tools/unity2godot/` | Python converter: Unity YAML scenes/prefabs/meshes/materials/audio → Godot. |
| `unity-original/` | Git submodule: the original Unity project, kept untouched as reference. |

## Run it

Run the project (F5): it opens the main menu (`godot/scenes/main_menu.tscn`); Play loads the restaurant (`godot/scenes/game.tscn`).

## Making the .exe

One file for 64-bit Windows, with everything in it but the tools and the editor
plugin (needs the export templates of the same Godot version; the Steam one has
them already):

```sh
godot --headless --path godot --export-release Windows ../build/CitizenBurgerDisorder.exe
```

Everybody who plays together needs the same one. It is not signed, so Windows
warns the first time (More info, Run anyway), and the host has to let it
through the firewall.
