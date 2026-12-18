"""Generator of set zone04 of the world1 kit: the obstacles of zone 4, Bergsee (issue #150).

    python tools/kit/world1/zone04/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png and tools/kit/world1/zone04/parts.json.
Every template comes from the fixed seed in PARTS: running it twice gives identical files. Sizes,
budgets, roles, tags and scale ranges are the ones of the issue (starting values of plan F17 / D2:
measured against the character C = 5 studs, the Look review sets the final ones). Only the shape
details (Spielraum) are chosen here. The shared code of the kit is in ../shared, the shape helpers
of this set in shapes.py.

Colours: the shared palette has snow, fir, trunk, rock, wood and red, and no band for ice, reed
or the gold of a larch. This set stays inside it: ice is the snow band, built from flat plates
and faceted (hard edges; snow is round and smooth), as in zone 8; reed is the wood band with
seed heads in the trunk band; the needles of the larch are NEEDLES below.

The ice surface of the lake and its edge are ground (plan 4.2, blocked by F1) and no part of
this set: no template has a plate of lake ice under it.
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
import shapes  # noqa: E402
from meshkit import FIR, ROCK, SNOW, TRUNK, WOOD  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402

SET = "zone04"
ZONE = 4
D_ZONE = 6.82  # D(4), concept 7.3; the issue's gallery sizes are 40 % and 100 % of it
ICE = SNOW  # no ice band in the shared palette: ice is the snow band, faceted
REED = WOOD  # no reed band: dry reed is the wood band
# The needles of the larch. The palette has no larch gold, so they are the fir band, the one
# green for needles the shared palette has. The larch is told apart from the firs of zones 1 and 2 by
# its shape (narrow, single boughs, bare trunk). One constant, so the Look review can switch it,
# for example to WOOD (golden brown, shown on gallery sheet 07; open question in the PR).
NEEDLES = FIR
# A contact box as wide as the mesh would stick out at the corners (an invisible wall), so the
# boxes cover this share of the width of the solid part. The reed fans out at the top: its one
# box is narrower. The ice floe is a flat plate: its boxes may reach further out.
BOX_SHARE = {"ReedTuft": 0.70, "IceChunk": 0.85, "ShoreStones": 0.85, "Larch": 0.85, "IceFloe": 0.92}

# Sizes besides the height, in studs. The issue gives heights only: these are shape details of
# this set (listed in the PR for the Look review).
LARCH_HEIGHT = 7.69
LARCH_TRUNK = 0.34  # trunk radius at the ground
LARCH_BOUGH = (1.70, 0.60)  # bough length at the lowest and the highest whorl
FLOE_THICKNESS = 0.85  # the main plate of the ice floe
REED_STALK = 0.08  # stalk radius: chunky, because thin parts can flicker on phones


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta). meta["solid"] is the part the contact boxes cover
# (no drifts, chips or grit). A fixed part also names its boxes: meta["boxes"] holds
# (name, piece of the mesh, from height, to height) in the builder's units, the foot first.
# ---------------------------------------------------------------------------


def build_reed_tuft(rng):
    """A frozen reed tuft: flat leaves fanning out of a small snow drift, with frost on their
    tips, and two or three stalks with brown seed heads (cattails) that carry a snow cap."""
    solid = mk.Mesh()
    start = rng.random() * 2 * math.pi
    leaves = 5 + int(rng.integers(0, 2))
    for k in range(leaves):
        a = start + 2 * math.pi * (k + 0.4 * (rng.random() - 0.5)) / leaves
        length = 1.30 + 0.50 * rng.random()
        leaf = shapes.blade(length, 0.30 + 0.06 * rng.random(), 0.13, 0.22 + 0.26 * rng.random(), REED, SNOW, 0.62 + 0.10 * rng.random())
        # The blade bows to +Z: tip it outwards and turn +Z to the angle a.
        turn = mk.rot_y(90.0 - math.degrees(a)) @ mk.rot_x(9.0 + 15.0 * rng.random())
        solid = solid.add(shapes.on_ground(leaf.transformed(turn, offset=(0.17 * math.cos(a), -0.05, 0.15 * math.sin(a)))))
    stalks = 2 + int(rng.integers(0, 2))
    for k in range(stalks):
        a = start + 1.0 + 2 * math.pi * (k + 0.5 * (rng.random() - 0.5)) / stalks
        lean = math.radians(0.0 if k == 0 else 5.0 + 9.0 * rng.random())
        length = 2.05 if k == 0 else 1.65 + 0.30 * rng.random()  # the first stalk is the top of the tuft
        direction = np.array([math.cos(a) * math.sin(lean), math.cos(lean), math.sin(a) * math.sin(lean)])
        base = np.array([0.07 * math.cos(a), -0.05, 0.07 * math.sin(a)])
        solid = solid.add(shapes.on_ground(shapes.beam(base, base + direction * length, REED_STALK, 0.6 * REED_STALK, 4, REED, phase=rng.random())))
        head_length = 0.46 + 0.10 * rng.random()
        head_at = length - head_length - (0.14 + 0.10 * rng.random())  # the stalk's tip shows above the head
        head = shapes.cattail_head(0.17, head_length, 5, TRUNK, phase=rng.random())
        solid = solid.add(head.transformed(shapes.align_y(direction), offset=base + direction * head_at))
    drift = shapes.snow_mound(rng, 0.68 + 0.10 * rng.random(), 0.60 + 0.10 * rng.random(), 0.24, 8, noise_amp=0.07)
    return solid.add(drift), {"solid": solid}


def ice_piece(rng, width, height, thickness, corners, *, peak=0.0, relief=0.0, layers=0, bevel=0.14) -> mk.Mesh:
    """A broken piece of lake ice standing in the XY plane around the origin, its faces to +Z
    and -Z. `layers` freezes a smaller, thinner plate onto its front (1) or onto both faces (2):
    stepped edges, as where floes were pushed over each other and froze together."""
    outline = shapes.shard_outline(rng, width, height, corners, peak=peak)
    piece = shapes.plate(rng, outline, thickness, ICE, relief=relief, bevel=bevel * thickness, inner=0.55)
    centre = outline.mean(axis=0)
    for sign in (1.0, -1.0)[:layers]:
        shift = (rng.random(2) - 0.5) * np.array([0.10 * width, 0.08 * height])
        upper = centre + (outline - centre) * (0.70 + 0.10 * rng.random()) + shift
        thin = 0.45 * thickness
        top = shapes.plate(rng, upper, thin, ICE, relief=relief, bevel=bevel * thin, inner=0.5)
        piece = piece.add(top.transformed(offset=(0.0, 0.0, sign * (thickness / 2 + thin / 2 - 0.04))))
    return piece


def ice_chips(rng, count, ring_x, ring_z, size, start) -> mk.Mesh:
    """Small broken bits of ice lying on the ground around the origin."""
    chips = mk.Mesh()
    for k in range(count):
        a = start + 2 * math.pi * k / count + 0.7 * (rng.random() - 0.5)
        s = size * (0.75 + 0.5 * rng.random())
        chip = shapes.plate(rng, shapes.shard_outline(rng, s, 0.8 * s, 5), 0.42 * s, ICE)
        turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_x(-90.0 + 34.0 * (rng.random() - 0.5))
        chips = chips.add(shapes.on_ground(chip.transformed(turn, offset=(ring_x * math.cos(a), 0.16 * s, ring_z * math.sin(a)))))
    return chips


def build_ice_chunk(rng):
    """A broken ice chunk: a thick, sharp-edged piece of lake ice with a second layer frozen onto
    it, tipped up steeply and resting on a smaller piece, with chips and two shore pebbles around
    it on a little snow. The dark pebbles set the white ice off against the snow it lies on."""
    yaw = rng.random() * 360.0
    main = ice_piece(rng, 1.30 + 0.15 * rng.random(), 1.10 + 0.12 * rng.random(), 0.46 + 0.06 * rng.random(), 5 + int(rng.integers(0, 2)), peak=0.20, relief=0.09, layers=1, bevel=0.07)
    # rot_x(-90) lays the plate down with its front face up; rot_z tips one edge up.
    tip = 46.0 + 12.0 * rng.random()
    main = shapes.sunk(main.transformed(mk.rot_y(yaw) @ mk.rot_z(tip) @ mk.rot_x(-90.0)), 0.08)
    a = math.radians(yaw)  # the high side of the main piece: there it rests on the smaller one
    rest = ice_piece(rng, 0.95 + 0.15 * rng.random(), 0.80 + 0.10 * rng.random(), 0.34, 5, relief=0.05, bevel=0.07)
    turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_z(-(10.0 + 12.0 * rng.random())) @ mk.rot_x(-90.0)
    rest = shapes.sunk(rest.transformed(turn, offset=(0.62 * math.cos(a), 0.0, -0.62 * math.sin(a))), 0.05)
    solid = shapes.facet(main.add(rest))
    chips = shapes.facet(ice_chips(rng, 3, 0.95, 0.85, 0.34, a + 1.6))
    pebbles = mk.Mesh()
    for k in range(2):
        b = a + 2.6 + 1.5 * k + 0.5 * rng.random()
        s = 0.34 + 0.12 * rng.random()
        pebble = shapes.round_stone(rng, (s, 0.6 * s, 0.8 * s), 6, ROCK)
        pebbles = pebbles.add(shapes.on_ground(pebble.transformed(mk.rot_y(rng.random() * 360.0), offset=(0.80 * math.cos(b), -0.02, 0.72 * math.sin(b)))))
    drift = shapes.snow_mound(rng, 0.80 + 0.1 * rng.random(), 0.70 + 0.1 * rng.random(), 0.14, 8, noise_amp=0.07)
    return solid.add(chips).add(pebbles).add(drift), {"solid": solid}


def build_shore_stones(rng):
    """A small pile of shore stones: flat, water-rounded stones heaped up, three at the bottom,
    two on them and one on top, with snow caps on the upper ones and a little drift beside it."""
    start = rng.random() * 2 * math.pi
    solid = mk.Mesh()

    def stone(size, at, tilt, snow_from=None, segments=7):
        rock = shapes.round_stone(rng, size, segments, ROCK, snow_from=snow_from)
        turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_z(tilt * (rng.random() - 0.5) * 2.0)
        return shapes.on_ground(rock.transformed(turn, offset=at))

    for k in range(3):
        a = start + 2 * math.pi * k / 3 + 0.3 * (rng.random() - 0.5)
        size = (0.98 + 0.20 * rng.random(), 0.50 + 0.10 * rng.random(), 0.78 + 0.14 * rng.random())
        solid = solid.add(stone(size, (0.46 * math.cos(a), -0.04, 0.42 * math.sin(a)), 7.0))
    for k in range(2):
        a = start + math.pi / 3 + math.pi * k + 0.4 * (rng.random() - 0.5)
        size = (0.80 + 0.14 * rng.random(), 0.44 + 0.08 * rng.random(), 0.64 + 0.12 * rng.random())
        solid = solid.add(stone(size, (0.24 * math.cos(a), 0.36, 0.22 * math.sin(a)), 14.0, snow_from=0.60 + 0.08 * rng.random()))
    top = (0.62 + 0.10 * rng.random(), 0.40 + 0.05 * rng.random(), 0.52 + 0.08 * rng.random())
    solid = solid.add(stone(top, ((rng.random() - 0.5) * 0.12, 0.72, (rng.random() - 0.5) * 0.12), 9.0, snow_from=0.50))
    a = start + rng.random() * 2 * math.pi
    drift = shapes.snow_mound(rng, 0.55, 0.45, 0.20, 6, noise_amp=0.06).transformed(offset=(0.80 * math.cos(a), 0.0, 0.72 * math.sin(a)))
    return solid.add(drift), {"solid": solid}


def build_larch(rng):
    """Built in studs: a larch, narrow and tall. A bare trunk carries seven or eight whorls of a
    few single boughs with gaps between them, so the trunk and the sky show through; each bough
    hangs a little, turns up at its tip and carries snow on top. The whorls get shorter upwards."""
    h = LARCH_HEIGHT
    r = LARCH_TRUNK
    trunk = mk.lathe(
        [(0.0, 0.0), (r, 0.0), (0.80 * r, 0.07 * h), (0.66 * r, 0.30 * h), (0.48 * r, 0.58 * h), (0.30 * r, 0.82 * h), (0.16 * r, 0.96 * h), (0.0, 0.97 * h)],
        [TRUNK] * 7,
        6,
        phase=rng.random(),
    )
    whorls = 7 + int(rng.integers(0, 2))
    boughs = mk.Mesh()
    turn = rng.random() * 360.0
    for w in range(whorls):
        share = w / (whorls - 1)  # 0 at the lowest whorl, 1 at the highest
        y = (0.31 + 0.57 * share) * h + 0.010 * h * (rng.random() - 0.5)
        count = 4 if share < 0.75 else 3
        turn += 360.0 / count / 2 + 20.0 * rng.random()  # no bough straight above the one below
        for k in range(count):
            angle = turn + 360.0 * (k + 0.30 * (rng.random() - 0.5)) / count
            length = (LARCH_BOUGH[0] + (LARCH_BOUGH[1] - LARCH_BOUGH[0]) * share) * (0.80 + 0.36 * rng.random())
            droop = (0.15 - 0.09 * share) * (0.7 + 0.6 * rng.random())
            bough = shapes.bough(length, 0.50 * length + 0.12, 0.26 * length + 0.10, droop, 0.14 + 0.10 * rng.random(), NEEDLES)
            boughs = boughs.add(bough.transformed(mk.rot_y(angle), offset=(0.0, y, 0.0)))
    tip = mk.lathe(
        [(0.0, 0.89 * h), (0.34, 0.905 * h), (0.20, 0.955 * h), (0.22, 0.962 * h), (0.0, h)],
        [NEEDLES, NEEDLES, SNOW, SNOW],
        5,
        phase=rng.random(),
    )
    solid = trunk.add(boughs).add(tip)
    drift = shapes.snow_mound(rng, 0.95 + 0.15 * rng.random(), 0.85 + 0.15 * rng.random(), 0.26, 7, noise_amp=0.07)
    # Boxes: the bare trunk up to the lowest bough, then the crown in two halves.
    crown = float(boughs.vertices[:, 1].min())
    boxes = [("Foot", trunk, 0.0, crown), ("Middle", solid, crown, (crown + h) / 2), ("Top", solid, (crown + h) / 2, h)]
    return solid.add(drift), {"solid": solid, "boxes": boxes, "boughs": boughs, "trunk": trunk}


def build_ice_floe(rng):
    """Built in studs: an ice floe the lake pushed up on the shore. A large plate of ice stands
    on its edge, leaning, with a thinner layer frozen onto each face and a broken, pointed top.
    A smaller plate leans on it (or lies flat at its foot) and a short shard stands beside it,
    with chips, shore stones and snow around them. Its wide side looks to the front (+Z)."""
    thickness = FLOE_THICKNESS * (0.95 + 0.10 * rng.random())
    width, tall = 4.3 + 0.5 * rng.random(), 6.6
    main = ice_piece(rng, width, tall, thickness, 12, peak=0.12 + 0.10 * rng.random(), relief=0.34, layers=2)
    lean = (9.0 + 6.0 * rng.random()) * (1.0 if rng.random() < 0.5 else -1.0)  # forward or back
    roll = (3.0 + 5.0 * rng.random()) * (1.0 if rng.random() < 0.5 else -1.0)
    main = shapes.sunk(main.transformed(mk.rot_y((rng.random() - 0.5) * 14.0) @ mk.rot_x(lean) @ mk.rot_z(roll)), 0.90)
    front = math.tan(math.radians(lean))  # how far the main plate's front moves to +Z per stud of height
    side = 1.0 if rng.random() < 0.5 else -1.0
    fallen = rng.random() < 0.5  # the second plate lies at the foot, or leans on the main one
    if fallen:
        second = ice_piece(rng, 3.0 + 0.4 * rng.random(), 2.3 + 0.3 * rng.random(), 0.75 * thickness, 8, relief=0.20)
        turn = mk.rot_y(side * (10.0 + 14.0 * rng.random())) @ mk.rot_x(-(80.0 + 6.0 * rng.random()))
        second = shapes.sunk(second.transformed(turn, offset=(side * (0.6 + 0.3 * rng.random()), 0.0, 1.45 + 0.2 * rng.random() + 0.8 * front)), 0.25)
    else:
        second = ice_piece(rng, 2.7 + 0.4 * rng.random(), 3.6 + 0.5 * rng.random(), 0.75 * thickness, 8, peak=0.10, relief=0.24, layers=1)
        turn = mk.rot_y(side * (18.0 + 14.0 * rng.random())) @ mk.rot_x(-(24.0 + 8.0 * rng.random())) @ mk.rot_z(side * 8.0)
        second = shapes.sunk(second.transformed(turn, offset=(side * (1.2 + 0.3 * rng.random()), 0.0, 1.45 + 0.2 * rng.random() + 2.2 * front)), 0.35)
    # A short shard on the other side, standing a little behind the main plate.
    third = ice_piece(rng, 1.7 + 0.3 * rng.random(), 2.9 + 0.5 * rng.random(), 0.65 * thickness, 7, peak=0.25, relief=0.18)
    turn = mk.rot_y(-side * (25.0 + 20.0 * rng.random())) @ mk.rot_x(8.0 * (rng.random() - 0.5)) @ mk.rot_z(-side * (10.0 + 8.0 * rng.random()))
    third = shapes.sunk(third.transformed(turn, offset=(-side * (0.40 * width + 0.2), 0.0, -0.5 - 0.3 * rng.random() + 1.0 * front)), 0.45)
    # The boxes cover the standing ice. A plate that lies at the foot is low (parts.json gives
    # its height) and counts as debris, like the chips: a box over it would be a wall of air. A plate
    # that leans on the main one gets its own box, so the box of the main plate stays slim.
    stand, second = shapes.facet(main.add(third)), shapes.facet(second)
    top = float(stand.vertices[:, 1].max())
    if fallen:
        solid = stand
        boxes = [("Foot", stand, 0.0, 0.34 * top), ("Middle", stand, 0.34 * top, 0.68 * top), ("Top", stand, 0.68 * top, top)]
        lying = float(second.vertices[:, 1].max())
    else:
        solid = stand.add(second)
        boxes = [("Foot", stand, 0.0, 0.5 * top), ("Top", stand, 0.5 * top, top), ("Side", second, 0.0, float(second.vertices[:, 1].max()))]
        lying = None
    start = rng.random() * 2 * math.pi
    chips = shapes.facet(ice_chips(rng, 4, 0.56 * width, 1.5, 0.70, start))
    if fallen:
        chips = chips.add(second)
    stones = mk.Mesh()
    for k in range(3):
        a = start + 0.9 + 2.2 * k + 0.5 * rng.random()
        s = 0.55 + 0.30 * rng.random()
        stone = shapes.round_stone(rng, (s, 0.6 * s, 0.8 * s), 6, ROCK)
        stones = stones.add(shapes.on_ground(stone.transformed(mk.rot_y(rng.random() * 360.0), offset=(0.52 * width * math.cos(a), -0.03, 1.4 * math.sin(a)))))
    drifts = shapes.snow_mound(rng, 0.58 * width, 1.15, 0.50, 12, noise_amp=0.07)
    drifts = drifts.add(shapes.snow_mound(rng, 1.0, 0.8, 0.30, 8, noise_amp=0.07).transformed(offset=(-side * 0.40 * width, 0.0, 1.0)))
    return solid.add(chips).add(stones).add(drifts), {"solid": solid, "boxes": boxes, "thickness": thickness, "lying": lying}


# ---------------------------------------------------------------------------
# Templates (issue #150, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("ReedTuft", "knock-over obstacle (frozen reed tuft at the lake shore)", KNOCK, 2.00, 400, None, build_reed_tuft, [15001, 15002]),
    ("IceChunk", "knock-over obstacle (broken ice chunk)", KNOCK, 1.00, 400, None, build_ice_chunk, [15011, 15012]),
    ("ShoreStones", "knock-over obstacle (small pile of shore stones with snow)", KNOCK, 1.25, 400, None, build_shore_stones, [15021, 15022]),
    ("Larch", "obstacle, fixed (larch tree, narrow and tall, sparse branches)", FIXED, LARCH_HEIGHT, 1200, (1.0, 1.3), build_larch, [15031, 15032]),
    ("IceFloe", "obstacle, fixed (ice floe standing upright on the shore)", FIXED, 6.00, 1200, (1.0, 1.3), build_ice_floe, [15041, 15042]),
]


def mapped(mesh: mk.Mesh, mapping, height) -> mk.Mesh:
    """A piece of the raw mesh in the units of the finished template."""
    vertices = mapping(mesh.vertices)
    vertices[:, 1] = np.clip(vertices[:, 1], 0.0, height)
    return mk.Mesh(vertices, mesh.faces, mesh.materials)


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes with the Obstacle tag. The first is the foot (PrimaryPart). They cover the
    solid part only (reed, ice, stones, trunk and boughs): drifts, chips and grit are no wall."""
    solid = mapped(meta["solid"], mapping, height)
    share = BOX_SHARE[part]
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #150, F14 / D2).
        return [kit.band_box(solid.vertices, "Foot", 0.0, height, True, share, attributes={"KnockOverSize": height})]
    boxes = []
    for name, piece, y0, y1 in meta["boxes"]:
        y0, y1 = (kit.r4(np.clip(mapping([[0.0, y, 0.0]])[0][1], 0.0, height)) for y in (y0, y1))
        points = shapes.slice_points(mapped(piece, mapping, height), y0, y1)
        boxes.append(kit.band_box(points, name, y0, y1, not boxes, share))
    return boxes


