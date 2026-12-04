"""Asset conversion: GUID index, meshes (-> .obj), materials (-> .tres),
textures/fonts (copied), audio clips (-> .ogg).

Coordinate convention: Unity is left-handed (+Z forward), Godot right-handed
(-Z forward). We mirror the Z axis everywhere: positions/normals get z negated
and triangle winding is reversed; see scene.py for the matching transform math.
"""
from __future__ import annotations

import math
import re
import shutil
import struct
from dataclasses import dataclass, field
from pathlib import Path

from . import uyaml
from .uyaml import as_list, inum, num, ref

BUILTIN_GUID_EXTRA = "0000000000000000e000000000000000"
BUILTIN_GUID_SHADER = "0000000000000000f000000000000000"

# Unity built-in meshes (guid ...e000) -> Godot primitive description
BUILTIN_MESHES = {
    10202: ("BoxMesh", {"size": (1.0, 1.0, 1.0)}),
    10206: ("CylinderMesh", {"top_radius": 0.5, "bottom_radius": 0.5, "height": 2.0}),
    10207: ("SphereMesh", {"radius": 0.5, "height": 1.0}),
    10208: ("CapsuleMesh", {"radius": 0.5, "height": 2.0}),
    10209: ("PlaneMesh", {"size": (10.0, 10.0)}),
    10210: ("QuadMesh", {"size": (1.0, 1.0)}),
}


def builtin_unity_meshes() -> dict:
    """Unity's built-in Cube and Plane rebuilt in Godot space with Unity-style UVs.

    Godot's BoxMesh packs the faces into a 3x2 atlas and its PlaneMesh maps the
    texture rotated 180 degrees relative to Unity's Plane, so textured cubes
    and planes (e.g. the pictures on the restaurant walls) came out wrong.
    UVs use the OBJ convention (v up); triangles are CCW seen from outside.
    """
    out = {}
    # Cube: every face shows the whole texture, upright when seen from outside.
    pos, nrm, uv, tri = [], [], [], []
    faces = [  # normal, right, up
        ((0, 0, 1), (1, 0, 0), (0, 1, 0)),
        ((0, 0, -1), (-1, 0, 0), (0, 1, 0)),
        ((1, 0, 0), (0, 0, -1), (0, 1, 0)),
        ((-1, 0, 0), (0, 0, 1), (0, 1, 0)),
        ((0, 1, 0), (1, 0, 0), (0, 0, -1)),
        ((0, -1, 0), (1, 0, 0), (0, 0, 1)),
    ]
    for n, r, u in faces:
        base = len(pos)
        for fr, fu in ((0, 0), (1, 0), (1, 1), (0, 1)):
            p = tuple(0.5 * n[i] + (fr - 0.5) * r[i] + (fu - 0.5) * u[i] for i in range(3))
            pos.append(p)
            nrm.append(tuple(float(c) for c in n))
            uv.append((float(fr), float(fu)))
        tri += [base, base + 1, base + 2, base, base + 2, base + 3]
    out[10202] = MeshData("UnityCube", pos, nrm, uv, [tri])

    # Plane: 10x10, facing +Y. Unity puts uv (0,0) at its (+5, +5) corner,
    # i.e. u grows toward -X and v toward -Z (Unity) = +Z (Godot, mirrored).
    pos, nrm, uv, tri = [], [], [], []
    n = 10
    for j in range(n + 1):
        for i in range(n + 1):
            x = -5 + 10 * i / n
            z = -5 + 10 * j / n
            pos.append((x, 0.0, z))
            nrm.append((0.0, 1.0, 0.0))
            uv.append(((5 - x) / 10, (5 + z) / 10))
    for j in range(n):
        for i in range(n):
            a = j * (n + 1) + i
            b, c, d = a + 1, a + n + 1, a + n + 2
            tri += [a, c, d, a, d, b]  # CCW seen from +Y
    out[10209] = MeshData("UnityPlane", pos, nrm, uv, [tri])

    # Capsule: radius 0.5, height 2. Unity spreads v linearly over the height
    # (Godot's CapsuleMesh gives each cap a fixed third, squashing the NPC
    # skins: hair and face). u wraps once around, with u = 0.5 at the front
    # (Unity +Z = Godot -Z) and growing to the right of someone looking at it.
    pos, nrm, uv, tri = [], [], [], []
    segs, cap_rings, cyl_rings = 24, 8, 4
    profile = []  # (y, ring radius, normal xz scale, normal y)
    for k in range(cap_rings + 1):  # bottom cap, pole to equator
        phi = -math.pi / 2 + (math.pi / 2) * k / cap_rings
        profile.append((-0.5 + 0.5 * math.sin(phi), 0.5 * math.cos(phi), math.cos(phi), math.sin(phi)))
    for k in range(1, cyl_rings + 1):
        profile.append((-0.5 + k / cyl_rings, 0.5, 1.0, 0.0))
    for k in range(1, cap_rings + 1):  # top cap, equator to pole
        phi = (math.pi / 2) * k / cap_rings
        profile.append((0.5 + 0.5 * math.sin(phi), 0.5 * math.cos(phi), math.cos(phi), math.sin(phi)))
    for y, r, nxz, ny in profile:
        for i in range(segs + 1):
            u = i / segs  # seam at the back (u = 0 / 1), front at u = 0.5
            th = 2 * math.pi * (u - 0.5)
            dx, dz = -math.sin(th), -math.cos(th)
            pos.append((r * dx, y, r * dz))
            nrm.append((nxz * dx, ny, nxz * dz))
            uv.append((u, (y + 1) / 2))
    row = segs + 1
    for j in range(len(profile) - 1):
        for i in range(segs):
            a = j * row + i
            b, c, d = a + 1, a + row, a + row + 1
            tri += [a, b, d, a, d, c]  # CCW seen from outside
    out[10208] = MeshData("UnityCapsule", pos, nrm, uv, [tri])
    return out


