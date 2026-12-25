"""Unity scene/prefab (.unity/.prefab YAML) -> Godot .tscn."""
from __future__ import annotations

import json
import math
import re
from pathlib import Path

import numpy as np

from . import uyaml
from .assets import BUILTIN_GUID_EXTRA, BUILTIN_MESHES, Project
from .uyaml import as_list, inum, num, ref, vec

CLS = {
    "GameObject": 1, "Transform": 4, "Camera": 20, "Renderer": 23, "MeshFilter": 33,
    "Rigidbody": 54, "MeshCollider": 64, "BoxCollider": 65, "AudioSource": 82,
    "TextMesh": 102, "Light": 108, "MonoBehaviour": 114, "SphereCollider": 135,
    "CapsuleCollider": 136, "SkinnedMeshRenderer": 137, "CharacterController": 143,
}
COLLIDERS = {"BoxCollider", "SphereCollider", "CapsuleCollider", "MeshCollider"}
RENDERERS = {"Renderer", "MeshRenderer", "SkinnedMeshRenderer"}
HANDLED = {"Transform", "MeshFilter", "Rigidbody", "TextMesh", "Light", "Camera",
           "MonoBehaviour", "AudioSource", "CharacterController"} | COLLIDERS | RENDERERS


# ---------------------------------------------------------------------------
# math (all in Godot space after mirroring Z)

def g_pos(v):
    x, y, z = vec(v)
    return np.array([x, y, -z])


def g_quat(v):
    x, y, z, w = vec(v, "xyzw", 0.0)
    if (x, y, z, w) == (0, 0, 0, 0):
        w = 1.0
    return np.array([-x, -y, z, w])


def quat_to_mat(q):
    x, y, z, w = q
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])


def trs(pos, rot3, scale):
    m = np.eye(4)
    m[:3, :3] = rot3 @ np.diag(scale)
    m[:3, 3] = pos
    return m


def fmt(x):
    x = float(x)
    if abs(x) < 1e-7:
        return "0"
    s = f"{x:.6g}"
    return s


def t3d(m):
    b = m[:3, :3]
    o = m[:3, 3]
    vals = [b[0, 0], b[0, 1], b[0, 2], b[1, 0], b[1, 1], b[1, 2], b[2, 0], b[2, 1], b[2, 2], o[0], o[1], o[2]]
    return "Transform3D(" + ", ".join(fmt(v) for v in vals) + ")"


def v3(a):
    return "Vector3(" + ", ".join(fmt(v) for v in a) + ")"


def col(c):
    return "Color(" + ", ".join(fmt(v) for v in c) + ")"


def gstr(s):
    return json.dumps(str(s), ensure_ascii=False)


def decompose(b3):
    s = np.linalg.norm(b3, axis=0)
    s[s == 0] = 1.0
    return b3 / s, s


# ---------------------------------------------------------------------------

class GNode:
    def __init__(self, name, type_, parent=None):
        self.name = name
        self.type = type_
        self.parent = parent
        self.children: list[GNode] = []
        self.props: dict[str, str] = {}
        self.groups: list[str] = []
        if parent is not None:
            parent.add(self)

    def add(self, child):
        used = {c.name for c in self.children}
        base, n = child.name, 2
        while child.name in used:
            child.name = f"{base}_{n}"
            n += 1
        child.parent = self
        self.children.append(child)

    def path(self):
        if self.parent is None:
            return "."
        if self.parent.parent is None:
            return self.name
        return self.parent.path() + "/" + self.name


def clean_name(s):
    s = re.sub(r'[.:@/"%\n\r\t]', "_", str(s or "")).strip()
    return s or "GameObject"