def part_fields(entry, meta, mapping):
    """parts.json fields for the Look review and the check: the size of the solid part (without
    drifts and chips) and what only one part has."""
    height = entry["height"]
    lo, hi = shapes.bounds(mapped(meta["solid"], mapping, height))
    entry["solidSize"] = [kit.r4(hi[0] - lo[0]), kit.r4(hi[1] - lo[1]), kit.r4(hi[2] - lo[2])]
    scale = float(mapping([[0.0, 1.0, 0.0]])[0][1] - mapping([[0.0, 0.0, 0.0]])[0][1])
    if "boughs" in meta:
        boughs, trunk = mapped(meta["boughs"], mapping, height), mapped(meta["trunk"], mapping, height)
        tlo, thi = shapes.bounds(trunk)
        entry["trunk"] = {"position": [kit.r4((tlo[0] + thi[0]) / 2), kit.r4((tlo[2] + thi[2]) / 2)], "width": kit.r4(thi[0] - tlo[0])}
        entry["boughs"] = {"count": len(kit.shells(boughs)), "from": kit.r4(boughs.vertices[:, 1].min())}
    if "thickness" in meta:
        entry["plate"] = {"thickness": kit.r4(meta["thickness"] * scale), "second": "leans on the main plate"}
        if meta["lying"] is not None:
            entry["plate"].update({"second": "lies at the foot", "lyingHeight": kit.r4(meta["lying"] * scale)})


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = kit.build_zone_templates(out, ZONE, PARTS, contact_boxes, part_fields)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [150],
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
