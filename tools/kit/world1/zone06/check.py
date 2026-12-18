"""Mesh check of set zone06 of the world1 kit (issue #146).

    python tools/kit/world1/zone06/check.py --out <folder written by zone06/generate.py>

Checks every template in tools/kit/world1/zone06/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the boxes and tags the
kit file will get. Exits with 1 and lists every problem if one fails. The checks every zone
shares are in ../shared/meshcheck.py; here are only the sizes of issue #146 (starting values,
plan F17 / D2), what single parts of this zone need, and the lift mast (decoration).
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

ZONE = 6
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 8.70  # D(6): the ball in zone 6 grows from 3.48 to 8.70 (issue #146)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #146)
# Issue #146, section Parts: part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "SkiPole": ("knock-over", 2.80, 400, None),
    "SnowHeap": ("knock-over", 2.00, 400, None),
    "SkisInSnow": ("fixed", 4.50, 400, None),
    "SnowCannon": ("fixed", 10.00, 1200, (1.0, 1.3)),
    "SnowGroomer": ("fixed", 7.50, 1200, (1.0, 1.3)),
}
# Decoration: one variant, no scale range, one colliding box without tag (issue #146, F7).
MAST = ("LiftMast", 20.00, 1200)
# Issue #146: the groomer is "about 2.6 C long at scale 1" (13 studs). How far "about" reaches
# is this set's choice.
GROOMER_LENGTH = (12.5, 13.5)
# Thin parts flicker far away on a phone (Look reviews of zones 7 to 10): the pole of a
# knock-over marker stays at least this thick.
POLE_MIN_THICKNESS = 0.40


def extent(points):
    return points.max(axis=0) - points.min(axis=0)


def check_part(entry, mesh, problem, where):
    part = entry.get("part")
    positions, bands, size = mesh["positions"], mesh["bands"], mesh["size"]
    if not isinstance(entry.get("look"), str) or not entry["look"]:
        problem(where, "parts.json needs a look (what tells this seed apart)")
    if part == "SkiPole":
        red = positions[bands == mk.RED]
        if len(red) == 0 or not extent(red)[0] > extent(red)[2]:
            problem(where, "the marker (disc or flag) must face +Z: red wider along X than along Z")
        # One ring of the shaft: the upper end of its lowest red band, below every marker.
        shaft = positions[(positions[:, 1] > 0.5) & (positions[:, 1] < 1.1) & (bands == mk.RED)]
        if len(shaft) == 0 or extent(shaft)[[0, 2]].min() < POLE_MIN_THICKNESS:
            problem(where, f"the pole must be at least {POLE_MIN_THICKNESS} thick")
    if part == "SnowHeap":
        if (bands != mk.SNOW).any():
            problem(where, "a snow heap is snow only")
        if not size[0] > size[2] > size[1]:
            problem(where, "the heap is a ridge along X, wider than deep and deeper than high")
    if part == "SkisInSnow":
        skis = positions[(bands == mk.RED) | (bands == mk.FIR)]
        binding = positions[bands == mk.ROCK]
        if len(skis) == 0 or len(binding) == 0:
            problem(where, "needs two skis (red or green) with bindings (steel)")
            return
        if not extent(skis)[0] > extent(skis)[2]:
            problem(where, "the skis must cross seen from the front: wider along X than along Z")
        if not binding[:, 2].mean() > skis[:, 2].mean():
            problem(where, "the bindings must sit on the front (+Z) of the skis")
    if part == "SnowCannon":
        # The barrel is tilted up and points to the front: its highest point is its mouth.
        top = positions[np.argmax(positions[:, 1])]
        mouth = entry.get("mouth") or [0, 0, 0]
        if not (top[2] > 0.5 and mouth[2] > 0.9):
            problem(where, "the barrel must point to the front (+Z) and up")
        if not ((bands == mk.RED).any() and (bands == mk.ROCK).any()):
            problem(where, "needs a barrel and a ring in red and grey")
    if part == "SnowGroomer":
        if not GROOMER_LENGTH[0] <= size[2] <= GROOMER_LENGTH[1]:
            problem(where, f"must be about 13 studs long (2.6 C), is {size[2]:.3f}")
        if not size[2] > size[0] > size[1]:
            problem(where, "the groomer is longest along Z, then wide, then high")
        blade, cab = entry.get("blade") or {}, entry.get("cab") or {}
        numbers = [blade.get("fromZ"), blade.get("toZ"), cab.get("fromZ"), cab.get("toZ")]
        if any(not isinstance(n, (int, float)) for n in numbers):
            problem(where, "parts.json needs blade and cab (fromZ, toZ)")
            return
        if abs(blade["toZ"] - positions[:, 2].max()) > TOL or not blade["fromZ"] >= cab["toZ"] - TOL:
            problem(where, "the blade must be the front (+Z) end, before the cab")
        if not (cab["fromZ"] + cab["toZ"]) / 2 > 0:
            problem(where, "the cab must sit in the front half")
        tracks = positions[(bands == mk.TRUNK) & (positions[:, 1] < 0.3 * entry["height"])]
        if len(tracks) == 0 or not extent(tracks)[2] > 0.6 * size[2]:
            problem(where, "needs two tracks (dark) along Z")
        names = [b.get("name") for b in entry.get("boxes", [])]
        if names != ["Foot", "Cab", "Blade"]:
            problem(where, f"boxes must be Foot (tracks and tiller), Cab and Blade, are {names}")


def check_mast(parts, out, palette, problem, rows):
    part, height, budget = MAST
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
        problem(where, "the lift mast gets no scale range")
    mesh = meshcheck.check_glb(problem, where, entry, out, budget, palette, mk)
    if mesh is None:
        return
    size = mesh["size"]
    if abs(size[1] - height) > TOL:
        problem(where, f"height must be {height}, is {size[1]:.4f}")
    # Front +Z: the cross arm runs along X (the rope would run along Z), the ladder is in front.
    upper = mesh["positions"][mesh["positions"][:, 1] > 0.8 * height]
    ladder = entry.get("ladder") or {}
    if not extent(upper)[0] > extent(upper)[2]:
        problem(where, "the cross arm must run along X")
    if not (isinstance(ladder.get("z"), (int, float)) and ladder["z"] > 0 and 0 < ladder["from"] < ladder["to"] < height):
        problem(where, "the ladder must be on the front (+Z), between the ground and the top")
    boxes = entry.get("boxes", [])
    if len(boxes) != 1 or not boxes[0].get("primaryPart"):
        problem(where, "needs exactly one box, the foot (PrimaryPart)")
    else:
        box = boxes[0]
        bsize, pos = np.array(box["size"]), np.array(box["position"])
        if box.get("tags") or box.get("attributes") or box.get("canCollide") is False:
            problem(where, "the box collides and carries no tag and no attribute (no size loss, F7)")
        if abs(pos[1] - bsize[1] / 2) > TOL or pos[1] + bsize[1] / 2 > height + TOL or (bsize <= 0).any():
            problem(where, "the box must stand on the ground, inside the height")
        if bsize[0] > 0.5 * size[0]:
            problem(where, "the box covers the mast, not the cross arm (no invisible wall)")
    rows.append((where, entry.get("seed"), mesh["triangles"], budget, [round(float(x), 3) for x in size], "none", len(boxes)))


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    obstacles = dict(parts)
    obstacles["templates"] = [e for e in parts.get("templates", []) if e.get("part") in SPEC]
    problems, rows = meshcheck.check_obstacle_set(obstacles, out, SPEC, ZONE, VARIANTS, check_part)

    def problem(where, text):
        problems.append(f"{where}: {text}")

    known = set(SPEC) | {MAST[0]}
    for entry in parts.get("templates", []):
        if entry.get("part") not in known:
            problem(entry.get("template", "?"), "part is not in issue #146")
    texture = out / parts["texture"]["file"]
    check_mast(parts, out, texture.read_bytes() if texture.is_file() else None, problem, rows)
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #146: a knock-over part is at most D(6) / 3 = 2.90 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    seeds = [e.get("seed") for e in parts.get("templates", [])]
    if len(seeds) != len(set(seeds)):
        problems.append("parts.json: every template needs its own seed")
    looks = {}
    for entry in parts.get("templates", []):
        looks.setdefault(entry.get("part"), []).append(entry.get("look"))
    for part, texts in looks.items():
        if len(texts) != len(set(texts)):
            problems.append(f"{part}: the seeds must differ in kind (same look twice: {texts[0]})")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
