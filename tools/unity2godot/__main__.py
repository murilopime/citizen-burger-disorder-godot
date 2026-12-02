"""Convert the Unity project into Godot resources.

usage: uv run --with pyyaml --with numpy python -m unity2godot <Unity Assets dir> <Godot project dir>
Re-runnable: everything is written under <Godot project>/assets/.
"""
import sys
import time
from pathlib import Path

from .assets import Project
from .scene import SceneConverter


def main():
    src = Path(sys.argv[1]).resolve()
    dst = Path(sys.argv[2]).resolve()
    t0 = time.time()
    p = Project(src, dst)
    p.convert_all()
    print(f"assets: {len(p.texture_res)} textures, {len(p.mesh_res)} meshes, "
          f"{len(p.material_res)} materials, {len(p.audio_res)} audio, {len(p.font_res)} fonts "
          f"({time.time() - t0:.1f}s)")
    scenes = sorted(list(src.rglob("*.unity")) + list(src.rglob("*.prefab")))
    ok = 0
    for f in scenes:
        try:
            SceneConverter(p, f).convert(p.out_path(f, ".tscn"), is_prefab=f.suffix == ".prefab")
            ok += 1
        except Exception as e:
            import traceback
            traceback.print_exc()
            p.warn(f"{f.name}: scene failed: {type(e).__name__}: {e}")
    print(f"scenes: {ok}/{len(scenes)} ({time.time() - t0:.1f}s)")
    if p.warnings:
        uniq = sorted(set(p.warnings))
        print(f"{len(uniq)} warnings:")
        for w in uniq[:60]:
            print("  -", w)


if __name__ == "__main__":
    main()
