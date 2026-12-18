"""Mesh check of set zone03 of the world1 kit (issue #145).

    python tools/kit/world1/zone03/check.py --out <folder written by zone03/generate.py>

Checks every template in tools/kit/world1/zone03/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the boxes and tags the
kit file will get. Exits with 1 and lists every problem if one fails. The checks every zone
shares are in ../shared/meshcheck.py; here are only the sizes of issue #145 (starting values,
plan F17 / D2), what each part of this zone needs, and the alpine hut (decoration).
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import meshcheck  # noqa: E402
import meshkit as mk  # noqa: E402
from meshcheck import TOL  # noqa: E402

ZONE = 3
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 5.88  # D(3): the ball in zone 3 grows from 2.35 to 5.88 (issue #145)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #145)
# Issue #145, section Parts: part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "FencePiece": ("fixed", 3.00, 400, None),
    "WoodPile": ("knock-over", 1.50, 400, None),
    "HayBale": ("knock-over", 1.20, 400, None),
    "HayBarn": ("fixed", 13.00, 1200, (1.0, 1.3)),
    "LargeWoodStack": ("fixed", 5.50, 1200, (1.0, 1.3)),
}
# Decoration: one variant, no scale range, 1-2 colliding boxes without tag (issue #145).
# "footprint about 28 x 22 studs": the mesh may differ by FOOTPRINT_TOL on x and z.
HUT = ("AlpineHut", 20.00, 3000, (28.0, 22.0))
FOOTPRINT_TOL = 1.5
# Issue #145: the fence is "about 3 x as wide as high".
FENCE_WIDTH = (2.5, 3.5)
# Share of the cut ends (wood band) that must look along Z: the logs show their ends to the front.
ENDS_ALONG_Z = {"WoodPile": 0.6, "LargeWoodStack": 0.9}


def band_faces(mesh, band):
    return mesh["bands"][mesh["faces"][:, 0]] == band


def has_band(mesh, band) -> bool:
    return bool((mesh["bands"] == band).any())


def ends_along_z(mesh) -> float:
    """Area share of the wood-band faces (cut ends of logs) whose normal points along Z."""
    tri = mesh["positions"][mesh["faces"]]
    normal = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    ends = band_faces(mesh, mk.WOOD)
    if not ends.any():
        return 0.0
    # mesh["area"] is the length of the same cross product, so the share is at most 1.
    return float(np.abs(normal[ends][:, 2]).sum() / mesh["area"][ends].sum())


def door_on_front(entry, mesh, problem, where):
    """Front +Z of a building: its door (wood band) lies on the +Z face of the foot box."""
    door = entry.get("door")
    if not door:
        problem(where, "parts.json needs the door (lo, hi) of the building")
        return
    lo, hi = np.array(door["lo"]), np.array(door["hi"])
    foot = entry["boxes"][0]
    front = foot["position"][2] + foot["size"][2] / 2
    if not (lo[2] > 0 and hi[2] >= front - TOL):
        problem(where, f"the door must be on the front (+Z): door z {lo[2]}..{hi[2]}, front wall at {front:.3f}")
    positions = mesh["positions"][mesh["bands"] == mk.WOOD]
    inside = ((positions >= lo - 0.3) & (positions <= hi + 0.3)).all(axis=1)
    if not inside.any():
        problem(where, "no door (wood) found on the mesh where parts.json says it is")


def check_part(entry, mesh, problem, where):
    part, size, height = entry.get("part"), mesh["size"], entry["height"]
    if part == "FencePiece":
        share = size[0] / height
        if not FENCE_WIDTH[0] <= share <= FENCE_WIDTH[1]:
            problem(where, f"the fence must be about 3 x as wide as high, is {share:.2f} x")
        foot = entry["boxes"][0]["size"]
        if len(entry["boxes"]) != 1 or not (size[0] > 4 * size[2] and foot[0] > 4 * foot[2]):
            problem(where, "the fence is flat and faces +Z: one flat box, wide along X and thin along Z")
        if not (has_band(mesh, mk.TRUNK) and has_band(mesh, mk.WOOD) and has_band(mesh, mk.SNOW)):
            problem(where, "needs posts (trunk), beams (wood) and snow")
    if part in ENDS_ALONG_Z:
        share = ends_along_z(mesh)
        if share < ENDS_ALONG_Z[part]:
            problem(where, f"the cut ends of the logs must look to the front (+Z), only {share:.2f} do")
        if not (has_band(mesh, mk.TRUNK) and has_band(mesh, mk.SNOW)):
            problem(where, "needs logs with bark (trunk) and a snow cap")
    if part == "HayBale":
        if not (has_band(mesh, mk.RED) and has_band(mesh, mk.SNOW)):
            problem(where, "needs twine (red) and a snow cap")
        hay = float(mesh["area"][band_faces(mesh, mk.WOOD)].sum() / mesh["area"].sum())
        if hay < 0.5:
            problem(where, f"only {hay:.2f} of the surface is hay (wood band), needs 0.5")
        foot = entry["boxes"][0]["size"]
        if not foot[0] > foot[2]:
            problem(where, f"the long side of the bale must look to the front (+Z), box is {foot}")
    if part == "HayBarn":
        door_on_front(entry, mesh, problem, where)
        if not (has_band(mesh, mk.ROCK) and has_band(mesh, mk.TRUNK) and has_band(mesh, mk.SNOW)):
            problem(where, "needs stone legs (rock), log walls (trunk) and snow on the roof")
        if len(entry["boxes"]) != 2:
            problem(where, f"needs two boxes (walls and roof), has {len(entry['boxes'])}")


def check_hut(parts, out, palette, problem, rows):
    part, height, budget, footprint = HUT
    entries = [e for e in parts["templates"] if e.get("part") == part]
    if len(entries) != 1:
        problem(part, f"needs 1 variant, has {len(entries)}")
        return
    entry = entries[0]
    where = entry.get("template", "?")
    if where != f"{part}_1" or entry.get("kind") != "decoration" or entry.get("zone") != ZONE:
        problem(where, f"must be {part}_1, kind decoration, zone {ZONE}")
    if entry.get("budget") != budget or entry.get("height") != height:
        problem(where, f"budget must be {budget} and height {height}")
    if entry.get("scaleMin") is not None or entry.get("scaleMax") is not None:
        problem(where, "the alpine hut gets no scale range")
    mesh = meshcheck.check_glb(problem, where, entry, out, budget, palette, mk)
    if mesh is None:
        return
    size = mesh["size"]
    if abs(size[1] - height) > TOL:
        problem(where, f"height must be {height}, is {size[1]:.4f}")
    if abs(size[0] - footprint[0]) > FOOTPRINT_TOL or abs(size[2] - footprint[1]) > FOOTPRINT_TOL:
        problem(where, f"must cover about {footprint[0]} x {footprint[1]} studs, covers {size[0]:.2f} x {size[2]:.2f}")
    # The ridge is the top (issue: "4 C to the ridge"): snow at the very top, the chimney below.
    top = mesh["positions"][:, 1] > height - 0.05
    if not (mesh["bands"][top] == mk.SNOW).all():
        problem(where, "the top of the hut must be the snow on the ridge")
    chimney = entry.get("chimneyTop")
    if not isinstance(chimney, (int, float)) or chimney > height - 0.3:
        problem(where, f"the chimney must end below the ridge, ends at {chimney}")
    for band, what in ((mk.ROCK, "stone"), (mk.TRUNK, "logs"), (mk.WOOD, "boards"), (mk.RED, "shutters"), (mk.SNOW, "snow")):
        if not has_band(mesh, band):
            problem(where, f"needs {what} ({mk.MATERIAL_NAMES[band]} band)")
    boxes = entry.get("boxes", [])
    if not 1 <= len(boxes) <= 2 or not boxes[0].get("primaryPart") or any(b.get("primaryPart") for b in boxes[1:]):
        problem(where, "needs 1 or 2 boxes, the first is the foot (PrimaryPart)")
        return
    door_on_front(entry, mesh, problem, where)
    for box in boxes:
        bwhere = f"{where}.{box.get('name')}"
        bsize, bpos = np.array(box["size"]), np.array(box["position"])
        if box.get("tags") or box.get("attributes") or box.get("canCollide") is False:
            problem(bwhere, "the box is colliding and carries no tag and no attribute (no size loss, F7)")
        if (bsize <= 0).any() or bpos[1] - bsize[1] / 2 < -TOL or bpos[1] + bsize[1] / 2 > height + TOL:
            problem(bwhere, "the box must stand between the ground and the top of the mesh")
        if (np.abs(bpos[[0, 2]]) + bsize[[0, 2]] / 2 > size[[0, 2]] / 2 + TOL).any():
            problem(bwhere, "the box must stay inside the outline of the mesh")
    foot = boxes[0]
    if abs(foot["position"][1] - foot["size"][1] / 2) > TOL:
        problem(where, "the foot's underside must be on the ground (y = 0)")
    rows.append((where, entry.get("seed"), mesh["triangles"], budget, [round(float(x), 3) for x in size], "none", len(boxes)))


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    obstacles = dict(parts)
    obstacles["templates"] = [e for e in parts.get("templates", []) if e.get("part") in SPEC]
    problems, rows = meshcheck.check_obstacle_set(obstacles, out, SPEC, ZONE, VARIANTS, check_part)

    def problem(where, text):
        problems.append(f"{where}: {text}")

    for entry in parts.get("templates", []):
        if entry.get("part") not in set(SPEC) | {HUT[0]}:
            problem(entry.get("template", "?"), "part is not in issue #145")
    texture = out / parts.get("texture", {}).get("file", "")
    check_hut(parts, out, texture.read_bytes() if texture.is_file() else None, problem, rows)
    if abs(parts.get("ballMaxD", 0) - BALL_MAX) > TOL:
        problems.append(f"parts.json: ballMaxD must be {BALL_MAX}")
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #145: a knock-over part is at most D(3) / 3 = 1.96 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    seeds = [e.get("seed") for e in parts.get("templates", [])]
    if len(seeds) != len(set(seeds)):
        problems.append("parts.json: every template needs its own seed")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
