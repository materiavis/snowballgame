"""Mesh check of set zone04 of the world1 kit (issue #150).

    python tools/kit/world1/zone04/check.py --out <folder written by zone04/generate.py>

Checks every template in tools/kit/world1/zone04/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the contact boxes the kit
file will get (tags, KnockOverSize, scale range). Exits with 1 and lists every problem if one
fails. The checks every zone shares are in ../shared/meshcheck.py; here are only the sizes of
issue #150 (starting values, plan F17 / D2) and what single parts of this zone need.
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

ZONE = 4
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 6.82  # D(4): the ball in zone 4 grows from 2.73 to 6.82 (issue #150)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #150)
# Issue #150, section Parts: part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "ReedTuft": ("knock-over", 2.00, 400, None),
    "IceChunk": ("knock-over", 1.00, 400, None),
    "ShoreStones": ("knock-over", 1.25, 400, None),
    "Larch": ("fixed", 7.69, 1200, (1.0, 1.3)),
    "IceFloe": ("fixed", 6.00, 1200, (1.0, 1.3)),
}
# The issue gives shapes in words only. These numbers are this set's reading of them, so a later
# change of a builder cannot leave the words behind without the check saying so.
LARCH_NARROW = 0.45  # "narrow and tall": at most this share of the height wide
LARCH_BARE_TRUNK = 0.20  # "sparse branches": no bough below this share of the height
FLOE_PLATE = 0.20  # "ice floe standing upright": a plate, at most this share of the height thick
FLOE_LYING = 1.0  # a plate lying at the foot has no box: it stays this low (studs), like a drift
# Share of the surface in one palette band, so a part reads as what it is.
MAIN_BAND = {"IceChunk": (mk.SNOW, 0.85), "ShoreStones": (mk.ROCK, 0.45), "IceFloe": (mk.SNOW, 0.90)}


def surface_share(mesh, band):
    faces = mesh["bands"][mesh["faces"][:, 0]]
    return float(mesh["area"][faces == band].sum() / mesh["area"].sum())


def check_part(entry, mesh, problem, where):
    part = entry.get("part")
    size, positions, bands = mesh["size"], mesh["positions"], mesh["bands"]
    height = entry["height"]
    present = set(int(b) for b in np.unique(bands))
    boxes = entry.get("boxes", [])
    # No box reaches out of the mesh: a box in thin air is an invisible wall.
    for box in boxes:
        reach = np.abs(np.array(box["position"])) + np.array(box["size"]) / 2
        if reach[0] > size[0] / 2 + TOL or reach[2] > size[2] / 2 + TOL:
            problem(f"{where}.{box['name']}", "box reaches out of the mesh")
    if part in MAIN_BAND:
        band, least = MAIN_BAND[part]
        share = surface_share(mesh, band)
        if share < least - 1e-9:
            problem(where, f"only {share:.2f} of the surface is {mk.MATERIAL_NAMES[band]}, needs {least}")
    if part == "ReedTuft":
        # Dry reed (wood), brown seed heads (trunk) high up, frost and snow.
        if not {mk.WOOD, mk.TRUNK, mk.SNOW} <= present:
            problem(where, "needs reed (wood), seed heads (trunk) and frost (snow)")
        elif positions[bands == mk.TRUNK][:, 1].min() < 0.4 * height:
            problem(where, "the seed heads must sit in the upper part of the stalks")
        if boxes and max(boxes[0]["size"][0], boxes[0]["size"][2]) > height:
            problem(where, f"the box must stay around the tuft, is {boxes[0]['size']}")
    if part == "ShoreStones":
        snow = positions[bands == mk.SNOW]
        if len(snow) == 0 or snow[:, 1].max() < height - TOL:
            problem(where, "needs snow, and the snow cap must be the top of the pile")
    if part == "Larch":
        check_larch(entry, mesh, problem, where)
    if part == "IceFloe":
        check_ice_floe(entry, mesh, problem, where)


def check_larch(entry, mesh, problem, where):
    size, positions, bands = mesh["size"], mesh["positions"], mesh["bands"]
    height = entry["height"]
    if max(size[0], size[2]) > LARCH_NARROW * height:
        problem(where, f"must be narrow: at most {LARCH_NARROW} x the height wide, is {max(size[0], size[2]) / height:.2f} x")
    trunk, boughs = entry.get("trunk"), entry.get("boughs")
    if not isinstance(trunk, dict) or not isinstance(boughs, dict):
        problem(where, "parts.json needs the trunk (position, width) and the boughs (count, from)")
        return
    if boughs["from"] < LARCH_BARE_TRUNK * height:
        problem(where, f"the trunk must be bare below {LARCH_BARE_TRUNK} x the height, the lowest bough hangs down to {boughs['from']}")
    # Measured on the mesh: only trunk and snow (the drift) below the lowest bough.
    low = bands[positions[:, 1] < boughs["from"] - 0.05]
    if not set(int(b) for b in np.unique(low)) <= {mk.TRUNK, mk.SNOW}:
        problem(where, "something other than trunk and snow lies below the lowest bough")
    if (bands == mk.TRUNK).sum() == 0 or positions[bands == mk.TRUNK][:, 1].max() < 0.8 * height:
        problem(where, "the trunk must show up to the top of the tree")
    names = [box["name"] for box in entry.get("boxes", [])]
    if names != ["Foot", "Middle", "Top"]:
        problem(where, f"needs the boxes Foot, Middle and Top, has {names}")
        return
    foot = entry["boxes"][0]
    # The foot is the bare trunk: as wide as the trunk at most, standing where the trunk stands,
    # and ending where the boughs begin.
    if max(foot["size"][0], foot["size"][2]) > trunk["width"] + TOL:
        problem(where, f"the Foot box must be the bare trunk ({trunk['width']} wide), is {foot['size']}")
    if abs(foot["position"][0] - trunk["position"][0]) > 0.05 or abs(foot["position"][2] - trunk["position"][1]) > 0.05:
        problem(where, "the Foot box must stand where the trunk stands")
    if abs(foot["size"][1] - boughs["from"]) > 0.01:
        problem(where, f"the Foot box must end at the lowest bough ({boughs['from']}), is {foot['size'][1]} high")


def check_ice_floe(entry, mesh, problem, where):
    size = mesh["size"]
    height = entry["height"]
    foot = entry["boxes"][0]["size"]
    # Front +Z: the wide side of the floe looks to the front. Measured on the mesh and on the
    # foot box, which covers the ice only (a wide drift must not hide a deep floe).
    if not (size[0] >= size[2] and foot[0] >= foot[2]):
        problem(where, f"the wide side must look to the front (+Z): mesh {size.round(2)}, foot box {foot}")
    plate = entry.get("plate")
    if not isinstance(plate, dict) or not isinstance(plate.get("thickness"), (int, float)):
        problem(where, "parts.json needs the plate (thickness)")
    elif plate["thickness"] > FLOE_PLATE * height:
        problem(where, f"must be a plate standing on its edge: at most {FLOE_PLATE} x the height thick, is {plate['thickness']}")
    # A plate that leans on the main one has its own box (Side); one that lies at the foot has none.
    names = [box["name"] for box in entry.get("boxes", [])]
    leans = isinstance(plate, dict) and plate.get("second") == "leans on the main plate"
    want = ["Foot", "Top", "Side"] if leans else ["Foot", "Middle", "Top"]
    if not leans and isinstance(plate, dict) and not plate.get("lyingHeight", FLOE_LYING + 1) <= FLOE_LYING:
        problem(where, f"a plate without a box must lie at most {FLOE_LYING} high, is {plate.get('lyingHeight')}")
    if names != want:
        problem(where, f"needs the boxes {want}, has {names}")
        return
    top = entry["boxes"][names.index("Top")]
    if abs(top["position"][1] + top["size"][1] / 2 - height) > TOL:
        problem(where, "the Top box must reach the top of the floe")


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    problems, rows = meshcheck.check_obstacle_set(parts, out, SPEC, ZONE, VARIANTS, check_part)
    if abs(parts.get("ballMaxD", 0) - BALL_MAX) > TOL:
        problems.append(f"parts.json: ballMaxD must be {BALL_MAX}")
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #150: a knock-over part is at most D(4) / 3 = 2.27 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
