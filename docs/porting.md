# How to Port a Script

Ports of Unity MonoBehaviours live in `godot/scripts/unity/<ScriptName>.gd`
and extend `UnityComponent`. When such a file exists, the converter attaches
it to every node that had that script in Unity; the original serialized
values stay available through `field("unityFieldName")`. After adding a new
port, re-run the converter.

## Re-running the converter

```sh
git submodule update --init
cd tools
uv run --no-project --with pyyaml --with numpy --with pillow python -m unity2godot ../unity-original/Assets ../godot
```

Coordinates are converted from Unity's left-handed space by mirroring Z.

## Physics layers

Physics layers follow Unity: Unity layer N is Godot physics layer N + 1, and each
body's mask is its row of Unity's layer collision matrix (so NPCs walk through
invisible walls, players and each other, as in the original).