# NPC skins saved with the artist's magenta guide line still painted on.
TEXTURES_WITH_GUIDE_LINE = {"Resources/skins/6.png", "Resources/skins/TEMPLATE.png"}


def godot_name(rel: str) -> str:
    return rel.replace("\\", "/")


@dataclass
class MeshData:
    name: str
    positions: list
    normals: list | None
    uvs: list | None
    submeshes: list  # list of flat index lists (already mirrored winding)


@dataclass
class Project:
    unity_assets: Path
    out_root: Path  # Godot project root
    out_sub: str = "assets"
    guid_to_path: dict = field(default_factory=dict)  # guid -> Path (unity file)
    meshes: dict = field(default_factory=dict)  # guid -> MeshData
    mesh_res: dict = field(default_factory=dict)  # guid -> res:// path of .obj
    material_res: dict = field(default_factory=dict)  # guid -> res:// .tres
    texture_res: dict = field(default_factory=dict)  # guid -> res:// png
    audio_res: dict = field(default_factory=dict)  # guid -> res:// ogg
    script_names: dict = field(default_factory=dict)  # guid -> class name
    builtin_res: dict = field(default_factory=dict)  # unity builtin fileID -> res:// obj
    font_res: dict = field(default_factory=dict)
    warnings: list = field(default_factory=list)
    _layer_matrix: list = None

    # physics layers -------------------------------------------------------
    def layer_mask(self, layer: int) -> int:
        """Unity's layer collision matrix row for `layer`, as a Godot mask.

        Unity layer N maps to Godot physics layer N + 1 (bit N), so masks
        carry over bit for bit."""
        if self._layer_matrix is None:
            self._layer_matrix = []
            f = self.unity_assets.parent / "ProjectSettings" / "DynamicsManager.asset"
            if f.exists():
                text = f.read_text(errors="replace")
                m = re.search(r"m_LayerCollisionMatrix:\s*\n((?:\s*-\s*\d+\s*\n?)+)", text)
                if m:
                    self._layer_matrix = [int(v) for v in re.findall(r"\d+", m.group(1))]
        if 0 <= layer < len(self._layer_matrix):
            return self._layer_matrix[layer] & 0xFFFFFFFF
        return 0xFFFFFFFF

    # paths --------------------------------------------------------------
    def out_path(self, unity_file: Path, new_ext: str) -> Path:
        rel = unity_file.relative_to(self.unity_assets)
        return (self.out_root / self.out_sub / rel).with_suffix(new_ext)

    def res(self, out_file: Path) -> str:
        return "res://" + godot_name(str(out_file.relative_to(self.out_root)))

    def warn(self, msg: str):
        self.warnings.append(msg)

    # index --------------------------------------------------------------
    def index(self):
        for meta in self.unity_assets.rglob("*.meta"):
            m = re.search(r"^guid:\s*([0-9a-f]{32})", meta.read_text(errors="replace"), re.M)
            if m:
                self.guid_to_path[m.group(1)] = meta.with_suffix("")
        for guid, p in self.guid_to_path.items():
            if p.suffix == ".cs":
                self.script_names[guid] = p.stem

    # conversion ---------------------------------------------------------
    def convert_all(self):
        self.index()
        bdir = self.out_root / self.out_sub / "builtin"
        bdir.mkdir(parents=True, exist_ok=True)
        for fid, md in builtin_unity_meshes().items():
            dst = bdir / f"{md.name}.obj"
            dst.write_text(mesh_to_obj(md), encoding="utf-8")
            self.builtin_res[fid] = self.res(dst)
        for guid, p in sorted(self.guid_to_path.items(), key=lambda kv: str(kv[1])):
            if not p.is_file():
                continue
            ext = p.suffix.lower()
            try:
                if ext in (".png", ".jpg", ".jpeg", ".tga"):
                    self._copy(guid, p, self.texture_res)
                elif ext in (".ttf", ".otf"):
                    self._copy(guid, p, self.font_res)
                elif ext == ".audioclip":
                    self._audio(guid, p)
                elif ext == ".asset" and p.parent.name == "Mesh":
                    self._mesh(guid, p)
            except Exception as e:  # keep going, report at the end
                self.warn(f"{p.name}: {type(e).__name__}: {e}")
        # materials last: they reference textures
        for guid, p in self.guid_to_path.items():
            if p.suffix.lower() == ".mat" and p.is_file():
                try:
                    self._material(guid, p)
                except Exception as e:
                    self.warn(f"{p.name}: {type(e).__name__}: {e}")

    def _copy(self, guid, p, table):
        dst = self.out_path(p, p.suffix.lower())
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(p, dst)
        table[guid] = self.res(dst)
        rel = p.relative_to(self.unity_assets).as_posix()
        if rel in TEXTURES_WITH_GUIDE_LINE:
            self._remove_guide_line(dst)

    def _remove_guide_line(self, png: Path):
        """Paints over the magenta guide line some NPC skins were saved with,
        using the colour next to it on the same row."""
        try:
            from PIL import Image
        except ImportError:
            self.warn(f"{png.name}: install pillow to remove its magenta guide line")
            return
        import numpy as np
        img = Image.open(png).convert("RGBA")
        a = np.array(img)
        r, g, b = (a[..., i].astype(int) for i in range(3))
        strong = (r > 180) & (g < 90) & (b > 180)
        # Anti-aliased edges are paler; take any magenta-ish pixel a few
        # columns either side of the line.
        cols = np.nonzero(strong.sum(axis=0) > 10)[0]
        near = np.zeros(a.shape[1], dtype=bool)
        for c in cols:
            near[max(0, c - 4):c + 5] = True
        magentaish = (r - g > 40) & (b - g > 40)
        guide = strong | (magentaish & near[np.newaxis, :])
        for y, x in zip(*np.nonzero(guide)):
            for dx in range(1, a.shape[1]):
                for xx in (x - dx, x + dx):
                    if 0 <= xx < a.shape[1] and not guide[y, xx]:
                        a[y, x] = a[y, xx]
                        break
                else:
                    continue
                break
        Image.fromarray(a).save(png)

    def _audio(self, guid, p):
        doc = next(iter(uyaml.load(p).values()))
        blob = bytes.fromhex(str(doc.data.get("m_AudioData") or ""))
        if blob[:4] == b"OggS":
            ext = ".ogg"
        elif blob[:4] == b"RIFF":
            ext = ".wav"
        elif blob[:3] == b"ID3" or blob[:2] == b"\xff\xfb":
            ext = ".mp3"
        else:
            self.warn(f"{p.name}: unknown audio format {blob[:8]!r}")
            return
        dst = self.out_path(p, ext)
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(blob)
        self.audio_res[guid] = self.res(dst)

    # meshes ---------------------------------------------------------------
    def _mesh(self, guid, p):
        doc = next((d for d in uyaml.load(p).values() if d.type == "Mesh"), None)
        if doc is None:
            return
        md = decode_mesh(doc.data)
        if md is None:
            self.warn(f"{p.name}: mesh has no readable vertex data")
            return
        self.meshes[guid] = md
        dst = self.out_path(p, ".obj")
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_text(mesh_to_obj(md), encoding="utf-8")
        self.mesh_res[guid] = self.res(dst)

    # materials ------------------------------------------------------------
    def _material(self, guid, p):
        doc = next((d for d in uyaml.load(p).values() if d.type == "Material"), None)
        if doc is None:
            return
        d = doc.data
        props = d.get("m_SavedProperties") or {}
        def entries(v):
            if isinstance(v, dict):
                return as_list(v.get("data"))
            return as_list(v)

        tex = {}
        for e in entries(props.get("m_TexEnvs")):
            name = (e.get("first") or {}).get("name")
            sec = e.get("second") or {}
            tex[name] = sec
        floats = {}
        for e in entries(props.get("m_Floats")):
            floats[(e.get("first") or {}).get("name")] = num(e.get("second"))
        colors = {}
        for e in entries(props.get("m_Colors")):
            colors[(e.get("first") or {}).get("name")] = uyaml.color(e.get("second"))

        shader = ref(d.get("m_Shader"))
        shader_id = shader[0] if shader else 0
        shader_guid = shader[1] if shader else None

        p_shader = self.guid_to_path.get(shader_guid) if shader_guid else None
        if p_shader and p_shader.exists() and 'Shader "TextureChange"' in p_shader.read_text(errors="replace"):
            self._blend_material(guid, p, d, tex, floats, colors)
            return

        lines = []
        ext = []
        main = tex.get("_MainTex") or {}
        r = ref(main.get("m_Texture"))
        if r and r[1] in self.texture_res:
            ext.append(("Texture2D", self.texture_res[r[1]]))
            lines.append(f'albedo_texture = ExtResource("{len(ext)}")')
            sx, sy = uyaml.vec(main.get("m_Scale"), "xy", 1.0)
            ox, oy = uyaml.vec(main.get("m_Offset"), "xy", 0.0)
            if (sx, sy) != (1.0, 1.0):
                lines.append(f"uv1_scale = Vector3({sx:g}, {sy:g}, 1)")
            if (ox, oy) != (0.0, 0.0):
                lines.append(f"uv1_offset = Vector3({ox:g}, {-oy:g}, 0)")
        elif r:
            self.warn(f"{p.name}: _MainTex {r} not found")
        c = colors.get("_Color") or colors.get("_TintColor")
        if c:
            if "_TintColor" in colors and "_Color" not in colors:
                c = tuple(min(1.0, 2 * x) for x in c[:3]) + (c[3],)
            lines.append("albedo_color = Color(%g, %g, %g, %g)" % c)

        kind = classify_shader(shader_id, shader_guid, self.guid_to_path)
        if kind == "cutout":
            lines.append("transparency = 2")
            lines.append(f"alpha_scissor_threshold = {floats.get('_Cutoff', 0.5):g}")
        elif kind in ("transparent", "particle_alpha"):
            lines.append("transparency = 1")
        elif kind == "particle_add":
            lines.append("transparency = 1")
            lines.append("blend_mode = 1")
        if kind.startswith("particle") or kind == "unlit":
            lines.append("shading_mode = 0")
        if kind == "specular":
            lines.append("roughness = %g" % max(0.15, 1.0 - floats.get("_Shininess", 0.08) * 2))
        else:
            lines.append("roughness = 1.0")
        lines.append("metallic_specular = %g" % (0.5 if kind == "specular" else 0.2))

        dst = self.out_path(p, ".tres")
        dst.parent.mkdir(parents=True, exist_ok=True)
        out = [f'[gd_resource type="StandardMaterial3D" format=3]', ""]
        for i, (t, path) in enumerate(ext, 1):
            out.append(f'[ext_resource type="{t}" path="{path}" id="{i}"]')
        if ext:
            out.append("")
        out.append("[resource]")
        out.append(f'resource_name = "{d.get("m_Name", p.stem)}"')
        out += lines
        dst.write_text("\n".join(out) + "\n", encoding="utf-8")
        self.material_res[guid] = self.res(dst)

    def _blend_material(self, guid, p, d, tex, floats, colors):
        """Unity "TextureChange" (uncooked/cooked lerp) -> ShaderMaterial."""
        ext = [("Shader", "res://shaders/texture_blend.gdshader")]
        lines = ['shader = ExtResource("1")']
        for unity_name, param in (("_MainTex", "uncooked_texture"), ("_Texture2", "cooked_texture")):
            r = ref((tex.get(unity_name) or {}).get("m_Texture"))
            if r and r[1] in self.texture_res:
                ext.append(("Texture2D", self.texture_res[r[1]]))
                lines.append(f'shader_parameter/{param} = ExtResource("{len(ext)}")')
        main = tex.get("_MainTex") or {}
        sx, sy = uyaml.vec(main.get("m_Scale"), "xy", 1.0)
        ox, oy = uyaml.vec(main.get("m_Offset"), "xy", 0.0)
        lines.append(f"shader_parameter/uv_scale = Vector2({sx:g}, {sy:g})")
        lines.append(f"shader_parameter/uv_offset = Vector2({ox:g}, {-oy:g})")
        c = colors.get("_Color", (1.0, 1.0, 1.0, 1.0))
        lines.append("shader_parameter/albedo = Color(%g, %g, %g, %g)" % c)
        lines.append(f"shader_parameter/blend = {floats.get('_Blend', 0.0):g}")
        dst = self.out_path(p, ".tres")
        dst.parent.mkdir(parents=True, exist_ok=True)
        out = ['[gd_resource type="ShaderMaterial" format=3]', ""]
        for i, (t, path) in enumerate(ext, 1):
            out.append(f'[ext_resource type="{t}" path="{path}" id="{i}"]')
        out += ["", "[resource]", f'resource_name = "{d.get("m_Name", p.stem)}"'] + lines
        dst.write_text("\n".join(out) + "\n", encoding="utf-8")
        self.material_res[guid] = self.res(dst)


