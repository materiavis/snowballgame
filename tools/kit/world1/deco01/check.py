"""Check of set deco01 of the world1 kit (issue #193).

    python tools/kit/world1/deco01/check.py --out <folder written by deco01/generate.py>

1. Copied templates: every Deco template equals its zone01 source in tools/kit/world1/zone01/
   parts.json (mesh hash, mesh size, centre, triangles, budget, height, seed, scale range,
   boxes), except for the name and the role, and no box carries a tag or an attribute. Its
   entry in this set's upload list equals the source's entry in zone01/upload-list.json.
2. SquareFloor_1: against its .glb, like every mesh of the kit (triangle budget, origin at the
   bottom centre, size, UVs, texture, normals; ../shared/meshcheck.py), and what only the floor
   needs: 80 x 0.2 x 80, round, the stones no higher than the disc, front +Z, the same mesh as
   floor.py builds from the seed, a Foot without collision, tag or attribute, no scale range.
3. Exactly the templates of the issue that are ready, and nothing else in the upload list.

Exits with 1 and lists every problem if one fails. The two large decoration firs are not ready
(they wait for #170) and are listed, not failed.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))
sys.path.insert(0, str(HERE))

import floor  # noqa: E402
import meshcheck  # noqa: E402
import meshkit as mk  # noqa: E402
from meshcheck import TOL  # noqa: E402

SOURCE_DIR = HERE.parent / "zone01"
UPLOAD_FILE = "upload-list.json"
# Issue #193, section Parts: Deco template -> (zone01 source, height at scale 1, budget, scale).
COPIES = {
    "DecoTaennchen_1": ("Taennchen_1", 4.00, 400, (1.0, 1.3)),
    "DecoTaennchen_2": ("Taennchen_2", 4.00, 400, (1.0, 1.3)),
    "DecoLargeFir_1": ("LargeFir_1", 7.69, 1200, (1.0, 1.3)),
    "DecoLargeFir_2": ("LargeFir_2", 7.69, 1200, (1.0, 1.3)),
    "DecoSmallRock_1": ("SmallRock_1", 2.00, 400, (1.0, 1.3)),
    "DecoSmallRock_2": ("SmallRock_2", 2.00, 400, (1.0, 1.3)),
    "DecoRockBlock_1": ("RockBlock_1", 5.76, 1200, (1.0, 1.3)),
    "DecoRockBlock_2": ("RockBlock_2", 5.76, 1200, (1.0, 1.3)),
}
# Not ready until #170 (lights on LargeFir) is merged and uploaded. Empty this with generate.py.
NOT_READY = {"DecoLargeFir_1", "DecoLargeFir_2"}
# Fields of a copy that may differ from the source; everything else must be equal.
OWN_FIELDS = {"template", "part", "role", "kind", "source", "boxes"}

FLOOR = "SquareFloor_1"
FLOOR_SIZE = (80.0, 0.2, 80.0)
FLOOR_BUDGET = 1200


def check_copies(parts, uploads, source_parts, source_uploads, problem, rows):
    by_name = {e.get("template"): e for e in parts.get("templates", [])}
    for name, (source_name, height, budget, scale) in COPIES.items():
        if name in NOT_READY:
            if name in by_name or name in uploads:
                problem(name, "is not ready (waits for #170) and must not be in the set yet")
            continue
        entry, source = by_name.get(name), source_parts.get(source_name)
        if entry is None:
            problem(name, "is missing from parts.json")
            continue
        if source is None:
            problem(name, f"source {source_name} is missing from zone01/parts.json")
            continue
        if entry.get("source") != {"set": "zone01", "template": source_name}:
            problem(name, f"source must be zone01 {source_name}, is {entry.get('source')}")
        if entry.get("part") != name.rsplit("_", 1)[0]:
            problem(name, f"part must be {name.rsplit('_', 1)[0]}, is {entry.get('part')}")
        for key in sorted(set(entry) | set(source)):
            if key in OWN_FIELDS:
                continue
            if entry.get(key) != source.get(key):
                problem(name, f"{key} differs from {source_name}: {entry.get(key)} != {source.get(key)}")
        # The values of the issue: the source must still be what the issue copies.
        if entry.get("height") != height or entry.get("budget") != budget:
            problem(name, f"height and budget must be {height} and {budget}")
        if (entry.get("scaleMin"), entry.get("scaleMax")) != scale:
            problem(name, f"scale range must be {scale[0]}-{scale[1]}")
        if not isinstance(entry.get("triangles"), int) or entry["triangles"] > budget:
            problem(name, f"{entry.get('triangles')} triangles is over the budget of {budget}")

        boxes, source_boxes = entry.get("boxes", []), source.get("boxes", [])
        if len(boxes) != len(source_boxes):
            problem(name, f"has {len(boxes)} boxes, {source_name} has {len(source_boxes)}")
        for box, source_box in zip(boxes, source_boxes):
            where = f"{name}.{box.get('name')}"
            if box.get("tags") != [] or box.get("attributes") != {}:
                problem(where, f"decoration boxes carry no tag and no attribute, has {box.get('tags')} {box.get('attributes')}")
            for key in sorted(set(box) | set(source_box)):
                if key not in ("tags", "attributes") and box.get(key) != source_box.get(key):
                    problem(where, f"{key} differs from {source_name}: {box.get(key)} != {source_box.get(key)}")
            # Decoration stops ball and character like the obstacle it copies (issue #193).
            if box.get("canCollide") is False:
                problem(where, "decoration boxes keep CanCollide on")

        if uploads.get(name) != source_uploads.get(source_name):
            problem(name, f"upload entry {uploads.get(name)} differs from zone01 {source_name} {source_uploads.get(source_name)}")
        rows.append((name, entry.get("seed"), entry.get("triangles"), budget, entry.get("meshSize"), f"{scale[0]}-{scale[1]}", len(boxes)))


def check_floor(parts, out, problem, rows):
    entry = next((e for e in parts.get("templates", []) if e.get("template") == FLOOR), None)
    if entry is None:
        problem(FLOOR, "is missing from parts.json")
        return
    palette = meshcheck.check_palette(problem, out, parts.get("texture", {}), mk)
    if entry.get("budget") != FLOOR_BUDGET:
        problem(FLOOR, f"budget must be {FLOOR_BUDGET}, is {entry.get('budget')}")
    if entry.get("seed") != floor.SEED or not isinstance(entry.get("seed"), int):
        problem(FLOOR, f"seed must be {floor.SEED}, is {entry.get('seed')}")
    mesh = meshcheck.check_glb(problem, FLOOR, entry, out, FLOOR_BUDGET, palette, mk)
    if mesh is None:
        return

    size, positions, uvs = mesh["size"], mesh["positions"], mesh["uvs"]
    if np.abs(size - np.array(FLOOR_SIZE)).max() > TOL:
        problem(FLOOR, f"size must be {FLOOR_SIZE}, is {size.round(4)}")
    if np.abs(np.array(entry.get("meshCentre") or [9, 9, 9]) - np.array([0.0, FLOOR_SIZE[1] / 2, 0.0])).max() > TOL:
        problem(FLOOR, f"meshCentre must be [0, 0.1, 0], is {entry.get('meshCentre')}")
    # Round: nothing outside the circle of 40.
    radius = np.hypot(positions[:, 0], positions[:, 2]).max()
    if radius > FLOOR_SIZE[0] / 2 + TOL:
        problem(FLOOR, f"reaches {radius:.4f} from the centre, must stay inside {FLOOR_SIZE[0] / 2}")
    # Two kinds of surface: packed snow and the paving stones; the stones make no step.
    bands = set(mk.band_of_uv(uvs).tolist())
    if bands != {mk.SNOW, mk.ROCK}:
        problem(FLOOR, f"must be snow and rock (paving stones), uses bands {sorted(bands)}")
    rock = mk.band_of_uv(uvs) == mk.ROCK
    snow_top = positions[~rock][:, 1].max() if (~rock).any() else 0.0
    rim_top = positions[rock][:, 1].max() if rock.any() else math.inf
    if rim_top > snow_top + 1e-6:
        problem(FLOOR, f"stones reach {rim_top:.4f}, higher than the disc top {snow_top:.4f}")
    if abs(rim_top - entry.get("rimTop", -1)) > TOL:
        problem(FLOOR, f"rimTop in parts.json {entry.get('rimTop')} differs from the glb {rim_top:.4f}")

    # Front +Z and same seed, same mesh: the glb is what floor.py builds from the seed, vertex
    # for vertex, so it was not turned or mirrored; and one stone sits exactly on +Z.
    built, _, _, stones = floor.build(floor.SEED)
    if built.vertices.shape != positions.shape or np.abs(built.vertices - positions).max() > 1e-4:
        problem(FLOOR, "the glb is not the mesh floor.py builds from the seed (generate again)")
    if entry.get("stones") != stones:
        problem(FLOOR, f"stones in parts.json {entry.get('stones')} differ from floor.py {stones}")
    stone_centres = [positions[s].mean(axis=0) for s in shells_of(mesh["faces"], len(positions)) if rock[s].all()]
    front = [c for c in stone_centres if abs(c[0]) < 1e-3 and c[2] > 0]
    back = [c for c in stone_centres if abs(c[0]) < 1e-3 and c[2] < 0]
    if len(stone_centres) != stones:
        problem(FLOOR, f"has {len(stone_centres)} stones, parts.json says {stones}")
    if len(front) != 1 or back:
        problem(FLOOR, "front +Z: exactly one stone must sit on the +Z axis and none on -Z")

    if entry.get("scaleMin") is not None or entry.get("scaleMax") is not None:
        problem(FLOOR, "the floor gets no scale range")
    boxes = entry.get("boxes", [])
    want = {
        "name": "Foot",
        "primaryPart": True,
        "size": list(FLOOR_SIZE),
        "position": [0.0, FLOOR_SIZE[1] / 2, 0.0],
        "tags": [],
        "attributes": {},
        "canCollide": False,
        "canQuery": False,
        "canTouch": False,
    }
    if boxes != [want]:
        problem(FLOOR, f"needs exactly one box {want}, has {boxes}")
    rows.append((FLOOR, entry.get("seed"), mesh["triangles"], FLOOR_BUDGET, [round(float(x), 3) for x in size], "none", len(boxes)))


def shells_of(faces, count):
    parent = list(range(count))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for a, b, c in faces:
        for x, y in ((a, b), (b, c)):
            rx, ry = find(int(x)), find(int(y))
            if rx != ry:
                parent[max(rx, ry)] = min(rx, ry)
    groups = {}
    for v in range(count):
        groups.setdefault(find(v), []).append(v)
    return [np.array(groups[k]) for k in sorted(groups)]


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    uploads = json.loads((HERE / UPLOAD_FILE).read_text(encoding="utf-8")) if (HERE / UPLOAD_FILE).is_file() else {}
    source_parts = {e["template"]: e for e in json.loads((SOURCE_DIR / "parts.json").read_text(encoding="utf-8"))["templates"]}
    source_uploads = json.loads((SOURCE_DIR / UPLOAD_FILE).read_text(encoding="utf-8"))
    problems: list[str] = []
    rows = []

    def problem(where, text):
        problems.append(f"{where}: {text}")

    if parts.get("set") != "deco01":
        problem("parts.json", f"set must be deco01, is {parts.get('set')}")
    names = [e.get("template") for e in parts.get("templates", [])]
    ready = [name for name in COPIES if name not in NOT_READY] + [FLOOR]
    if names != ready:
        problem("parts.json", f"templates must be exactly {ready} in this order, are {names}")
    noted = sorted(item.get("template") for item in parts.get("notReady", []))
    if noted != sorted(NOT_READY):
        problem("parts.json", f"notReady must list {sorted(NOT_READY)}, lists {noted}")
    extra = sorted(set(uploads) - set(ready))
    if extra:
        problem(UPLOAD_FILE, f"entries without a ready template of this set: {extra}")

    check_copies(parts, uploads, source_parts, source_uploads, problem, rows)
    check_floor(parts, out, problem, rows)
    floor_upload = "filled" if FLOOR in uploads else "waiting for upload (Gate 2)"
    print(f"{FLOOR} upload entry: {floor_upload}")
    for name in sorted(NOT_READY):
        print(f"NOT READY: {name} (waits for #170 merged and uploaded)")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
