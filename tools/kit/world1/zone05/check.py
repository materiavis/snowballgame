"""Mesh check of set zone05 of the world1 kit (issue #151).

    python tools/kit/world1/zone05/check.py --out <folder written by zone05/generate.py>

Checks every template in tools/kit/world1/zone05/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the contact boxes the kit
file will get (tags, KnockOverSize, scale range). Exits with 1 and lists every problem if one
fails. The checks every zone shares are in ../shared/meshcheck.py; here are only the sizes of
issue #151 (starting values, plan F17 / D2) and what single parts of this zone need.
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

ZONE = 5
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 7.76  # D(5): the ball in zone 5 grows from 3.10 to 7.76 (issue #151)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #151)
# Issue #151, section Parts: part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "ScreePile": ("knock-over", 1.50, 400, None),
    "RockSpike": ("knock-over", 2.50, 400, None),
    "EdelweissTuft": ("knock-over", 0.50, 400, None),
    "RockGroup": ("fixed", 5.50, 1200, (1.0, 1.3)),
    "RockNeedle": ("fixed", 10.00, 1200, (1.0, 1.3)),
}
# Issue #151: RockGroup "footprint about 1.25 x 1 x height" (width, depth); "about" = this
# tolerance, in shares of the height.
GROUP_FOOTPRINT = (1.25, 1.0, 0.10)
GROUP_BOXES = ["Foot", "Back", "Front"]
NEEDLE_BOXES = ["Foot", "Middle", "Top"]
# The issue gives no widths for the other parts. These limits only keep each part what its name
# says (shares of the height): a pile is low and wide, a spike and a needle end in a point, a
# needle is narrow.
PILE_MIN_WIDTH = 1.8
SPIKE_TIP = (0.85, 0.30)  # above 0.85 of the height the spike is at most 0.30 x height wide
NEEDLE_MAX_WIDTH = 0.45  # the needle's foot box
NEEDLE_TIP = (0.90, 0.12)
# Share of the surface in the rock band, so a part reads as rock and not as a snow heap.
ROCK_SHARE = {"ScreePile": 0.70, "RockSpike": 0.45, "RockGroup": 0.45, "RockNeedle": 0.55}


def surface_share(mesh, band):
    faces = mesh["bands"][mesh["faces"][:, 0]]
    return float(mesh["area"][faces == band].sum() / mesh["area"].sum())


def width_above(positions, y):
    top = positions[positions[:, 1] >= y]
    return float(max(top[:, 0].max() - top[:, 0].min(), top[:, 2].max() - top[:, 2].min()))


def check_part(entry, mesh, problem, where):
    part = entry.get("part")
    size, positions, bands = mesh["size"], mesh["positions"], mesh["bands"]
    height = entry["height"]
    boxes = entry.get("boxes", [])
    if part in ROCK_SHARE:
        share = surface_share(mesh, mk.ROCK)
        if share < ROCK_SHARE[part]:
            problem(where, f"only {share:.2f} of the surface is rock, needs {ROCK_SHARE[part]}")
        if not (bands == mk.SNOW).any():
            problem(where, "needs some snow on it")
    if part == "ScreePile":
        if min(size[0], size[2]) < PILE_MIN_WIDTH * height:
            problem(where, f"a pile is low and wide: at least {PILE_MIN_WIDTH} x its height each way, is {size.round(3)}")
    if part == "RockSpike":
        share, limit = SPIKE_TIP
        if width_above(positions, share * height) > limit * height:
            problem(where, f"must end in a point: {width_above(positions, share * height):.3f} wide above {share} of the height")
    if part == "EdelweissTuft":
        present = set(int(b) for b in np.unique(bands))
        if not {mk.ROCK, mk.FIR, mk.SNOW, mk.WOOD} <= present:
            problem(where, "needs a rock, leaves (fir), white flowers (snow) and their middles (wood)")
        else:
            # The flowers are the top of the tuft, and each white star has its middle.
            if positions[bands == mk.WOOD][:, 1].max() < 0.8 * height:
                problem(where, "the flowers must be the top of the tuft")
            if surface_share(mesh, mk.SNOW) < 0.15:
                problem(where, "the white flowers must show: at least 0.15 of the surface")
    if part == "RockGroup":
        check_rock_group(entry, mesh, problem, where)
    if part == "RockNeedle":
        check_rock_needle(entry, mesh, problem, where)
    if part in ("RockGroup", "RockNeedle") and [b.get("name") for b in boxes] != (GROUP_BOXES if part == "RockGroup" else NEEDLE_BOXES):
        problem(where, f"boxes are {[b.get('name') for b in boxes]}")


def check_rock_group(entry, mesh, problem, where):
    size, height = mesh["size"], entry["height"]
    wide, deep, tolerance = GROUP_FOOTPRINT
    for axis, want, name in ((0, wide, "wide"), (2, deep, "deep")):
        if abs(size[axis] / height - want) > tolerance:
            problem(where, f"footprint must be about {want} x the height {name}, is {size[axis] / height:.2f} x")
    boxes = entry.get("boxes", [])
    if len(boxes) != 3:
        problem(where, f"several rocks: one box per rock, 3 boxes, has {len(boxes)}")
        return
    tops = [b["position"][1] + b["size"][1] / 2 for b in boxes]
    if abs(tops[0] - height) > TOL or max(tops[1:]) >= tops[0]:
        problem(where, f"the foot must be the tallest rock and as high as the part, tops are {tops}")
    for box in boxes:
        if abs(box["position"][1] - box["size"][1] / 2) > TOL:
            problem(where, f"box {box['name']} must stand on the ground: every rock does")
    # Front +Z: the tallest rock stands in the middle, one lower rock behind it and one in front,
    # on different sides, so all three show from the front.
    foot, back, front = boxes
    if abs(foot["position"][0]) > 0.15 * size[0] or abs(foot["position"][2]) > 0.15 * size[2]:
        problem(where, f"the foot must stand near the middle of the footprint, is at {foot['position']}")
    if not back["position"][2] < foot["position"][2] < front["position"][2]:
        problem(where, "one rock must stand behind the foot and one in front of it (front +Z)")
    if back["position"][0] * front["position"][0] >= 0:
        problem(where, "the two lower rocks must stand on different sides of the foot")


def check_rock_needle(entry, mesh, problem, where):
    positions, height = mesh["positions"], entry["height"]
    boxes = entry.get("boxes", [])
    if len(boxes) != 3:
        problem(where, f"needs the boxes Foot, Middle and Top, has {len(boxes)}")
        return
    widths = [max(b["size"][0], b["size"][2]) for b in boxes]
    if widths[0] > NEEDLE_MAX_WIDTH * height:
        problem(where, f"a needle is narrow: the foot box is {widths[0]:.2f} wide, at most {NEEDLE_MAX_WIDTH} x the height")
    if not widths[0] > widths[1] > widths[2]:
        problem(where, f"the boxes must get narrower towards the top, widths are {widths}")
    for lower, upper in zip(boxes, boxes[1:]):
        if abs((lower["position"][1] + lower["size"][1] / 2) - (upper["position"][1] - upper["size"][1] / 2)) > TOL:
            problem(where, f"box {upper['name']} must sit on box {lower['name']}")
    if abs(boxes[2]["position"][1] + boxes[2]["size"][1] / 2 - height) > TOL:
        problem(where, "the Top box must reach the tip")
    share, limit = NEEDLE_TIP
    if width_above(positions, share * height) > limit * height:
        problem(where, f"must end in a point: {width_above(positions, share * height):.3f} wide above {share} of the height")


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    problems, rows = meshcheck.check_obstacle_set(parts, out, SPEC, ZONE, VARIANTS, check_part)
    if abs(parts.get("ballMaxD", 0) - BALL_MAX) > TOL:
        problems.append(f"parts.json: ballMaxD must be {BALL_MAX}")
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #151: a knock-over part is at most D(5) / 3 = 2.59 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
