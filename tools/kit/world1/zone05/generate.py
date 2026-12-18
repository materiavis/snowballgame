"""Generator of set zone05 of the world1 kit: the obstacles of zone 5, Felsgrat (issue #151).

    python tools/kit/world1/zone05/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png and tools/kit/world1/zone05/parts.json.
Every template comes from the fixed seed in PARTS: running it twice gives identical files. Sizes,
budgets, roles, tags and scale ranges are the ones of the issue (starting values of plan F17 / D2:
measured against the character C = 5 studs; the Look review sets the final ones). Only the shape
details (Spielraum) are chosen here. The shared code of the kit is in ../shared, the shape helpers
of this set in shapes.py.

Front +Z as in every set. The 180 degree turn of Roblox's mesh import is undone by the kit join
(tools/kit/world1/KitSets.luau), never here.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import meshkit as mk  # noqa: E402
import setkit as kit  # noqa: E402
import shapes as sh  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402

SET = "zone05"
ZONE = 5
D_ZONE = 7.76  # D(5), concept 7.3; the issue's gallery sizes are 40 % and 100 % of it
# A box as wide as the mesh would stick out at the corners (an invisible wall), so the contact
# boxes cover this share of the width of what they stand around.
BOX_SHARE = 0.85
# RockGroup (issue #151): "footprint about 1.25 x 1 x height": width x depth x height.
GROUP_FOOTPRINT = (1.25, 1.0)


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta); meta["solid"] lists the vertices each contact box
# stands around, in builder units (drifts and loose stones on the ground are no wall).
# ---------------------------------------------------------------------------


def rubble(rng, count, ring_x, ring_z, size, start, rings=3) -> mk.Mesh:
    """Loose broken stones on the ground around the origin."""
    mesh = mk.Mesh()
    for k in range(count):
        a = start + 2 * math.pi * k / count + 0.7 * (rng.random() - 0.5)
        s = size * (0.7 + 0.6 * rng.random())
        piece = sh.stone(rng, (s, 0.62 * s, 0.85 * s), sides=6 if rings == 3 else 5, rings=rings)
        reach = 0.85 + 0.3 * rng.random()
        piece = piece.transformed(mk.rot_y(rng.random() * 360.0), offset=(reach * ring_x * math.cos(a), 0.20 * s, reach * ring_z * math.sin(a)))
        mesh = mesh.add(sh.on_ground(piece))
    return mesh


def build_scree_pile(rng):
    """A pile of loose scree: many small broken stones heaped to a low cone, the largest at the
    foot, two that rolled away, a dusting of snow on the stones at the top."""
    radius = 1.50 + 0.15 * rng.random()
    core = sh.crag(rng, [(0.0, 0.86 * radius), (0.45, 0.62 * radius), (0.95, 0.30 * radius)], sides=6, tip=(0.0, 0.25, 0.0), column_jitter=0.10)
    heap = core
    # Rows of stones up the cone: (stones, share of the radius, height of their middle, size).
    rows = [(7, 0.80, 0.20, 0.78), (5, 0.50, 0.62, 0.66), (3, 0.24, 1.00, 0.58), (1, 0.0, 1.27, 0.50)]
    for count, share, y, size in rows:
        start = rng.random() * 2 * math.pi
        for k in range(count):
            a = start + 2 * math.pi * k / count + 0.5 * (rng.random() - 0.5)
            s = size * (0.8 + 0.4 * rng.random())
            piece = sh.stone(rng, (s, 0.62 * s, 0.82 * s))
            # Each stone lies on the slope: tipped outward, turned its own way.
            lie = sh.align_y([0.55 * math.cos(a) * (share > 0), 1.0, 0.55 * math.sin(a) * (share > 0)])
            reach = share * radius * (0.92 + 0.16 * rng.random())
            piece = piece.transformed(lie @ mk.rot_y(rng.random() * 360.0), offset=(reach * math.cos(a), y, reach * math.sin(a)))
            heap = heap.add(sh.on_ground(piece))
    strays = mk.Mesh()
    start = rng.random() * 2 * math.pi
    for k in range(2):
        a = start + (2.0 + 1.5 * rng.random()) * k
        s = 0.36 + 0.12 * rng.random()
        piece = sh.stone(rng, (s, 0.62 * s, 0.85 * s), sides=4)
        strays = strays.add(sh.on_ground(piece.transformed(mk.rot_y(rng.random() * 360.0), offset=(1.12 * radius * math.cos(a), 0.2 * s, 1.12 * radius * math.sin(a)))))
    heap = sh.snow_on_top(sh.facet(heap), 0.55, 0.80)
    return heap.add(sh.facet(strays)), {"solid": [heap.vertices.copy()]}


def build_rock_spike(rng):
    """A pointed rock spike (Felszacken): one sharp fang of broken rock leaning out of the
    ground, two shorter teeth at its foot, a few stones and a small drift."""
    side = 1.0 if rng.random() < 0.5 else -1.0
    r = 0.56 + 0.06 * rng.random()
    lean = (side * (0.10 + 0.08 * rng.random()), (rng.random() - 0.5) * 0.10)
    ledge = [(0.80 + 0.25 * rng.random(), 0.34, rng.random() * 2 * math.pi)]
    fang = sh.crag(
        rng,
        [(0.0, r), (0.45, 0.96 * r), (1.25, 0.74 * r), (1.90, 0.50 * r)],
        sides=6,
        squash=0.80,
        lean=lean,
        ledges=ledge,
        dip=0.10,
        tip=(side * 0.10, 0.60, 0.0),
    )
    fang = fang.transformed(mk.rot_y((rng.random() - 0.5) * 30.0))
    teeth = mk.Mesh()
    for k, (height, radius) in enumerate([(1.30 + 0.2 * rng.random(), 0.40), (0.80 + 0.15 * rng.random(), 0.34)]):
        out = -side if k == 0 else side
        tooth = sh.crag(
            rng,
            [(0.0, radius), (0.40 * height, 0.80 * radius), (0.72 * height, 0.42 * radius)],
            sides=5,
            squash=0.75,
            lean=(out * (0.20 + 0.12 * rng.random()), (rng.random() - 0.5) * 0.2),
            tip=(out * 0.06, 0.28 * height, 0.0),
        )
        z = (0.25 + 0.2 * rng.random()) * (1.0 if k == 0 else -1.0)
        teeth = teeth.add(tooth.transformed(mk.rot_y(rng.random() * 360.0), offset=(out * (0.50 + 0.1 * rng.random()), 0.0, z)))
    solid = sh.snow_on_top(sh.facet(fang.add(teeth)), 0.60, 0.55)
    stones = sh.facet(rubble(rng, 3, 0.95, 0.80, 0.34, rng.random() * 2 * math.pi, rings=2))
    drift = sh.snow_mound(rng, 1.00 + 0.08 * rng.random(), 0.82 + 0.08 * rng.random(), 0.16, 9, noise_amp=0.06)
    return solid.add(stones).add(drift), {"solid": [solid.vertices.copy()]}


def build_edelweiss_tuft(rng):
    """A tuft of edelweiss on a small rock: a rosette of leaves on a broken stone and three white
    star flowers with a warm middle, tipped outward so they show from every side."""
    w = 0.37 + 0.04 * rng.random()
    rock = sh.crag(rng, [(0.0, w), (0.09, 1.06 * w), (0.22, 0.80 * w)], sides=6, squash=0.84, top_dip=0.12, column_jitter=0.14)
    rock = rock.transformed(mk.rot_y(rng.random() * 360.0))
    a = rng.random() * 2 * math.pi
    pebble = sh.stone(rng, (0.26, 0.18, 0.22)).transformed(mk.rot_y(rng.random() * 360.0), offset=(1.05 * w * math.cos(a), 0.07, 0.90 * w * math.sin(a)))
    stones = sh.facet(rock.add(sh.on_ground(pebble)))
    leaves = sh.leaf_tuft(rng, 7, 0.26, 0.06, 1.1).transformed(offset=(0.0, 0.19, 0.0))
    flowers = mk.Mesh()
    start = rng.random() * 2 * math.pi
    for k in range(3):
        b = start + 2 * math.pi * k / 3 + 0.5 * (rng.random() - 0.5)
        out = 0.0 if k == 0 else 0.45 + 0.25 * rng.random()  # the tallest looks up, the others outward
        reach = 0.05 if k == 0 else 0.25 + 0.04 * rng.random()
        y = 0.40 if k == 0 else 0.30 + 0.05 * rng.random()
        flower = sh.edelweiss(rng, 0.21 + 0.03 * rng.random() - (0.0 if k == 0 else 0.02))
        tip = sh.align_y([out * math.cos(b), 1.0, out * math.sin(b)])
        flowers = flowers.add(flower.transformed(tip, offset=(reach * math.cos(b), y, reach * math.sin(b))))
    snow = sh.snow_mound(rng, 0.30, 0.24, 0.07, 7, noise_amp=0.05).transformed(offset=(-0.80 * w * math.cos(a), 0.0, -0.75 * w * math.sin(a)))
    solid = np.vstack([rock.vertices, flowers.vertices])
    return stones.add(leaves).add(flowers).add(snow), {"solid": [solid]}


def group_rock(rng, height, radius, sides, pointed):
    """One rock of the group: a broken block with dipping layers, a ledge on one side and either
    a sloping top face or a blunt point."""
    stations = [(0.0, radius), (0.14 * height, 1.05 * radius), (0.45 * height, 0.97 * radius), (0.80 * height, 0.80 * radius), (0.96 * height, 0.56 * radius)]
    ledges = [((0.50 + 0.14 * rng.random()) * height, 0.26, rng.random() * 2 * math.pi)]
    tip = ((rng.random() - 0.5) * 0.4 * radius, 0.16 * height, (rng.random() - 0.5) * 0.3 * radius) if pointed else None
    top_dip = 0.0 if pointed else 0.30 + 0.12 * rng.random()
    # Uneven corners: a broken block, not a column.
    return sh.crag(
        rng, stations, sides=sides, squash=0.80 + 0.10 * rng.random(), ledges=ledges, dip=0.10, top_dip=top_dip, tip=tip, column_jitter=0.24, angle_jitter=0.50
    )


def build_rock_group(rng):
    """Built in studs: three broken rocks standing close together, the tallest in the middle and
    one lower rock behind it on one side and in front of it on the other, so all three show from
    the front. Snow lies on their tops and ledges; loose stones and a drift at their feet."""
    height = PART_HEIGHT["RockGroup"]
    side = 1.0 if rng.random() < 0.5 else -1.0
    pointed = rng.random() < 0.5
    main = group_rock(rng, 5.4, 1.55 + 0.10 * rng.random(), 7, pointed)
    main = main.transformed(mk.rot_y(rng.random() * 360.0), offset=(side * 0.15, 0.0, -0.10))
    back = group_rock(rng, 3.3 + 0.9 * rng.random(), 1.30 + 0.10 * rng.random(), 6, not pointed)
    back = back.transformed(mk.rot_y(rng.random() * 360.0) @ mk.rot_z(side * (4.0 + 5.0 * rng.random())), offset=(-side * 2.15, 0.0, -1.45))
    front = group_rock(rng, 2.0 + 0.7 * rng.random(), 1.25 + 0.10 * rng.random(), 6, False)
    front = front.transformed(mk.rot_y(rng.random() * 360.0) @ mk.rot_z(-side * (3.0 + 5.0 * rng.random())), offset=(side * 2.20, 0.0, 1.50))
    rocks = [sh.on_ground(m) for m in (main, back, front)]
    # The three rocks together get the footprint of the issue; they are built close to it.
    rocks = sh.fit(rocks, (GROUP_FOOTPRINT[0] * height, height, GROUP_FOOTPRINT[1] * height))
    points = np.vstack([m.vertices for m in rocks])
    middle = (points.min(axis=0) + points.max(axis=0)) / 2
    rocks = [sh.snow_on_top(sh.facet(m), 0.60, 0.25 * height) for m in rocks]
    stones = sh.facet(rubble(rng, 5, 2.0, 1.5, 0.75, rng.random() * 2 * math.pi)).transformed(offset=(middle[0], 0.0, middle[2]))
    drift = sh.snow_mound(rng, 2.9, 2.2, 0.45, 16).transformed(offset=(middle[0], 0.0, middle[2]))
    mesh = rocks[0].add(rocks[1]).add(rocks[2]).add(stones).add(drift)
    return mesh, {"solid": [m.vertices.copy() for m in rocks]}


def build_rock_needle(rng):
    """Built in studs: a tall narrow rock needle. One monolith with ribs from foot to tip, stepped
    back at three ledges that each face another way, leaning a little; a lower spire and a stub
    grown to its foot, loose stones and a drift around it. Snow lies on the ledges only."""
    side = 1.0 if rng.random() < 0.5 else -1.0
    r = 1.28 + 0.10 * rng.random()
    turn = rng.random() * 2 * math.pi
    ledges = [
        (2.3 + 0.5 * rng.random(), 0.34, turn),
        (4.7 + 0.5 * rng.random(), 0.34, turn + 2.0 + 0.6 * rng.random()),
        (6.9 + 0.4 * rng.random(), 0.30, turn + 4.0 + 0.6 * rng.random()),
    ]
    lean = (side * (0.02 + 0.03 * rng.random()), (rng.random() - 0.5) * 0.04)
    needle = sh.crag(
        rng,
        [(0.0, r), (0.9, 1.04 * r), (3.4, 0.88 * r), (6.2, 0.72 * r), (8.3, 0.56 * r), (9.1, 0.42 * r)],
        sides=7,
        squash=0.80 + 0.08 * rng.random(),
        lean=lean,
        ledges=ledges,
        dip=0.12,
        tip=(side * 0.12, 0.90, 0.0),
    )
    spire_h = 5.0 + 0.9 * rng.random()
    spire = sh.crag(
        rng,
        [(0.0, 0.86), (0.2 * spire_h, 0.84), (0.55 * spire_h, 0.60), (0.86 * spire_h, 0.30)],
        sides=6,
        squash=0.80,
        lean=(-side * 0.05, 0.0),
        ledges=[(0.42 * spire_h, 0.30, rng.random() * 2 * math.pi)],
        dip=0.12,
        tip=(-side * 0.08, 0.14 * spire_h, 0.0),
    ).transformed(mk.rot_y(rng.random() * 360.0), offset=(-side * (0.95 + 0.1 * rng.random()), 0.0, 0.30 * (rng.random() - 0.5)))
    stub_h = 2.3 + 0.6 * rng.random()
    stub = sh.crag(
        rng,
        [(0.0, 0.74), (0.3 * stub_h, 0.70), (0.80 * stub_h, 0.36)],
        sides=5,
        squash=0.85,
        lean=(side * 0.10, 0.06),
        tip=(side * 0.06, 0.20 * stub_h, 0.0),
    ).transformed(mk.rot_y(rng.random() * 360.0), offset=(side * 0.80, 0.0, 0.62))
    solid = sh.snow_on_top(sh.facet(needle.add(spire).add(stub)), 0.60, 1.2)
    stones = sh.facet(rubble(rng, 4, 1.9, 1.6, 0.80, rng.random() * 2 * math.pi))
    drift = sh.snow_mound(rng, 2.10 + 0.1 * rng.random(), 1.80 + 0.1 * rng.random(), 0.45, 14)
    return solid.add(stones).add(drift), {"solid": [solid.vertices.copy()]}


# ---------------------------------------------------------------------------
# Templates (issue #151, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("ScreePile", "knock-over obstacle (pile of loose scree)", KNOCK, 1.50, 400, None, build_scree_pile, [15101, 15102]),
    ("RockSpike", "knock-over obstacle (pointed rock spike)", KNOCK, 2.50, 400, None, build_rock_spike, [15111, 15112]),
    ("EdelweissTuft", "knock-over obstacle (tuft of edelweiss on a small rock)", KNOCK, 0.50, 400, None, build_edelweiss_tuft, [15121, 15122]),
    ("RockGroup", "obstacle, fixed (several rocks in one Model)", FIXED, 5.50, 1200, (1.0, 1.3), build_rock_group, [15131, 15135]),
    ("RockNeedle", "obstacle, fixed (tall narrow rock needle)", FIXED, 10.00, 1200, (1.0, 1.3), build_rock_needle, [15141, 15143]),
]
PART_HEIGHT = {part: height for part, _, _, height, _, _, _, _ in PARTS}
GROUP_BOXES = ("Foot", "Back", "Front")  # RockGroup: one box per rock, the tallest is the foot
NEEDLE_BANDS = (("Foot", 0.0, 0.30), ("Middle", 0.30, 0.62), ("Top", 0.62, 1.0))


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes with the Obstacle tag. The first is the foot (PrimaryPart)."""
    solids = []
    for points in meta["solid"]:
        points = mapping(points)
        points[:, 1] = np.clip(points[:, 1], 0.0, height)
        solids.append(points)
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #151, F14 / D2).
        return [kit.band_box(solids[0], "Foot", 0.0, height, True, BOX_SHARE, attributes={"KnockOverSize": height})]
    if part == "RockGroup":
        # One box per rock, from the ground to its top.
        return [kit.band_box(points, name, 0.0, float(points[:, 1].max()), i == 0, BOX_SHARE) for i, (name, points) in enumerate(zip(GROUP_BOXES, solids))]
    return [kit.band_box(solids[0], name, lo * height, hi * height, i == 0, BOX_SHARE) for i, (name, lo, hi) in enumerate(NEEDLE_BANDS)]


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = kit.build_zone_templates(out, ZONE, PARTS, contact_boxes)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [151],
        "units": kit.UNITS,
        "zone": ZONE,
        "character": kit.CHARACTER,
        "ballMaxD": D_ZONE,
        "texture": kit.texture_entry(kit.PALETTE_FILE, (mk.TEX_W, mk.TEX_H), png, mk.MATERIAL_NAMES),
        "templates": templates,
    }
    kit.write_parts(parts_path, parts, out)


if __name__ == "__main__":
    main()