def classify_shader(fid, guid, guid_to_path) -> str:
    if guid and guid != BUILTIN_GUID_SHADER:
        p = guid_to_path.get(guid)
        name = p.read_text(errors="replace").split("\n", 2)[0] if p and p.exists() else ""
        if "Transparent" in name:
            return "transparent"
        return "diffuse"
    # Unity 4 built-in shader ids (approximate grouping)
    if fid in (3, 5, 9, 11):
        return "specular"
    if 30 <= fid <= 39:
        return "transparent"
    if 40 <= fid <= 59:
        return "cutout"
    if 100 <= fid <= 109:
        return "unlit"
    if fid in (200, 202):
        return "particle_add"
    if 200 <= fid <= 299:
        return "particle_alpha"
    return "diffuse"


# ---------------------------------------------------------------------------
# Mesh decoding (Unity 4.x serializedVersion 8)

def decode_mesh(d: dict) -> MeshData | None:
    vd = d.get("m_VertexData") or {}
    raw = bytes.fromhex(str(vd.get("_typelessdata") or ""))
    count = inum(vd.get("m_VertexCount"))
    if not raw or not count:
        return None
    channels = as_list(vd.get("m_Channels"))
    streams = as_list(vd.get("m_Streams"))
    mask = inum(vd.get("m_CurrentChannels"))

    def read(ch_index, comps_wanted):
        if not (mask >> ch_index) & 1 or ch_index >= len(channels):
            return None
        ch = channels[ch_index]
        dim = inum(ch.get("dimension"))
        if dim == 0:
            return None
        st = streams[inum(ch.get("stream"))]
        base, stride, off, fmt = inum(st.get("offset")), inum(st.get("stride")), inum(ch.get("offset")), inum(ch.get("format"))
        out = []
        for i in range(count):
            o = base + i * stride + off
            if fmt == 0:
                vals = struct.unpack_from(f"<{dim}f", raw, o)
            elif fmt == 1:
                vals = struct.unpack_from(f"<{dim}e", raw, o)
            else:
                vals = tuple(b / 255.0 for b in raw[o:o + dim])
            out.append(tuple(vals[:comps_wanted]))
        return out

    pos = read(0, 3)
    nrm = read(1, 3)
    uv = read(3, 2)
    if pos is None:
        return None
    ib = bytes.fromhex(str(d.get("m_IndexBuffer") or ""))
    idx = struct.unpack(f"<{len(ib) // 2}H", ib[: len(ib) // 2 * 2])
    subs = []
    for sm in as_list(d.get("m_SubMeshes")):
        first = inum(sm.get("firstByte")) // 2
        n = inum(sm.get("indexCount"))
        topo = inum(sm.get("topology"))
        tri = list(idx[first:first + n])
        if topo == 1:  # strip -> list
            lst = []
            for k in range(len(tri) - 2):
                a, b, c = tri[k], tri[k + 1], tri[k + 2]
                if a == b or b == c or a == c:
                    continue
                lst += [a, b, c] if k % 2 == 0 else [b, a, c]
            tri = lst
        # mirror Z => reverse winding
        flipped = []
        for k in range(0, len(tri) - 2, 3):
            flipped += [tri[k], tri[k + 2], tri[k + 1]]
        subs.append(flipped)
    pos = [(x, y, -z) for x, y, z in pos]
    if nrm:
        nrm = [(x, y, -z) for x, y, z in nrm]
    return MeshData(str(d.get("m_Name") or "mesh"), pos, nrm, uv, subs)


def mesh_to_obj(md: MeshData) -> str:
    out = [f"# converted from Unity mesh {md.name}", f"o {md.name}"]
    out += ["v %.6f %.6f %.6f" % p for p in md.positions]
    if md.uvs:
        out += ["vt %.6f %.6f" % uv for uv in md.uvs]
    if md.normals:
        out += ["vn %.6f %.6f %.6f" % n for n in md.normals]

    def vref(i):
        i += 1
        if md.uvs and md.normals:
            return f"{i}/{i}/{i}"
        if md.uvs:
            return f"{i}/{i}"
        if md.normals:
            return f"{i}//{i}"
        return str(i)

    for s, tri in enumerate(md.submeshes):
        out.append(f"usemtl surface_{s}")
        for k in range(0, len(tri), 3):
            out.append("f " + " ".join(vref(i) for i in tri[k:k + 3]))
    return "\n".join(out) + "\n"
