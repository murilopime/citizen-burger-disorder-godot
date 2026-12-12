"""Loader for Unity's text-serialized YAML (Unity 4.x style).

Every scalar is kept as a string (BaseLoader) so hex blobs and ids never get
mangled; callers convert with num()/vec() helpers. Duplicate mapping keys,
which Unity 4 emits (e.g. repeated `data:` in material property tables), are
collected into a list instead of overwriting each other.
"""
from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

import yaml

try:
    _Base = yaml.CBaseLoader  # libyaml, much faster on the 100k-line scene
except AttributeError:  # pragma: no cover
    _Base = yaml.BaseLoader


class Dup(list):
    """Marks a value assembled from duplicate keys."""


class _Loader(_Base):
    pass


def _construct_mapping(loader, node, deep=False):
    loader.flatten_mapping(node) if hasattr(loader, "flatten_mapping") else None
    out = {}
    for k_node, v_node in node.value:
        k = loader.construct_object(k_node, deep=True)
        v = loader.construct_object(v_node, deep=True)
        if k in out:
            cur = out[k]
            if isinstance(cur, Dup):
                cur.append(v)
            else:
                out[k] = Dup([cur, v])
        else:
            out[k] = v
    return out


_Loader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _construct_mapping)

HEADER = re.compile(r"^--- !u!(-?\d+) &(-?\d+)(.*)$")


@dataclass
class Doc:
    class_id: int
    file_id: int
    type: str
    data: dict
    stripped: bool = False


def load(path: Path) -> dict[int, Doc]:
    text = Path(path).read_text(encoding="utf-8", errors="replace")
    docs: dict[int, Doc] = {}
    chunks: list[tuple[int, int, bool, list[str]]] = []
    cur = None
    for line in text.splitlines():
        m = HEADER.match(line)
        if m:
            cur = (int(m.group(1)), int(m.group(2)), "stripped" in m.group(3), [])
            chunks.append(cur)
        elif cur is not None:
            cur[3].append(line)
    for class_id, file_id, stripped, lines in chunks:
        body = "\n".join(lines)
        if not body.strip():
            continue
        parsed = yaml.load(body, Loader=_Loader)
        if not isinstance(parsed, dict) or not parsed:
            continue
        type_name, data = next(iter(parsed.items()))
        docs[file_id] = Doc(class_id, file_id, type_name, data if isinstance(data, dict) else {}, stripped)
    return docs


# ---- value helpers ---------------------------------------------------------

def num(v, default=0.0) -> float:
    if v is None or v == "":
        return default
    try:
        return float(v)
    except (TypeError, ValueError):
        return default


def inum(v, default=0) -> int:
    # Try an exact integer first: newer Unity fileIDs have up to 19 digits,
    # more than a float holds, and rounding them broke component lookups.
    try:
        return int(str(v).strip())
    except (TypeError, ValueError):
        pass
    try:
        return int(float(v))
    except (TypeError, ValueError):
        return default


def vec(v, keys="xyz", default=0.0):
    if not isinstance(v, dict):
        return tuple(default for _ in keys)
    return tuple(num(v.get(k), default) for k in keys)


def color(v):
    if not isinstance(v, dict):
        return (1.0, 1.0, 1.0, 1.0)
    return tuple(num(v.get(k), 1.0) for k in "rgba")


def as_list(v):
    if v is None or v == "":
        return []
    if isinstance(v, list):
        return list(v)
    return [v]


def ref(v):
    """Return (file_id, guid|None) for a {fileID, guid} reference, or None."""
    if not isinstance(v, dict) or "fileID" not in v:
        return None
    fid = inum(v.get("fileID"))
    guid = v.get("guid")
    if fid == 0 and not guid:
        return None
    return fid, guid
