"""Generator of set zone03 of the world1 kit: zone 3, Alphuette (issue #145).

    python tools/kit/world1/zone03/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png and tools/kit/world1/zone03/parts.json.
Every template comes from the fixed seed in PARTS: running it twice gives identical files. Sizes,
budgets, roles, tags and scale ranges are the ones of the issue (starting values of plan F17 / D2:
measured against the character C = 5 studs; the Look review sets the final ones). Only the shape
details (Spielraum) are chosen here. The shared code of the kit is in ../shared; the shapes of
this set are in shapes.py, the alpine hut in hut.py.

Hay: the shared palette has no straw colour (snow, fir, trunk, rock, wood, red). Hay is drawn in
the wood band and told apart by its shape (a bale with red twine and short tufts, a lumpy heap
in the barn's hatch); timber next to hay is in the darker trunk band. See the PR of #145.

Front +Z as in every set. The 180 degree turn of Roblox's mesh import is undone by the kit join
(tools/kit/world1/KitSets.luau, plan D4), never here.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import hut  # noqa: E402
import meshkit as mk  # noqa: E402
import setkit as kit  # noqa: E402
import shapes as sh  # noqa: E402
from meshkit import RED, ROCK, TRUNK, WOOD  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402

SET = "zone03"
ZONE = 3
D_ZONE = 5.88  # D(3), concept 7.3; the issue's gallery sizes are 40 % and 100 % of it
DECO = "decoration"
HAY = WOOD  # no straw band in the shared palette: hay is the wood band (see above)


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta). meta["solid"] are the points the contact box goes
# around (no snow drift), meta["boxes"] ready boxes (name, lo, hi), both in builder units.
# ---------------------------------------------------------------------------


def build_fence_piece(rng):
    """Built in studs: three thick round posts with snow caps and two rails on their front (+Z),
    about three times as wide as high. Never quite straight: posts lean, rails slant."""
    width = 8.5 + 0.5 * rng.random()
    radius = 0.40 + 0.04 * rng.random()
    rail_h, rail_d = 0.56, 0.38
    tallest = int(rng.integers(0, 3))
    solid = mk.Mesh()
    for i, x in enumerate((-width / 2 + 0.8, (rng.random() - 0.5) * 0.6, width / 2 - 0.8)):
        height = 3.0 if i == tallest else 2.70 + 0.22 * rng.random()
        lean = mk.rot_z((rng.random() - 0.5) * 6.0) @ mk.rot_x((rng.random() - 0.5) * 4.0)
        solid = solid.add(sh.on_ground(sh.post(rng, radius, height, 7).transformed(lean, offset=(x, 0.0, 0.0))))
    snow = mk.Mesh()
    for y in (1.02 + 0.1 * rng.random(), 2.02 + 0.1 * rng.random()):
        length = width * (0.97 + 0.03 * rng.random())
        half = length / 2
        rail = mk.lathe(
            [(0.0, -half), (0.82, -half), (1.0, -half + 0.12), (1.0, half - 0.12), (0.82, half), (0.0, half)],
            [WOOD] * 5,
            8,
            phase=math.pi / 8,
            sx=rail_h / 2,
            sz=rail_d / 2,
            exponent=0.4,
        )
        # Lathe axis Y -> X; the rail sits on the front of the posts and slants a little.
        slant = (rng.random() - 0.5) * 4.0
        z = radius + rail_d / 2 - 0.1
        solid = solid.add(rail.transformed(mk.rot_z(90.0 + slant), offset=((rng.random() - 0.5) * 0.2, y, z)))
        for _ in range(2 if y > 1.5 else 1):
            x = (rng.random() - 0.5) * (length - 2.6)
            strip = sh.snow_cap(rng, 1.5 + 1.2 * rng.random(), rail_d * 1.5, 0.2 + 0.08 * rng.random(), segments=6)
            lift = y + rail_h / 2 - 0.06 + math.tan(math.radians(slant)) * x
            snow = snow.add(strip.transformed(offset=(x, lift, z)))
    return solid.add(snow), {"solid": solid.vertices.copy()}


def build_wood_pile(rng):
    """A small pile of firewood: round logs stacked 3-2-1 with the cut ends to the front (+Z),
    snow on top, a drift at the foot. One seed lays the top log across, the other drops one."""
    radius = 0.27
    step = math.sqrt(3) * radius
    across = rng.random() < 0.5
    solid = mk.Mesh()
    for j, count in enumerate((3, 2, 1)):
        for i in range(count):
            r = radius * (0.90 + 0.14 * rng.random())
            piece = sh.log(rng, r, 1.75 + 0.35 * rng.random(), 8)
            turn = (rng.random() - 0.5) * 8.0 + (78.0 if across and j == 2 else 0.0)
            x = (i - (count - 1) / 2) * 2 * radius
            solid = solid.add(piece.transformed(mk.rot_y(turn), offset=(x, r + j * step, (rng.random() - 0.5) * 0.3)))
    top = solid.vertices[:, 1].max()
    if not across:
        # A log that rolled off lies in front of the pile.
        r = radius * 0.95
        side = 1.0 if rng.random() < 0.5 else -1.0
        fallen = sh.log(rng, r, 1.5, 8).transformed(mk.rot_y(side * (55.0 + 20.0 * rng.random())), offset=(side * 0.75, r, 1.25))
        solid = solid.add(fallen)
    snow = sh.snow_cap(rng, 1.9 if across else 0.62, 0.62 if across else 1.65, 0.22).transformed(offset=(0.0, top - 0.07, 0.0))
    for side in (-1.0, 1.0):
        lump = sh.snow_cap(rng, 0.42, 1.2 + 0.3 * rng.random(), 0.13, segments=6)
        snow = snow.add(lump.transformed(offset=(side * 2 * radius, radius * 1.86, (rng.random() - 0.5) * 0.3)))
    drift = sh.snow_mound(rng, 1.15 + 0.1 * rng.random(), 1.2 + 0.1 * rng.random(), 0.2, 8, noise_amp=0.06)
    look = "top log across" if across else "one log fallen in front"
    return solid.add(snow).add(drift), {"solid": solid.add(snow).vertices.copy(), "look": look}


def build_hay_bale(rng):
    """A small square bale lying in the snow: a soft block tied with two red twines, short
    tufts at the ends, a snow cap. One seed lies flat, the other has one end sunk into a drift."""
    length, high, deep = 2.15 + 0.15 * rng.random(), 1.0, 1.15 + 0.1 * rng.random()
    half = length / 2
    profile, bands = [(0.0, -half), (0.80, -half), (1.0, -half + 0.14)], [HAY, HAY]
    for at in (-0.27 * length, 0.27 * length):
        profile += [(1.0, at - 0.06), (1.05, at), (1.0, at + 0.06)]
        bands += [HAY, RED, RED]
    profile += [(1.0, half - 0.14), (0.80, half), (0.0, half)]
    bands += [HAY, HAY, HAY]
    noise = mk.Noise(rng, 4, 3.0, 0.03)

    def radial(theta, ys):
        return 1.0 + noise(np.stack([np.cos(theta), ys, np.sin(theta)], axis=1))

    # Lathe axis Y -> X: the bale lies along X, its long side to the front.
    bale = mk.lathe(profile, bands, 8, phase=math.pi / 8, sx=high / 2, sz=deep / 2, exponent=0.4, radial=radial)
    body = bale.transformed(mk.rot_z(-90.0))
    for _ in range(4):
        # Short thick tufts, no thin spikes (look of zone 1).
        end = 1.0 if rng.random() < 0.5 else -1.0
        base = np.array([end * (half - 0.08), (rng.random() - 0.5) * 0.6 * high, (rng.random() - 0.5) * 0.7 * deep])
        direction = np.array([end, 0.5 * rng.random(), rng.random() - 0.5])
        tuft = mk.lathe([(0.0, 0.0), (0.13, 0.0), (0.09, 0.14), (0.0, 0.20 + 0.06 * rng.random())], [HAY] * 3, 4, phase=rng.random())
        body = body.add(tuft.transformed(sh.align_y(direction), offset=base))
    cap = sh.snow_cap(rng, length * (0.72 + 0.1 * rng.random()), deep * 0.86, 0.24)
    body = body.add(cap.transformed(offset=((rng.random() - 0.5) * 0.25, 0.43 * high, 0.0)))
    sunk = rng.random() < 0.5
    tilt = (9.0 + 3.0 * rng.random()) if sunk else (rng.random() - 0.5) * 3.0
    place = mk.rot_y((rng.random() - 0.5) * 16.0) @ mk.rot_z(tilt)
    solid = sh.on_ground(body.transformed(place, offset=(0.0, high / 2 - 0.03, 0.0)))
    if sunk:
        drift = sh.snow_mound(rng, 0.75, 0.85, 0.34, 7, noise_amp=0.06).transformed(offset=(-half - 0.15, 0.0, 0.0))
    else:
        drift = sh.snow_mound(rng, 0.9, 0.5, 0.2, 7, noise_amp=0.06).transformed(offset=(0.35, 0.0, -deep / 2 - 0.1))
    look = "one end sunk into a drift" if sunk else "lying flat"
    return solid.add(drift), {"solid": solid.vertices.copy(), "look": look}


def build_hay_barn(rng):
    """Built in studs: a small hay barn (Stadel) of dark squared logs on four stone legs with
    flat stone plates, the log ends crossing at the corners. On the front (+Z) a plank door with
    a ladder or a ramp, and hay bulging out of the hatch in the gable. Gable roof under snow."""
    hw, hd = 4.5 + 0.3 * rng.random(), 4.0 + 0.3 * rng.random()
    leg, sill, layer, layers, log = 1.3, 0.6, 1.0, 6, 0.7
    floor = leg + sill
    wall_top = floor + layers * layer
    eave_x, eave_y = hw + 1.7, wall_top - 0.6
    slope = 0.66 + 0.04 * rng.random()
    ridge_y = eave_y + eave_x * slope
    roof_z = hd + 1.1
    mesh = mk.Mesh()
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * (hw - 0.55), sz * (hd - 0.55)
            mesh = mesh.add(sh.box((x - 0.45, 0.0, z - 0.45), (x + 0.45, leg - 0.2, z + 0.45), ROCK))
            plate = mk.lathe([(0.0, 0.0), (0.85, 0.0), (0.85, 0.24), (0.0, 0.24)], [ROCK] * 3, 7, phase=rng.random())
            mesh = mesh.add(plate.transformed(offset=(x, leg - 0.24, z)))
        x = sx * (hw - 0.55)
        mesh = mesh.add(sh.box((x - 0.4, leg, -hd - 0.5), (x + 0.4, floor, hd + 0.5), TRUNK))
    for i in range(layers):
        y0, y1 = floor + i * layer, floor + (i + 1) * layer
        ex = 0.55 if i % 2 == 0 else 0.0
        ez = 0.55 - ex
        for s in (-1, 1):
            jx, jz = 0.12 * rng.random(), 0.12 * rng.random()
            z = s * (hd - log / 2)
            mesh = mesh.add(sh.box((-hw - ex - jx, y0, z - log / 2), (hw + ex + jx, y1, z + log / 2), TRUNK))
            x = s * (hw - log / 2)
            mesh = mesh.add(sh.box((x - log / 2, y0, -hd - ez - jz), (x + log / 2, y1, hd + ez + jz), TRUNK))

    def under(x):
        return ridge_y - abs(x) * slope

    gable = [(-hw, wall_top), (hw, wall_top), (hw, under(hw)), (0.0, ridge_y), (-hw, under(hw))]
    mesh = mesh.add(sh.prism(gable, hd - log, hd, TRUNK)).add(sh.prism(gable, -hd, -hd + log, TRUNK))
    timber, cover, ridge_top = sh.gable_roof(rng, eave_x, eave_y, ridge_y, -roof_z, roof_z, wood=0.5, snow=0.85, rings=6)
    mesh = mesh.add(timber).add(cover)
    mesh = mesh.add(sh.box((-0.35, ridge_y - 0.8, -roof_z - 0.25), (0.35, ridge_y - 0.1, roof_z + 0.25), TRUNK))
    # Stones weigh the roof down, as on alpine barns; they show through the snow.
    for side in (-1, 1):
        x = side * eave_x * (0.45 + 0.2 * rng.random())
        stone = sh.blob(rng, (1.5 + 0.3 * rng.random(), 1.0, 1.3 + 0.2 * rng.random()), ROCK, noise_amp=0.12)
        top = under(x) + (0.5 + 0.85) * math.hypot(1.0, slope)
        mesh = mesh.add(stone.transformed(mk.rot_y(rng.random() * 360.0), offset=(x, top + 0.05, (rng.random() - 0.5) * roof_z)))
    # Front: plank door with ledges and a brace, a ladder or a ramp up to it, hay in the hatch.
    dx = (rng.random() - 0.5) * 1.6
    door_lo, door_hi = (dx - 1.7, floor, hd), (dx + 1.7, floor + 4.4, hd + 0.22)
    mesh = mesh.add(sh.box(door_lo, door_hi, WOOD))
    for y in (floor + 0.6, floor + 3.5):
        mesh = mesh.add(sh.box((dx - 1.7, y, hd + 0.22), (dx + 1.7, y + 0.38, hd + 0.36), TRUNK))
    mesh = mesh.add(sh.beam((dx - 1.45, floor + 0.98, hd + 0.29), (dx + 1.45, floor + 3.5, hd + 0.29), 0.34, 0.14, TRUNK))
    ladder = rng.random() < 0.5
    if ladder:
        foot, head = np.array([dx, 0.0, hd + 2.3]), np.array([dx, floor + 0.7, hd + 0.5])
        for side in (-0.65, 0.65):
            mesh = mesh.add(sh.on_ground(sh.beam(foot + (side, 0, 0), head + (side, 0, 0), 0.24, 0.24, WOOD)))
        for share in (0.2, 0.45, 0.7):
            at = foot + (head - foot) * share
            mesh = mesh.add(sh.box((dx - 0.65, at[1] - 0.09, at[2] - 0.1), (dx + 0.65, at[1] + 0.09, at[2] + 0.1), WOOD))
    else:
        mesh = mesh.add(sh.on_ground(sh.beam((dx, 0.0, hd + 3.2), (dx, floor, hd + 0.3), 2.0, 0.22, WOOD)))
        for share in (0.25, 0.5, 0.75):
            y, z = floor * share, hd + 3.2 - 2.9 * share
            mesh = mesh.add(sh.box((dx - 1.0, y + 0.1, z - 0.1), (dx + 1.0, y + 0.26, z + 0.1), TRUNK))
    hatch = wall_top + 0.25
    mesh = mesh.add(sh.box((-1.5, hatch, hd), (1.5, hatch + 0.3, hd + 0.45), WOOD))
    hay = sh.blob(rng, (2.5, 1.9, 1.3), HAY, noise_amp=0.14)
    mesh = mesh.add(hay.transformed(offset=(0.0, hatch + 1.1, hd + 0.2)))
    drift = sh.snow_mound(rng, 2.6, 1.8, 1.1, 9, noise_amp=0.07)
    side = 1.0 if rng.random() < 0.5 else -1.0
    mesh = mesh.add(drift.transformed(offset=(side * (hw - 0.6), 0.0, -hd - 0.3)))
    boxes = [
        ("Foot", (-hw, 0.0, -hd), (hw, wall_top, hd + 0.22)),
        ("Roof", (-0.55 * hw, wall_top, -hd), (0.55 * hw, ridge_top, hd)),
    ]
    return mesh, {"boxes": boxes, "door": (door_lo, door_hi), "look": "ladder to the door" if ladder else "ramp to the door"}


def build_large_wood_stack(rng):
    """Built in studs: a tall stack of round logs between two posts, the cut ends to the front
    (+Z), the top row not full, snow on top and on the posts, a drift at the foot."""
    radius, rows, across = 0.5, 6, 5
    step = math.sqrt(3) * radius
    solid, top_row = mk.Mesh(), mk.Mesh()
    top_xs = []
    for j in range(rows):
        count = across if j % 2 == 0 else across - 1
        xs = [(i - (count - 1) / 2) * 2 * radius for i in range(count)]
        if j == rows - 1:
            first = int(rng.integers(0, 2))
            xs = top_xs = xs[first : first + 2 + int(rng.integers(0, 2))]
        for x in xs:
            r = radius * (0.88 + 0.14 * rng.random())
            piece = sh.log(rng, r, 3.0 + 0.5 * rng.random(), 8)
            piece = piece.transformed(mk.rot_y((rng.random() - 0.5) * 5.0), offset=(x, radius + j * step, (rng.random() - 0.5) * 0.4))
            solid = solid.add(piece)
            if j == rows - 1:
                top_row = top_row.add(piece)
    for side in (-1, 1):
        upright = sh.post(rng, 0.3, 4.7 + 0.4 * rng.random(), 6, cap=0.34)
        lean = mk.rot_z(-side * (2.0 + 3.0 * rng.random()))
        solid = solid.add(sh.on_ground(upright.transformed(lean, offset=(side * (across * radius + 0.32), 0.0, 0.0))))
    top = radius + (rows - 1) * step + radius
    middle = (top_xs[0] + top_xs[-1]) / 2
    snow = sh.snow_cap(rng, (len(top_xs) * 2 * radius) * 0.95, 2.9, 0.46).transformed(offset=(middle, top - 0.14, 0.0))
    shoulder = top - step
    for x in (-(across - 1) * radius, (across - 1) * radius):
        if abs(x - middle) > len(top_xs) * radius + 0.3:
            lump = sh.snow_cap(rng, 1.3, 2.5, 0.3, segments=6)
            snow = snow.add(lump.transformed(offset=(x, shoulder - 0.1, 0.0)))
    drift = sh.snow_mound(rng, 2.3, 1.5, 0.75, 10, noise_amp=0.07)
    drift = drift.transformed(offset=((rng.random() - 0.5) * 3.0, 0.0, 1.3))
    full = (0.0, top - step - 0.1 * radius, 0.0)  # up to here every row is full
    meta = {"solid": solid.vertices.copy(), "topRow": top_row.vertices.copy(), "split": full, "look": f"{len(top_xs)} logs in the top row"}
    return solid.add(snow).add(drift), meta


def build_alpine_hut(rng):
    return hut.build_alpine_hut(rng)


# ---------------------------------------------------------------------------
# Templates (issue #145, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("FencePiece", "obstacle, fixed (three thick posts with two beams)", FIXED, 3.00, 400, None, build_fence_piece, [14501, 14502]),
    ("WoodPile", "knock-over obstacle (stacked logs with snow cap)", KNOCK, 1.50, 400, None, build_wood_pile, [14511, 14513]),
    ("HayBale", "knock-over obstacle (hay bale with snow cap)", KNOCK, 1.20, 400, None, build_hay_bale, [14521, 14523]),
    ("HayBarn", "obstacle, fixed (small wooden hay barn)", FIXED, 13.00, 1200, (1.0, 1.3), build_hay_barn, [14531, 14532]),
    ("LargeWoodStack", "obstacle, fixed (tall stack of round logs)", FIXED, 5.50, 1200, (1.0, 1.3), build_large_wood_stack, [14541, 14542]),
    ("AlpineHut", "decoration (alpine hut); may stand in the path (F7); two colliding boxes without tag", DECO, 20.00, 3000, None, build_alpine_hut, [14551]),
]


def mapped_boxes(meta, mapping, height, tags):
    boxes = []
    for i, (name, lo, hi) in enumerate(meta["boxes"]):
        lo, hi = mapping([lo])[0], mapping([hi])[0]
        lo[1], hi[1] = max(0.0, lo[1]), min(height, hi[1])
        entry = kit.box_entry(name, lo, hi, i == 0)
        entry["tags"] = list(tags)
        boxes.append(entry)
    return boxes


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes. The first is the foot (PrimaryPart)."""
    if kind == DECO:
        # Issue #145: colliding boxes without tag (the ball loses no size, F7): walls and gable.
        return mapped_boxes(meta, mapping, height, [])
    if "boxes" in meta:
        return mapped_boxes(meta, mapping, height, ["Obstacle"])
    solid = mapping(meta["solid"])
    solid[:, 1] = np.clip(solid[:, 1], 0.0, height)
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #145, F14 / D2).
        return [kit.band_box(solid, "Foot", 0.0, height, True, 0.92, attributes={"KnockOverSize": height})]
    if part == "LargeWoodStack":
        # The full rows between the posts, and the narrower top row (not the post tops).
        split = kit.r4(mapping([meta["split"]])[0][1])
        return [
            kit.band_box(solid, "Foot", 0.0, split, True, 1.0),
            kit.band_box(mapping(meta["topRow"]), "Top", split, height, False, 1.0),
        ]
    # FencePiece: one flat box around posts and rails (issue #145: "flat box").
    return [kit.band_box(solid, "Foot", 0.0, height, True, 1.0)]


def front_fields(entry, meta, mapping):
    """parts.json fields: what tells the two seeds of a part apart, and for the buildings where
    the door is (front +Z) and what costs triangles."""
    if "look" in meta:
        entry["look"] = meta["look"]
    if "door" in meta:
        lo, hi = mapping([meta["door"][0]])[0], mapping([meta["door"][1]])[0]
        entry["door"] = {"lo": [kit.r4(v) for v in lo], "hi": [kit.r4(v) for v in hi]}
    if "chimneyTop" in meta:
        entry["chimneyTop"] = kit.r4(mapping([(0.0, meta["chimneyTop"], 0.0)])[0][1])
    if "groups" in meta:
        entry["triangleGroups"] = meta["groups"]


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = kit.build_zone_templates(out, ZONE, PARTS, contact_boxes, front_fields)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [145],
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