class SceneConverter:
    def __init__(self, project: Project, src: Path):
        self.p = project
        self.src = src
        self.docs = uyaml.load(src)
        self.ext: dict[tuple, str] = {}
        self.ext_order: list[tuple] = []
        self.subs: dict[tuple, str] = {}
        self.sub_order: list[tuple[str, str, list[str]]] = []
        self.go_node: dict[int, GNode] = {}
        self.go_content: dict[int, GNode] = {}
        self.go_world: dict[int, np.ndarray] = {}
        self.pending_meta: list = []

    # resources ------------------------------------------------------------
    def ext_res(self, type_, path):
        key = (type_, path)
        if key not in self.ext:
            self.ext[key] = f"{len(self.ext) + 1}_r"
            self.ext_order.append(key)
        return f'ExtResource("{self.ext[key]}")'

    def sub_res(self, type_, props: list[str]):
        key = (type_, tuple(props))
        if key not in self.subs:
            sid = f"{type_}_{len(self.subs) + 1}"
            self.subs[key] = sid
            self.sub_order.append((sid, type_, props))
        return f'SubResource("{self.subs[key]}")'

    # helpers --------------------------------------------------------------
    def comps(self, go_doc):
        out = []
        for entry in as_list(go_doc.data.get("m_Component")):
            if not isinstance(entry, dict):
                continue
            for _, v in entry.items():
                r = ref(v)
                if r and r[0] in self.docs:
                    out.append(self.docs[r[0]])
        return out

    def go_of(self, doc):
        r = ref(doc.data.get("m_GameObject"))
        return r[0] if r else None

    # main -----------------------------------------------------------------
    def convert(self, out_file: Path, is_prefab: bool):
        gos = {fid: d for fid, d in self.docs.items() if d.type == "GameObject"}
        tr_of_go = {}
        for d in self.docs.values():
            if d.type == "Transform":
                g = self.go_of(d)
                if g is not None:
                    tr_of_go[g] = d
        self.tr_of_go = tr_of_go
        go_of_tr = {d.file_id: self.go_of(d) for d in self.docs.values() if d.type == "Transform"}

        def children_of(go):
            t = tr_of_go.get(go)
            if not t:
                return []
            kids = []
            for c in as_list(t.data.get("m_Children")):
                r = ref(c)
                if r and r[0] in go_of_tr:
                    kids.append(go_of_tr[r[0]])
            return kids

        roots = []
        for g, t in tr_of_go.items():
            if ref(t.data.get("m_Father")) is None and g in gos:
                roots.append((inum(t.data.get("m_RootOrder")), g))
        roots.sort()

        if is_prefab and len(roots) == 1:
            root = None
            root_go = roots[0][1]
            self.build_go(root_go, None, gos, children_of, np.eye(4), rb_world=None)
            scene_root = self.go_node[root_go]
        else:
            scene_root = GNode(clean_name(self.src.stem), "Node3D")
            for _, g in roots:
                self.build_go(g, scene_root, gos, children_of, np.eye(4), rb_world=None)
            self.scene_settings(scene_root)
            self.drop_waypoints(scene_root)
        # script metadata needs final node paths
        for node, mb in self.pending_meta:
            self.script_meta(node, mb)
        out_file.parent.mkdir(parents=True, exist_ok=True)
        out_file.write_text(self.serialize(scene_root), encoding="utf-8")

    @staticmethod
    def drop_waypoints(scene_root):
        """NPCs and rats use navigation meshes (scripts/game/nav.gd): of the
        original waypoint graphs only the markers for the door, the ways out
        of town and the rats' hole are kept."""
        for graph in scene_root.children:
            if graph.name in ("!NavigationGraph", "!RatGraph"):
                graph.children = [c for c in graph.children if re.fullmatch(r"Enterance|RATSPAWN|ExitNode(_\d+)?", c.name)]
                for marker in graph.children:
                    marker.type = "Node3D"
                    marker.children = []
                    marker.props = {k: v for k, v in marker.props.items() if k == "transform"}

    def build_go(self, g, parent, gos, children_of, parent_world, rb_world):
        go = gos[g]
        d = go.data
        comps = self.comps(go)
        by_type: dict[str, list] = {}
        for c in comps:
            by_type.setdefault(c.type, []).append(c)

        t = self.tr_of_go.get(g)
        pos = g_pos(t.data.get("m_LocalPosition")) if t else np.zeros(3)
        rot = quat_to_mat(g_quat(t.data.get("m_LocalRotation"))) if t else np.eye(3)
        scl = np.array(vec(t.data.get("m_LocalScale"), "xyz", 1.0)) if t else np.ones(3)
        local = trs(pos, rot, scl)
        world = parent_world @ local
        self.go_world[g] = world

        rb = (by_type.get("Rigidbody") or [None])[0]
        cc = (by_type.get("CharacterController") or [None])[0]
        colliders = [c for k in COLLIDERS for c in by_type.get(k, [])]
        solid = [c for c in colliders if inum(c.data.get("m_IsTrigger")) == 0]
        triggers = [c for c in colliders if inum(c.data.get("m_IsTrigger")) != 0]

        name = clean_name(d.get("m_Name"))
        uniform_one = np.allclose(scl, 1.0, atol=1e-4)
        if rb is not None or cc is not None:
            ntype = "RigidBody3D" if rb is not None else "CharacterBody3D"
        elif solid and rb_world is None:
            ntype = "StaticBody3D"
        elif triggers and not solid and rb_world is None:
            ntype = "Area3D"
        else:
            ntype = "Node3D"

        node = GNode(name, ntype)
        if parent is not None:
            parent.add(node)
        content = node
        body_is_dynamic = ntype in ("RigidBody3D", "CharacterBody3D")
        # Jolt cannot scale spheres and capsules non-uniformly, so a static
        # body with one is split like a moving body and the scale is baked
        # into its shapes.
        round_shapes = any(c.type in ("SphereCollider", "CapsuleCollider") for c in solid)
        non_uniform = not np.allclose(scl, scl[0], rtol=1e-3)
        if (body_is_dynamic and not uniform_one) or (ntype == "StaticBody3D" and round_shapes and non_uniform):
            node.props["transform"] = t3d(trs(pos, rot, np.ones(3)))
            content = GNode("_Scaled", "Node3D", node)
            content.props["transform"] = t3d(trs(np.zeros(3), np.eye(3), scl))
            bake = np.diag(scl)
        else:
            if not np.allclose(local, np.eye(4), atol=1e-6):
                node.props["transform"] = t3d(local)
            bake = np.eye(3)
        self.go_node[g] = node
        self.go_content[g] = content

        if inum(d.get("m_IsActive"), 1) == 0:
            node.props["visible"] = "false"
            node.props["process_mode"] = "4"
        tag = d.get("m_TagString")
        if tag and tag != "Untagged":
            node.groups.append(str(tag))
        layer = inum(d.get("m_Layer"))
        if layer:
            node.props["metadata/unity_layer"] = str(layer)

        # ---- physics -------------------------------------------------------
        if rb is not None:
            self.rigidbody_props(node, rb)
        if cc is not None:
            self.char_controller(node, cc, bake)
        if ntype in ("RigidBody3D", "CharacterBody3D"):
            for c in solid:
                self.add_shape(node, c, bake, np.zeros(3))
            my_rb_world = world @ np.linalg.inv(trs(np.zeros(3), np.eye(3), scl)) if body_is_dynamic else None
            child_rb = (node, my_rb_world) if rb is not None or cc is not None else None
        elif ntype == "StaticBody3D":
            for c in solid:
                self.add_shape(node, c, bake, np.zeros(3))
            child_rb = None
        elif ntype == "Area3D":
            for c in triggers:
                self.add_shape(node, c, np.eye(3), np.zeros(3))
            triggers = []
            child_rb = None
        else:
            child_rb = None
        if solid and ntype == "Node3D" and rb_world is not None:
            # compound collider part of an ancestor rigidbody
            body, body_world = rb_world
            rel = np.linalg.inv(body_world) @ world
            for c in solid:
                self.add_shape(body, c, rel[:3, :3], rel[:3, 3], suffix=name)
        if triggers:
            area = GNode("Trigger", "Area3D", content)
            for c in triggers:
                self.add_shape(area, c, bake if content is node else np.eye(3), np.zeros(3))
        if ntype in ("StaticBody3D", "RigidBody3D"):
            self.copy_physmat(node, solid)
        # Unity layer N -> Godot physics layer bit N; mask = collision matrix row.
        layer_bits = str(1 << layer)
        layer_mask = str(self.p.layer_mask(layer))
        # (Godot's default mask is 1, so the mask is always written.)
        if ntype != "Node3D":
            if layer:
                node.props["collision_layer"] = layer_bits
            node.props["collision_mask"] = layer_mask
        if triggers:
            if layer:
                area.props["collision_layer"] = layer_bits
            area.props["collision_mask"] = layer_mask

        # ---- rendering -------------------------------------------------------
        promote = [content is node and ntype == "Node3D"]

        def host(type_, child_name):
            if promote[0]:
                promote[0] = False
                node.type = type_
                return node
            return GNode(child_name, type_, content)

        has_text = bool(by_type.get("TextMesh"))
        mf = (by_type.get("MeshFilter") or [None])[0]
        rend = next((c for k in RENDERERS for c in by_type.get(k, [])), None)
        smr = (by_type.get("SkinnedMeshRenderer") or [None])[0]
        if smr is not None:
            self.mesh_instance(host("MeshInstance3D", "Mesh"), smr.data.get("m_Mesh"), smr)
        elif mf is not None and rend is not None and not has_text:
            self.mesh_instance(host("MeshInstance3D", "Mesh"), mf.data.get("m_Mesh"), rend)
        if has_text:
            self.label(host("Label3D", "Text"), by_type["TextMesh"][0], rend)
        for lt in by_type.get("Light", []):
            self.light(host, lt)
        for cam in by_type.get("Camera", []):
            self.camera(host("Camera3D", "Camera"), cam)
        for au in by_type.get("AudioSource", []):
            self.audio(host("AudioStreamPlayer3D", "Audio"), au)

        # ---- scripts & leftovers --------------------------------------------
        for mb in by_type.get("MonoBehaviour", []):
            r = ref(mb.data.get("m_Script"))
            sname = self.p.script_names.get(r[1], None) if r else None
            sname = sname or "MissingScript"
            sn = GNode(sname, "Node", content)
            port = self.p.out_root / "scripts" / "unity" / f"{sname}.gd"
            if port.exists():
                sn.props["script"] = self.ext_res("Script", f"res://scripts/unity/{sname}.gd")
            if inum(mb.data.get("m_Enabled"), 1) == 0:
                sn.props["process_mode"] = "4"
            self.pending_meta.append((sn, mb))
        other = sorted({c.type for c in comps} - HANDLED)
        if other:
            node.props["metadata/unity_components"] = "PackedStringArray(" + ", ".join(gstr(o) for o in other) + ")"

        for kid in children_of(g):
            if kid in gos:
                self.build_go(kid, content, gos, children_of, world, child_rb or rb_world)

    # ---- physics helpers ------------------------------------------------------
    def rigidbody_props(self, node, rb):
        d = rb.data
        node.props["mass"] = fmt(max(num(d.get("m_Mass"), 1), 0.001))
        if inum(d.get("m_UseGravity"), 1) == 0:
            node.props["gravity_scale"] = "0.0"
        if num(d.get("m_Drag")):
            node.props["linear_damp"] = fmt(num(d.get("m_Drag")))
        node.props["angular_damp"] = fmt(num(d.get("m_AngularDrag"), 0.05))
        if inum(d.get("m_IsKinematic")):
            node.props["freeze"] = "true"
            node.props["freeze_mode"] = "1"
        if inum(d.get("m_CollisionDetection")):
            node.props["continuous_cd"] = "true"
        cons = inum(d.get("m_Constraints"))
        for bit, prop in ((2, "axis_lock_linear_x"), (4, "axis_lock_linear_y"), (8, "axis_lock_linear_z"),
                          (16, "axis_lock_angular_x"), (32, "axis_lock_angular_y"), (64, "axis_lock_angular_z")):
            if cons & bit:
                node.props[prop] = "true"

    def char_controller(self, node, cc, bake):
        d = cc.data
        r = num(d.get("m_Radius"), 0.5)
        h = max(num(d.get("m_Height"), 2), 2 * r)
        s = np.abs(np.diag(bake))
        shape = self.sub_res("CapsuleShape3D", [f"radius = {fmt(r * max(s[0], s[2]))}", f"height = {fmt(h * s[1])}"])
        sn = GNode("CollisionShape3D", "CollisionShape3D", node)
        sn.props["transform"] = t3d(trs(bake @ g_pos(d.get("m_Center")), np.eye(3), np.ones(3)))
        sn.props["shape"] = shape
        node.props["metadata/unity_step_offset"] = fmt(num(d.get("m_StepOffset"), 0.3))
        node.props["floor_max_angle"] = fmt(math.radians(num(d.get("m_SlopeLimit"), 45)))

    def copy_physmat(self, node, colliders):
        for c in colliders:
            r = ref(c.data.get("m_Material"))
            if not r or not r[1]:
                continue
            p = self.p.guid_to_path.get(r[1])
            if not p or not p.exists():
                continue
            pm = next(iter(uyaml.load(p).values())).data
            props = [f"friction = {fmt(num(pm.get('dynamicFriction'), 0.6))}",
                     f"bounce = {fmt(num(pm.get('bounciness')))}"]
            node.props["physics_material_override"] = self.sub_res("PhysicsMaterial", props)
            return

    def add_shape(self, body, c, bake3, origin, suffix=None):
        d = c.data
        rot, s = decompose(bake3)
        center = g_pos(d.get("m_Center"))
        shape = None
        local_rot = np.eye(3)
        if c.type == "BoxCollider":
            size = np.abs(np.array(vec(d.get("m_Size"), "xyz", 1.0))) * s
            shape = self.sub_res("BoxShape3D", [f"size = {v3(size)}"])
        elif c.type == "SphereCollider":
            shape = self.sub_res("SphereShape3D", [f"radius = {fmt(num(d.get('m_Radius'), 0.5) * s.max())}"])
        elif c.type == "CapsuleCollider":
            axis = inum(d.get("m_Direction"), 1)
            perp = [i for i in range(3) if i != axis]
            r = num(d.get("m_Radius"), 0.5) * max(s[perp[0]], s[perp[1]])
            h = max(num(d.get("m_Height"), 2) * s[axis], 2 * r)
            shape = self.sub_res("CapsuleShape3D", [f"radius = {fmt(r)}", f"height = {fmt(h)}"])
            if axis == 0:
                local_rot = quat_to_mat([0, 0, math.sin(math.pi / 4), math.cos(math.pi / 4)])
            elif axis == 2:
                local_rot = quat_to_mat([math.sin(math.pi / 4), 0, 0, math.cos(math.pi / 4)])
        elif c.type == "MeshCollider":
            r = ref(d.get("m_Mesh"))
            convex = inum(d.get("m_Convex")) != 0
            if r and r[1] == BUILTIN_GUID_EXTRA:
                if r[0] == 10209:
                    shape = self.sub_res("BoxShape3D", [f"size = {v3(np.array([10, 0.02, 10]) * s)}"])
                    center = center + np.array([0, -0.01, 0])
                elif r[0] == 10207:
                    shape = self.sub_res("SphereShape3D", [f"radius = {fmt(0.5 * s.max())}"])
                else:
                    shape = self.sub_res("BoxShape3D", [f"size = {v3(s)}"])
            elif r and r[1] in self.p.meshes:
                md = self.p.meshes[r[1]]
                pts = [bake3 @ np.array(v) for v in md.positions]
                if convex:
                    data = ", ".join(", ".join(fmt(x) for x in pt) for pt in pts)
                    shape = self.sub_res("ConvexPolygonShape3D", [f"points = PackedVector3Array({data})"])
                else:
                    tris = [i for sm in md.submeshes for i in sm]
                    data = ", ".join(", ".join(fmt(x) for x in pts[i]) for i in tris)
                    shape = self.sub_res("ConcavePolygonShape3D", [f"data = PackedVector3Array({data})"])
                rot, s = np.eye(3), np.ones(3)
            else:
                self.p.warn(f"{self.src.name}: MeshCollider mesh {r} not converted")
                return
        if shape is None:
            return
        sn = GNode("CollisionShape3D" if suffix is None else f"Shape_{suffix}", "CollisionShape3D", body)
        m = np.eye(4)
        m[:3, :3] = rot @ local_rot
        m[:3, 3] = origin + bake3 @ center
        if not np.allclose(m, np.eye(4), atol=1e-6):
            sn.props["transform"] = t3d(m)
        sn.props["shape"] = shape
        if inum(d.get("m_Enabled"), 1) == 0:
            sn.props["disabled"] = "true"

    # ---- rendering helpers --------------------------------------------------
    def mesh_instance(self, node, mesh_ref, rend):
        r = ref(mesh_ref)
        if r is None:
            return
        n_surfaces = 1
        if r[1] == BUILTIN_GUID_EXTRA and r[0] in self.p.builtin_res:
            node.props["mesh"] = self.ext_res("ArrayMesh", self.p.builtin_res[r[0]])
        elif r[1] == BUILTIN_GUID_EXTRA and r[0] in BUILTIN_MESHES:
            type_, props = BUILTIN_MESHES[r[0]]
            plines = []
            for k, v in props.items():
                if isinstance(v, tuple):
                    plines.append(f"{k} = " + ("Vector2(%s)" if len(v) == 2 else "Vector3(%s)") % ", ".join(fmt(x) for x in v))
                else:
                    plines.append(f"{k} = {fmt(v)}")
            node.props["mesh"] = self.sub_res(type_, plines)
        elif r[1] in self.p.mesh_res:
            node.props["mesh"] = self.ext_res("ArrayMesh", self.p.mesh_res[r[1]])
            n_surfaces = len(self.p.meshes[r[1]].submeshes)
        else:
            self.p.warn(f"{self.src.name}: mesh ref {r} not found")
            return
        d = rend.data
        if inum(d.get("m_Enabled"), 1) == 0:
            # Unity only hides this renderer, never the children: drop the
            # render layers instead of hiding the node (and its subtree).
            node.props["layers"] = "0"
            node.props["cast_shadow"] = "0"
        if inum(d.get("m_CastShadows"), 1) == 0:
            node.props["cast_shadow"] = "0"
        mats = as_list(d.get("m_Materials"))
        for i, m in enumerate(mats[:n_surfaces]):
            mr = ref(m)
            if mr and mr[1] in self.p.material_res:
                node.props[f"surface_material_override/{i}"] = self.ext_res("Material", self.p.material_res[mr[1]])
            elif mr and mr[1] not in (BUILTIN_GUID_EXTRA, "0000000000000000f000000000000000"):
                self.p.warn(f"{self.src.name}: material {mr} not found")

    def label(self, node, tm, rend):
        d = tm.data
        node.props["text"] = gstr(d.get("m_Text") or "")
        fs = inum(d.get("m_FontSize")) or 16
        cs = num(d.get("m_CharacterSize"), 1)
        node.props["font_size"] = str(max(fs, 8))
        node.props["pixel_size"] = fmt(cs * 0.1 * fs / max(fs, 8))
        node.props["outline_size"] = "0"
        anchor = inum(d.get("m_Anchor"))
        node.props["horizontal_alignment"] = str(anchor % 3)
        node.props["vertical_alignment"] = str(anchor // 3)
        rgba = inum((d.get("m_Color") or {}).get("rgba"), 0xFFFFFFFF)
        c = [(rgba >> s & 255) / 255 for s in (0, 8, 16, 24)]
        node.props["modulate"] = col(c)
        fr = ref(d.get("m_Font"))
        if fr and fr[1] in self.p.font_res:
            node.props["font"] = self.ext_res("FontFile", self.p.font_res[fr[1]])
        if rend is not None and inum(rend.data.get("m_Enabled"), 1) == 0:
            node.props["layers"] = "0"

    def light(self, host, lt):
        d = lt.data
        kind = inum(d.get("m_Type"), 2)
        type_ = {0: "SpotLight3D", 1: "DirectionalLight3D"}.get(kind, "OmniLight3D")
        node = host(type_, "Light")
        c = uyaml.color(d.get("m_Color"))
        node.props["light_color"] = col(c[:3] + (1.0,))
        node.props["light_energy"] = fmt(num(d.get("m_Intensity"), 1))
        if inum((d.get("m_Shadows") or {}).get("m_Type")):
            node.props["shadow_enabled"] = "true"
        if kind == 2:
            node.props["omni_range"] = fmt(num(d.get("m_Range"), 10))
        elif kind == 0:
            node.props["spot_range"] = fmt(num(d.get("m_Range"), 10))
            node.props["spot_angle"] = fmt(num(d.get("m_SpotAngle"), 30) / 2)
        if inum(d.get("m_Enabled"), 1) == 0:
            node.props["visible"] = "false"

    def camera(self, node, cam):
        d = cam.data
        node.props["fov"] = fmt(num(d.get("field of view"), 60))
        node.props["near"] = fmt(num(d.get("near clip plane"), 0.3))
        node.props["far"] = fmt(num(d.get("far clip plane"), 1000))
        if inum(d.get("orthographic")):
            node.props["projection"] = "1"
            node.props["size"] = fmt(num(d.get("orthographic size"), 5) * 2)
        node.props["metadata/unity_clear_color"] = col(uyaml.color(d.get("m_BackGroundColor")))
        if inum(d.get("m_Enabled"), 1) == 0:
            node.props["current"] = "false"

    def audio(self, node, au):
        d = au.data
        r = ref(d.get("m_audioClip"))
        if r and r[1] in self.p.audio_res:
            node.props["stream"] = self.ext_res("AudioStream", self.p.audio_res[r[1]])
        vol = num(d.get("m_Volume"), 1)
        node.props["volume_db"] = fmt(20 * math.log10(max(vol, 1e-4)))
        node.props["pitch_scale"] = fmt(max(num(d.get("m_Pitch"), 1), 0.01))
        node.props["autoplay"] = "true" if inum(d.get("m_PlayOnAwake"), 1) and inum(d.get("m_Enabled"), 1) else "false"
        node.props["max_distance"] = fmt(num(d.get("MaxDistance"), 500))
        node.props["metadata/unity_loop"] = "true" if inum(d.get("Loop")) else "false"

    # ---- scripts ------------------------------------------------------------
    def script_meta(self, node, mb):
        skip = {"m_ObjectHideFlags", "m_PrefabParentObject", "m_PrefabInternal", "m_GameObject",
                "m_Enabled", "m_EditorHideFlags", "m_Script", "m_Name", "m_EditorClassIdentifier"}
        fields = {k: v for k, v in mb.data.items() if k not in skip}
        node.props["metadata/unity_fields"] = self.variant(fields)

    def variant(self, v):
        if isinstance(v, dict):
            if "fileID" in v:
                r = ref(v)
                if r is None:
                    return "null"
                fid, guid = r
                if guid:
                    for table in (self.p.material_res, self.p.texture_res, self.p.mesh_res, self.p.audio_res, self.p.font_res):
                        if guid in table:
                            return gstr(table[guid])
                    p = self.p.guid_to_path.get(guid)
                    return gstr(f"unity:{p.name if p else guid}")
                tgt = self.docs.get(fid)
                if tgt is None:
                    return "null"
                go = fid if tgt.type == "GameObject" else self.go_of(tgt)
                n = self.go_node.get(go)
                if n is None:
                    return "null"
                return "{" + f'"node": NodePath({gstr(n.path())}), "component": {gstr(tgt.type)}' + "}"
            keys = set(v)
            if keys == {"x", "y", "z"}:
                return "Vector3(%s)" % ", ".join(fmt(num(v[k])) for k in "xyz")
            if keys == {"x", "y", "z", "w"}:
                return "Quaternion(%s)" % ", ".join(fmt(num(v[k])) for k in "xyzw")
            if keys == {"x", "y"}:
                return "Vector2(%s)" % ", ".join(fmt(num(v[k])) for k in "xy")
            if keys == {"r", "g", "b", "a"}:
                return col(uyaml.color(v))
            return "{" + ", ".join(f"{gstr(k)}: {self.variant(x)}" for k, x in v.items()) + "}"
        if isinstance(v, list):
            return "[" + ", ".join(self.variant(x) for x in v) + "]"
        if v is None:
            return "null"
        s = str(v)
        if re.fullmatch(r"-?\d+", s):
            return s
        if re.fullmatch(r"-?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?", s):
            return fmt(float(s))
        return gstr(s)

    # ---- scene settings -----------------------------------------------------
    def scene_settings(self, root):
        rs = next((d for d in self.docs.values() if d.type == "RenderSettings"), None)
        if rs is None:
            return
        d = rs.data
        cam = next((c for c in self.docs.values() if c.type == "Camera"), None)
        bg = uyaml.color(cam.data.get("m_BackGroundColor")) if cam else (0.3, 0.3, 0.4, 1)
        amb = uyaml.color(d.get("m_AmbientLight"))
        props = ["background_mode = 1", f"background_color = {col(bg[:3] + (1.0,))}",
                 "ambient_light_source = 2", f"ambient_light_color = {col(amb[:3] + (1.0,))}"]
        if inum(d.get("m_Fog")):
            fc = uyaml.color(d.get("m_FogColor"))
            props += ["fog_enabled = true", f"fog_light_color = {col(fc[:3] + (1.0,))}",
                      f"fog_density = {fmt(num(d.get('m_FogDensity'), 0.01))}"]
        env = GNode("WorldEnvironment", "WorldEnvironment", root)
        env.props["environment"] = self.sub_res("Environment", props)

    # ---- output -------------------------------------------------------------
    def serialize(self, root: GNode) -> str:
        out = ["[gd_scene format=3]", ""]
        for key in self.ext_order:
            type_, path = key
            out.append(f'[ext_resource type="{type_}" path="{path}" id="{self.ext[key]}"]')
        if self.ext_order:
            out.append("")
        for sid, type_, props in self.sub_order:
            out.append(f'[sub_resource type="{type_}" id="{sid}"]')
            out += list(props)
            out.append("")

        def emit(n: GNode):
            head = f'[node name={gstr(n.name)} type="{n.type}"'
            if n.parent is not None:
                head += f" parent={gstr(n.parent.path())}"
            if n.groups:
                head += " groups=[" + ", ".join(gstr(g) for g in n.groups) + "]"
            out.append(head + "]")
            for k, v in n.props.items():
                out.append(f"{k} = {v}")
            out.append("")
            for c in n.children:
                emit(c)

        emit(root)
        return "\n".join(out)
