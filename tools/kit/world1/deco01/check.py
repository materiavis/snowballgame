"""Check of set deco01 of the world1 kit (issue #193).

    python tools/kit/world1/deco01/check.py --out <folder written by deco01/generate.py>

1. Copied templates: every Deco template equals its zone01 source in tools/kit/world1/zone01/
   parts.json (mesh hash, mesh size, centre, triangles, budget, height, seed, scale range,
   boxes), except for the name and the role, and no box carries a tag or an attribute. Its
   entry in this set's upload list equals the source's entry in zone01/upload-list.json.
2. SquareFloor_1: against its .glb, like every mesh of the kit (triangle budget, origin at the
   bottom centre, size, UVs, texture, normals; ../shared/meshcheck.py), and what only the floor
   needs: 100 x 0.2 x 100, round, one open top surface with its edge and no underside (no
   holes in the top, every vertex at y <= 0.2), rock colours only (no snow), a flat top
   whose pattern is colour only (no height difference), joint rings that are round (no visible
   corners), an edge without a step that is never higher than the top, front +Z, the same mesh as floor.py builds from the seed, a Foot
   without collision, tag or attribute, no scale range.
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
FLOOR_SIZE = (100.0, 0.2, 100.0)
FLOOR_BUDGET = 1200
# How far the straight pieces of a joint ring may lie from the true circle, in studs. The rim of
# the plate (48 pieces at radius 49.6) is 0.106 off and reads as round; the ring at 21.5 was
# 0.18 off with 24 pieces and showed its corners (owner, 2026-12-16).
ROUND = 0.11
# And how far a joint ring may turn at one vertex, in degrees: the rings at 8 and 21.5 turned by
# 15 with 24 pieces, which the owner saw as corners; 36 pieces turn by 10, 48 by 7.5.
CORNER = 10.0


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


def tone_of(uvs):
    """The shade a vertex was given (0 = joint, dark .. 1 = light) and its baked light, back
    from its place in the rock band of the palette."""
    inner = mk.BAND_ROWS - 2 * mk.BAND_PAD - 1
    tone = (uvs[:, 1] * mk.TEX_H - 0.5 - mk.BAND_PAD - mk.ROCK * mk.BAND_ROWS) / inner
    light = (uvs[:, 0] * mk.TEX_W - 0.5) / (mk.TEX_W - 1)
    return tone, light


def border_edges(positions, faces):
    """The triangle edges without a neighbour running the other way, as pairs of vertex indices
    (the border of an open surface; a hole or a T-joint shows up here too), and how many edges
    are used twice in the same direction (faces lying on each other). Vertices at the same
    place count as one."""
    place = {}
    ids = [place.setdefault(tuple(np.round(p, 5)), len(place)) for p in positions]
    edges, first = {}, {}
    for tri in faces:
        for k in range(3):
            a, b = int(tri[k]), int(tri[(k + 1) % 3])
            edge = (ids[a], ids[b])
            edges[edge] = edges.get(edge, 0) + 1
            first.setdefault(edge, (a, b))
    border = [first[(x, y)] for (x, y) in edges if (y, x) not in edges]
    return border, sum(1 for n in edges.values() if n != 1)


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

    size, positions, uvs, faces = mesh["size"], mesh["positions"], mesh["uvs"], mesh["faces"]
    top_y = FLOOR_SIZE[1]
    if np.abs(size - np.array(FLOOR_SIZE)).max() > TOL:
        problem(FLOOR, f"size must be {FLOOR_SIZE}, is {size.round(4)}")
    if np.abs(np.array(entry.get("meshCentre") or [9, 9, 9]) - np.array([0.0, top_y / 2, 0.0])).max() > TOL:
        problem(FLOOR, f"meshCentre must be [0, {top_y / 2}, 0], is {entry.get('meshCentre')}")
    if entry.get("diameter") != FLOOR_SIZE[0] or entry.get("height") != top_y:
        problem(FLOOR, f"diameter and height must be {FLOOR_SIZE[0]} and {top_y}, are {entry.get('diameter')} and {entry.get('height')}")
    # Round: nothing outside the circle.
    radius = np.hypot(positions[:, 0], positions[:, 2])
    if radius.max() > FLOOR_SIZE[0] / 2 + TOL:
        problem(FLOOR, f"reaches {radius.max():.4f} from the centre, must stay inside {FLOOR_SIZE[0] / 2}")
    # One plate: a single open surface, the top with its edge and no underside (it would lie in
    # the plane of the ground top). No holes and no T-joints: the only border of the surface is
    # the lowest ring of the edge, on the ground at the full radius.
    if len(shells_of(faces, len(positions))) != 1:
        problem(FLOOR, "must be one connected surface (top and edge), found loose pieces")
    border, doubled = border_edges(positions, faces)
    on_ground_rim = (np.abs(positions[:, 1]) < 1e-6) & (np.abs(radius - FLOOR_SIZE[0] / 2) < TOL)
    stray_border = [edge for edge in border if not (on_ground_rim[edge[0]] and on_ground_rim[edge[1]])]
    if stray_border or doubled:
        problem(FLOOR, f"the top has a hole, a gap or a T-joint: {len(stray_border)} open edges away from the ground rim, {doubled} edges used twice")
    if len(border) - len(stray_border) != floor.EDGE_SEGMENTS:
        problem(FLOOR, f"the open border on the ground must be the {floor.EDGE_SEGMENTS} edges of the lowest ring, has {len(border) - len(stray_border)}")
    tri = positions[faces]
    down = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])[:, 1] < -1e-9
    if down.any():
        problem(FLOOR, f"{int(down.sum())} faces look down: the plate has no underside")

    # No snow, hard plate: rock colours only, none darker than the dark end of the rock palette.
    bands = set(mk.band_of_uv(uvs).tolist())
    if bands != {mk.ROCK}:
        problem(FLOOR, f"must use the rock band only (no snow), uses bands {sorted(bands)}")
    tone, light = tone_of(uvs)
    if tone.min() < -1e-4 or tone.max() > 1 + 1e-4 or np.abs(light - 1.0).max() > 1e-4:
        problem(FLOOR, "colours must lie between the two ends of the rock palette (shade 0..1, baked light 1)")

    # The pattern has no height: every vertex inside the rim of the top lies on the top, and
    # the whole top is covered once by flat faces.
    inside = radius < floor.TOP_R - TOL
    on_top = np.abs(positions[:, 1] - top_y) < 1e-6
    if positions[:, 1].max() > top_y + 1e-6:
        problem(FLOOR, f"reaches {positions[:, 1].max():.4f}, higher than the top {top_y}")
    stray = inside & ~on_top
    if stray.any():
        problem(FLOOR, f"{int(stray.sum())} vertices inside the rim are not at the height of the top: the pattern must be colour only")
    flat = on_top[faces].all(axis=1)
    want_area = floor.EDGE_SEGMENTS / 2 * math.sin(2 * math.pi / floor.EDGE_SEGMENTS) * floor.TOP_R**2
    if abs(mesh["area"][flat].sum() / 2 - want_area) > 1e-2:
        problem(FLOOR, f"the flat top covers {mesh['area'][flat].sum() / 2:.2f} square studs, must cover {want_area:.2f} exactly once")
    # A pattern is there: dark joints and light slabs, both on the flat top.
    if not ((tone[on_top] < floor.JOINT_T + 1e-3).any() and (tone[on_top] > floor.SLAB_T[0] - 1e-3).any()):
        problem(FLOOR, "the top needs dark joints and light slabs")

    # Round joint rings: the dark vertices of the top lie on the rings floor.py names, evenly
    # spread, and with enough of them that no ring shows corners.
    joint = on_top & (tone < floor.JOINT_T + 1e-3)
    rings = [(floor.CENTRE_R, floor.CENTRE_SEGMENTS)] + [(r, count) for r, count, _, _ in floor.RINGS]
    found = {}
    for r in radius[joint]:
        found[round(float(r), 3)] = found.get(round(float(r), 3), 0) + 1
    if found != {round(r, 3): count for r, count in rings}:
        problem(FLOOR, f"joint rings (radius: vertices) must be {dict(rings)}, are {found}")
    for r, count in rings:
        off = r * (1 - math.cos(math.pi / count))
        if off > ROUND or 360.0 / count > CORNER + 1e-9:
            problem(
                FLOOR,
                f"the joint ring at {r} has {count} vertices: {off:.3f} studs off a circle (at most {ROUND}), "
                + f"{360.0 / count:g} degrees per corner (at most {CORNER:g}): it shows corners",
            )

    # The edge: no step and nothing above the top. Going outwards from the rim of the top, the
    # height only falls, down to the ground at the full radius.
    edge = ~inside & (radius > TOL)
    order = np.argsort(radius[edge], kind="stable")
    heights = positions[edge][order][:, 1]
    if (np.diff(heights) > 1e-6).any():
        problem(FLOOR, "the edge has a step: its height must only fall towards the outside")
    profile = sorted({(round(float(r), 3), round(float(y), 3)) for r, y in zip(radius[edge], positions[edge][:, 1])})
    if profile != sorted((round(r, 3), round(y, 3)) for r, y in floor.EDGE_PROFILE):
        problem(FLOOR, f"the edge profile must be {floor.EDGE_PROFILE}, is {profile}")

    # Same seed, same mesh: the glb is what floor.py builds from the seed, vertex for vertex and
    # shade for shade, so it was not turned or mirrored.
    built, built_tone, slabs = floor.build(floor.SEED)
    _, _, built_uvs, built_faces = floor.bake(built, built_tone)
    same = (
        built.vertices.shape == positions.shape
        and np.abs(built.vertices - positions).max() <= 1e-4
        and np.abs(built_uvs - uvs).max() <= 1e-6
        and np.array_equal(built_faces, faces)
    )
    if not same:
        problem(FLOOR, "the glb is not the mesh floor.py builds from the seed (generate again)")
    # Front +Z: the shape is the same after a half turn, the shades of the slabs are not. So the
    # mesh has a front, and the comparison above proves that the glb has it on +Z.
    by_place = {tuple(np.round(p, 3)): t for p, t in zip(positions, tone)}
    turned = [by_place.get(tuple(np.round(p * np.array([-1.0, 1.0, -1.0]), 3))) for p in positions]
    if any(t is None for t in turned):
        problem(FLOOR, "the shape must be the same after a half turn (rings and rays)")
    elif np.abs(np.array(turned) - tone).max() < 1e-3:
        problem(FLOOR, "front +Z: the slab shades are the same after a half turn, the mesh has no front")

    if entry.get("slabs") != len(slabs):
        problem(FLOOR, f"slabs in parts.json {entry.get('slabs')} differ from floor.py {len(slabs)}")
    ring_radii = [floor.CENTRE_R] + [r for r, _, _, _ in floor.RINGS[:-1]]
    ring_counts = [floor.CENTRE_SEGMENTS] + [count for _, count, _, _ in floor.RINGS[:-1]]
    if entry.get("jointRings") != ring_radii or entry.get("jointWidth") != round(2 * floor.JOINT, 4):
        problem(FLOOR, f"jointRings and jointWidth must be {ring_radii} and {round(2 * floor.JOINT, 4)}")
    if entry.get("jointRingSegments") != ring_counts:
        problem(FLOOR, f"jointRingSegments must be {ring_counts}, is {entry.get('jointRingSegments')}")
    for old in ("stones", "rimTop"):
        if old in entry:
            problem(FLOOR, f"{old} belongs to the floor of round 0 (paving stones) and must be gone")

    if (entry.get("scaleMin"), entry.get("scaleMax")) != (0.74, 1.0):
        problem(FLOOR, "the floor's scale range must be 0.74-1.0 (zone 1 uses 0.74, #245)")
    boxes = entry.get("boxes", [])
    want = {
        "name": "Foot",
        "primaryPart": True,
        "size": list(FLOOR_SIZE),
        "position": [0.0, top_y / 2, 0.0],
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
