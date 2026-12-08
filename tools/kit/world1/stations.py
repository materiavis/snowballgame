"""Station shells and the find point marker of the world1 kit (issue #144, kit batch 3).

Used by generate.py. Every station is built in studs (front +Z) and then fitted to the exact
size of issue #144 (owner decision 2026-12-08). Sizes, tags, budgets and the scale range (none)
come from the issue; only the shapes and colours inside the look reference are chosen here
(Spielraum).

Each builder returns (mesh, meta). meta["boxes"] are the invisible parts of the template, in the
same stud coordinates as the mesh: (name, lo, hi, options). meta["attachments"] are
(name, box name, point, tags).
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
import stationkit as sk
from stationkit import (
    COMMON,
    DARKWOOD,
    EPIC,
    GLOW,
    GOLD,
    METAL,
    RARE,
    RED,
    ROCK,
    ROOF,
    STRAW,
    UNCOMMON,
    WHITE,
    WOOD,
)

RARITY_ORDER = [COMMON, UNCOMMON, RARE, EPIC, GOLD]

# Issue #144 sizes, (x, y, z) = (width, height, depth) in studs.
SCALE_SIZE = (16.0, 20.0, 16.0)  # platform 16 x 16 x 10 plus the landmark of about 20 (F16)
SCALE_BODY_HEIGHT = 10.0
SCALE_DECK = 0.5  # top of the platform deck: the ScalePlate stands on it
SCALE_PLATE = (14.0, 4.0, 14.0)
UPGRADE_SIZE = (10.0, 10.0, 6.0)
EGG_SIZE = (10.0, 12.0, 10.0)
BARRIER_SIZE = (150.0, 20.0, 2.0)
MARKER_FOOT = (1.0, 0.2, 1.0)
# LabelAnchor: one stud above the top of the station, where code puts its label (ADR 0009).
LABEL_ABOVE = 1.0

SOLID = {"canCollide": True}
VOLUME = {"canCollide": False}  # the ScalePlate: a sell volume a ball may enter
MARKER = {"canCollide": False, "canQuery": False, "canTouch": False}


def prism(points_xy, z0, z1, material) -> mk.Mesh:
    """A convex polygon in the XY plane extruded from z0 to z1 (an emblem on a board)."""
    pts = np.asarray(points_xy, dtype=np.float64)
    n = len(pts)
    vertices = [(x, y, z1) for x, y in pts] + [(x, y, z0) for x, y in pts]
    faces = []
    for i in range(1, n - 1):
        faces.append((0, i, i + 1))
        faces.append((n, n + i + 1, n + i))
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, n + i, n + j))
        faces.append((i, n + j, j))
    return _outward(mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), material)))


def _outward(mesh: mk.Mesh) -> mk.Mesh:
    if _volume(mesh) < 0:
        mesh.faces = mesh.faces[:, ::-1].copy()
    return mesh


def _volume(mesh: mk.Mesh) -> float:
    v = mesh.vertices[mesh.faces]
    centre = mesh.vertices.mean(axis=0)
    v = v - centre
    return float(np.einsum("ij,ij->i", v[:, 0], np.cross(v[:, 1], v[:, 2])).sum())


def up_arrow(x, y, z0, z1, width, height, material) -> mk.Mesh:
    """The upgrade sign: an arrow pointing up, centred on x, bottom at y."""
    shaft_w, head_h = width * 0.38, height * 0.48
    shaft = prism(
        [(x - shaft_w / 2, y), (x + shaft_w / 2, y), (x + shaft_w / 2, y + height - head_h), (x - shaft_w / 2, y + height - head_h)],
        z0,
        z1,
        material,
    )
    head = prism([(x - width / 2, y + height - head_h), (x + width / 2, y + height - head_h), (x, y + height)], z0, z1, material)
    return shaft.add(head)


def disc_z(x, y, z, radius, thickness, material, segments=16, rim=None) -> mk.Mesh:
    """A round disc facing +Z (axis along Z), centred at (x, y, z)."""
    t = thickness / 2
    profile = [(0.0, -t), (radius * 0.92, -t), (radius, -t * 0.4), (radius, t * 0.4), (radius * 0.92, t), (0.0, t)]
    side = rim if rim is not None else material
    disc = mk.lathe(profile, [material, side, side, side, material], segments, phase=math.pi / segments)
    return disc.transformed(mk.rot_x(90), offset=(x, y, z))


# ---------------------------------------------------------------------------
# Scale: platform, dial at the back, and the arch with a balance as the landmark
# ---------------------------------------------------------------------------


def build_scale(rng):
    w, _, d = SCALE_SIZE
    deck = SCALE_DECK
    parts = [sk.block((0, 0, 0), (w, deck, d), (DARKWOOD, RED, WOOD), bevel=0.12, exponent=0.2)]
    # Metal frame on the deck marks the weighing plate; gold bolts in its corners.
    edge, strip, lift = SCALE_PLATE[0] / 2, 0.3, 0.06
    for sign in (1, -1):
        parts.append(sk.box((-edge, deck, sign * edge - strip / 2), (edge, deck + lift, sign * edge + strip / 2), METAL))
        parts.append(sk.box((sign * edge - strip / 2, deck, -edge), (sign * edge + strip / 2, deck + lift, edge), METAL))
    for sx in (1, -1):
        for sz in (1, -1):
            parts.append(sk.cylinder(sx * (edge - 0.6), sz * (edge - 0.6), deck, deck + 0.14, 0.22, GOLD, segments=6))
    # Plank joints across the plate.
    for z in np.linspace(-edge + 2.0, edge - 2.0, 5):
        parts.append(sk.box((-edge + 0.3, deck, z - 0.05), (edge - 0.3, deck + 0.025, z + 0.05), DARKWOOD))

    # Dial unit at the back edge (behind the plate): cabinet, two posts, round dial, small roof.
    back_z = -d / 2 + 0.45
    parts.append(sk.block((0, deck, back_z), (7.0, 2.4, 0.8), (DARKWOOD, WOOD, WOOD), bevel=0.1))
    for sx in (1, -1):
        parts.append(sk.cylinder(sx * 3.3, back_z, deck, 9.35, 0.3, DARKWOOD, segments=8))
    dial_y = 6.0
    parts.append(disc_z(0, dial_y, back_z, 2.85, 0.5, RED, segments=18))
    parts.append(disc_z(0, dial_y, back_z + 0.27, 2.3, 0.08, WHITE, segments=18))
    for i in range(9):
        angle = math.radians(155 - i * 16.25)
        tick = sk.box((-0.07, 1.75, -0.03), (0.07, 2.15, 0.03), DARKWOOD).transformed(mk.rot_z(math.degrees(angle) - 90))
        parts.append(tick.transformed(offset=(0, dial_y, back_z + 0.33)))
    needle_angle = -30 + 40 * rng.random()
    needle = sk.box((-0.09, -0.2, -0.04), (0.09, 1.85, 0.04), GOLD).transformed(mk.rot_z(needle_angle))
    parts.append(needle.transformed(offset=(0, dial_y, back_z + 0.36)))
    parts.append(disc_z(0, dial_y, back_z + 0.38, 0.3, 0.12, GOLD, segments=8))
    parts.append(sk.gable_roof((0, 9.2, back_z + 0.1), 7.8, 0.72, 0.5, 0.16, ROOF, rng))

    # Landmark: an arch over the plate with a golden balance, red and white like a Swiss pole.
    pillar_x, pillar_r = w / 2 - 0.45, 0.42
    spring, apex = 15.2, 18.6
    for sx in (1, -1):
        x = sx * pillar_x
        parts.append(sk.block((x, deck, 0), (0.9, 1.4, 1.1), (ROCK, ROCK, ROCK), bevel=0.15))
        parts.append(sk.snow_cap((x, deck + 1.4, 0), (0.85, 0.22, 1.0), rng, segments=8))
        stripes = [(9.0, RED)] + [(9.0 + 1.25 * (k + 1), WHITE if k % 2 == 0 else RED) for k in range(4)]
        parts.append(sk.cylinder(x, 0, deck + 1.4, spring + 0.2, pillar_r, (DARKWOOD, DARKWOOD, RED), segments=10, rings=stripes))
    # Start and end with a short straight run down into the pillars, so the joint has no kink.
    arc = [(pillar_x * math.cos(a), spring + (apex - spring) * math.sin(a), 0.0) for a in np.linspace(0, math.pi, 15)]
    arc = [(pillar_x, spring - 1.0, 0.0)] + arc + [(-pillar_x, spring - 1.0, 0.0)]
    parts.append(sk.tube(arc, pillar_r, RED, segments=10))
    parts.append(sk.egg(0, 0, apex + pillar_r - 0.05, SCALE_SIZE[1] - (apex + pillar_r - 0.05), 0.95, [(1.0, GOLD)], segments=10, rings=8))
    beam_y, pan_x, pan_y = 17.0, 3.7, 14.4
    parts.append(sk.tube([(0, apex - 0.2, 0), (0, beam_y, 0)], 0.14, GOLD, segments=6))
    parts.append(sk.tube([(-pan_x, beam_y, 0), (pan_x, beam_y, 0)], 0.2, GOLD, segments=8))
    parts.append(sk.egg(0, 0, beam_y - 0.35, 0.7, 0.7, [(1.0, GOLD)], segments=8, rings=6))
    for sx in (1, -1):
        x = sx * pan_x
        for k in range(3):
            a = 2 * math.pi * k / 3 + math.pi / 2
            parts.append(sk.tube([(x, beam_y, 0), (x + 1.0 * math.cos(a), pan_y + 0.4, 1.0 * math.sin(a))], 0.05, GOLD, segments=4))
        pan = mk.lathe(
            [(0.0, pan_y), (0.8, pan_y + 0.05), (1.15, pan_y + 0.35), (1.22, pan_y + 0.45), (1.05, pan_y + 0.42), (0.0, pan_y + 0.25)],
            [GOLD] * 5,
            12,
        )
        parts.append(pan.transformed(offset=(x, 0, 0)))

    plate_lo = (-SCALE_PLATE[0] / 2, deck, -SCALE_PLATE[2] / 2)
    plate_hi = (SCALE_PLATE[0] / 2, deck + SCALE_PLATE[1], SCALE_PLATE[2] / 2)
    boxes = [
        ("Foot", (-w / 2, 0, -d / 2), (w / 2, deck, d / 2), [], SOLID),
        ("Dial", (-3.7, deck, -d / 2), (3.7, 9.35, back_z + 0.42), [], SOLID),
        ("PillarLeft", (-w / 2, deck, -0.55), (-pillar_x + pillar_r, spring, 0.55), [], SOLID),
        ("PillarRight", (pillar_x - pillar_r, deck, -0.55), (w / 2, spring, 0.55), [], SOLID),
        ("ScalePlate", plate_lo, plate_hi, ["ScalePlate"], VOLUME),
    ]
    # The MAX arrow (ADR 0002) points at the middle of the sell volume.
    attachments = [("ScaleAnchor", "ScalePlate", (0.0, deck + SCALE_PLATE[1] / 2, 0.0), ["ScaleAnchor"])]
    return sk.combine(*parts), {"boxes": boxes, "attachments": attachments}


# ---------------------------------------------------------------------------
# Upgrade stand: a market stand with a striped awning and an up-arrow sign
# ---------------------------------------------------------------------------


def build_upgrade_stand(rng):
    w, h, d = UPGRADE_SIZE
    parts = [sk.block((0, 0, 0), (w - 0.4, 0.35, d - 0.4), (DARKWOOD, DARKWOOD, WOOD), bevel=0.08)]
    base = 0.35
    counter_z, counter_d = 1.55, 2.2
    parts.append(sk.block((0, base, counter_z), (9.0, 2.85, counter_d), (DARKWOOD, WOOD, WOOD), bevel=0.1))
    top = base + 2.85
    parts.append(sk.block((0, top, counter_z), (9.6, 0.3, 2.6), (DARKWOOD, DARKWOOD, WOOD), bevel=0.08))
    front = counter_z + counter_d / 2
    parts.append(sk.box((-3.4, base + 0.45, front - 0.02), (3.4, top - 0.3, front + 0.08), RED))
    parts.append(sk.box((-3.4, top - 0.42, front + 0.04), (3.4, top - 0.3, front + 0.1), WHITE))
    parts.append(sk.box((-3.4, base + 0.45, front + 0.04), (3.4, base + 0.57, front + 0.1), WHITE))
    parts.append(up_arrow(0, base + 0.75, front + 0.06, front + 0.16, 1.6, 1.55, GOLD))
    for sx in (1, -1):
        parts.append(up_arrow(sx * 2.4, base + 0.95, front + 0.06, front + 0.14, 0.9, 1.05, WHITE))

    # Back wall with two shelves of jars in the rarity colours.
    back_z = -d / 2 + 0.55
    parts.append(sk.block((0, base, back_z), (9.0, 6.9, 0.5), (DARKWOOD, DARKWOOD, WOOD), bevel=0.08))
    for shelf_y in (4.2, 5.7):
        parts.append(sk.block((0, shelf_y, back_z + 0.55), (8.2, 0.18, 0.7), (DARKWOOD, WOOD, WOOD), bevel=0.04))
        colours = list(RARITY_ORDER)
        rng.shuffle(colours)
        for i, x in enumerate(np.linspace(-3.2, 3.2, 5)):
            jar_h = 0.62 + 0.18 * rng.random()
            y0 = shelf_y + 0.18
            parts.append(sk.cylinder(x, back_z + 0.55, y0, y0 + jar_h, 0.27, colours[i], segments=8, rings=[(y0 + jar_h - 0.12, WHITE)]))
    # Two jars on the counter, so the stand reads as "things to buy" from the front.
    for x, colour in ((-3.0, GOLD), (3.1, RARE)):
        parts.append(sk.cylinder(x, counter_z - 0.3, top + 0.3, top + 1.05, 0.32, colour, segments=8, rings=[(top + 0.92, WHITE)]))

    post_x, post_front, post_back, eave = w / 2 - 0.45, d / 2 - 0.45, back_z, 7.25
    for x in (post_x, -post_x):
        for z in (post_front, post_back):
            parts.append(sk.cylinder(x, z, base, eave + 0.2, 0.22, DARKWOOD, segments=8))
    parts.append(sk.gable_roof((0, eave, 0.0), w, d - 0.2, 1.45, 0.3, ROOF, rng))
    # Striped valance under the front edge of the roof: red and white flaps.
    flaps = 10
    for i in range(flaps):
        x = -w / 2 + (i + 0.5) * w / flaps
        colour = RED if i % 2 == 0 else WHITE
        parts.append(sk.block((x, eave - 0.85, d / 2 - 0.35), (w / flaps - 0.02, 0.85, 0.12), colour, bevel=0.25, segments=8, exponent=0.6))
    # Sign on the ridge: a board with a gold up arrow.
    sign_y = eave + 1.2
    parts.append(sk.block((0, sign_y, 0.0), (4.2, 1.35, 0.3), (DARKWOOD, WOOD, WOOD), bevel=0.08))
    parts.append(sk.box((-1.85, sign_y + 0.12, 0.15), (1.85, sign_y + 1.23, 0.2), RED))
    parts.append(up_arrow(0, sign_y + 0.2, 0.18, 0.27, 0.9, 0.95, GOLD))
    parts.append(sk.snow_cap((0, sign_y + 1.35, 0.0), (4.0, h - (sign_y + 1.35), 0.32), rng, segments=8))

    boxes = [
        ("Foot", (-w / 2 + 0.2, 0, -d / 2 + 0.2), (w / 2 - 0.2, top + 0.3, d / 2 - 0.2), [], SOLID),
        ("Back", (-4.5, top + 0.3, back_z - 0.25), (4.5, eave, back_z + 0.9), [], SOLID),
        ("Roof", (-w / 2, eave, -d / 2), (w / 2, eave + 1.75, d / 2), [], SOLID),
    ]
    attachments = [("LabelAnchor", "Foot", (0.0, h + LABEL_ABOVE, 0.0), [])]
    return sk.combine(*parts), {"boxes": boxes, "attachments": attachments}


# ---------------------------------------------------------------------------
# Egg station: a round platform with a big painted egg in a nest under a pointed roof
# ---------------------------------------------------------------------------


def build_egg_station(rng):
    w, h, d = EGG_SIZE
    r = w / 2
    parts = [
        sk.block((0, 0, 0), (w, 0.5, d), (ROCK, ROCK, ROCK), bevel=0.12, segments=16, exponent=1.0),
        sk.block((0, 0.5, 0), (w - 0.9, 0.3, d - 0.9), (DARKWOOD, WOOD, WOOD), bevel=0.06, segments=16, exponent=1.0),
    ]
    floor = 0.8
    # Nest of straw, wavy so it does not read as a tyre.
    nest_wave = {i: (0.06, int(rng.integers(5, 9)), rng.random() * 2 * math.pi) for i in (2, 3)}
    nest = mk.lathe(
        [(1.3, floor), (2.3, floor), (2.6, floor + 0.5), (2.3, floor + 0.95), (1.9, floor + 0.85), (1.5, floor + 0.45), (1.3, floor)],
        [STRAW] * 6,
        16,
        phase=rng.random(),
        waves=nest_wave,
    )
    parts.append(nest)
    egg_y, egg_h, egg_w = floor + 0.25, 5.6, 3.9
    parts.append(sk.egg(0, 0, egg_y, egg_h, egg_w, [(0.28, WHITE), (0.38, RED), (0.53, WHITE), (0.59, GOLD), (1.0, WHITE)], segments=16, rings=14))
    # Small eggs in the rarity colours along the front of the platform.
    for i, colour in enumerate(RARITY_ORDER):
        angle = math.radians(35 + i * 27.5)
        parts.append(sk.egg(3.75 * math.cos(angle), 3.75 * math.sin(angle), floor, 1.0, 0.75, [(1.0, colour)], segments=8, rings=6))

    post, eave, top_post = 3.3, 8.6, 8.95
    for sx in (1, -1):
        for sz in (1, -1):
            stripes = [(6.6, RED), (7.2, WHITE), (7.8, RED), (8.4, DARKWOOD)]
            parts.append(sk.cylinder(sx * post, sz * post, floor, top_post, 0.28, DARKWOOD, segments=8, rings=stripes))
    for sign in (1, -1):
        parts.append(sk.box((-post, eave - 0.35, sign * post - 0.15), (post, eave, sign * post + 0.15), WOOD))
        parts.append(sk.box((sign * post - 0.15, eave - 0.35, -post), (sign * post + 0.15, eave, post), WOOD))
    # Pointed roof (four sides) with snow on its upper part and a golden egg on top.
    corner = r * math.sqrt(2)
    roof_top = 11.4
    roof = mk.lathe([(0.0, eave), (corner, eave), (corner, eave + 0.3), (0.0, roof_top)], [ROOF] * 3, 4, phase=math.pi / 4)
    parts.append(roof)
    share = 0.6
    snow_base = eave + 0.3 + (roof_top - eave - 0.3) * (1 - share)
    snow_waves = {2: (0.08, 1, rng.random() * 2 * math.pi)}
    snow = mk.lathe(
        [(0.0, snow_base - 0.05), (corner * share * 1.02, snow_base - 0.05), (corner * share * 1.03, snow_base + 0.1), (0.0, roof_top + 0.12)],
        [sk.SNOW] * 3,
        4,
        phase=math.pi / 4,
        waves=snow_waves,
    )
    parts.append(snow)
    parts.append(sk.egg(0, 0, roof_top + 0.05, h - roof_top - 0.05, 0.6, [(1.0, GOLD)], segments=8, rings=6))

    share_box = 0.85  # round shapes: the box stays inside the round edge (as in batch 1)
    boxes = [
        ("Foot", (-r * share_box, 0, -r * share_box), (r * share_box, floor, r * share_box), [], SOLID),
        ("Egg", (-egg_w / 2 * share_box, floor, -egg_w / 2 * share_box), (egg_w / 2 * share_box, egg_y + egg_h, egg_w / 2 * share_box), [], SOLID),
        ("Roof", (-r, eave - 0.35, -r), (r, roof_top, r), [], SOLID),
    ]
    for name, sx, sz in (("PostFrontLeft", -1, 1), ("PostFrontRight", 1, 1), ("PostBackLeft", -1, -1), ("PostBackRight", 1, -1)):
        x, z = sx * post, sz * post
        boxes.append((name, (x - 0.28, floor, z - 0.28), (x + 0.28, eave - 0.35, z + 0.28), [], SOLID))
    attachments = [("LabelAnchor", "Foot", (0.0, h + LABEL_ABOVE, 0.0), [])]
    return sk.combine(*parts), {"boxes": boxes, "attachments": attachments}


# ---------------------------------------------------------------------------
# Barrier: ice-crystal pylons, a pleated glowing curtain, a striped top rail and a gold padlock
# ---------------------------------------------------------------------------


def curtain(x0, x1, rng, *, top=16.6, amplitude=0.32, half_thick=0.09, pitch=1.5) -> mk.Mesh:
    """A closed, pleated sheet from x0 to x1 standing on the ground, wavy along its top edge."""
    columns = max(2, int(round((x1 - x0) / pitch)))
    xs = np.linspace(x0, x1, columns + 1)
    wave_phase, wave_len = rng.random() * 2 * math.pi, 9.0 + 5.0 * rng.random()
    vertices, faces = [], []
    for i, x in enumerate(xs):
        zc = amplitude * (1 if i % 2 == 0 else -1) * (0 if i in (0, columns) else 1)
        y_top = top + 0.55 * math.sin(2 * math.pi * x / wave_len + wave_phase)
        vertices += [(x, 0.0, zc + half_thick), (x, y_top, zc + half_thick), (x, y_top, zc - half_thick), (x, 0.0, zc - half_thick)]
    for i in range(columns):
        a, b = 4 * i, 4 * (i + 1)
        for k in range(4):
            k2 = (k + 1) % 4
            faces += [(a + k, b + k, b + k2), (a + k, b + k2, a + k2)]
    last = 4 * columns
    faces += [(0, 2, 1), (0, 3, 2), (last, last + 1, last + 2), (last, last + 2, last + 3)]
    return _outward(mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), GLOW)))


def build_barrier(rng):
    w, h, d = BARRIER_SIZE
    pylon_r = d / 2  # a hexagonal crystal: corners reach the depth of 2
    half_across = pylon_r * math.cos(math.pi / 6)
    end = w / 2 - half_across
    xs = np.linspace(-end, end, 6)
    parts = []
    for x in xs:
        tip = h - 0.0
        shaft = mk.lathe(
            [(0.0, 0.0), (pylon_r, 0.0), (pylon_r, 1.5), (pylon_r * 0.94, 1.6), (pylon_r * 0.94, 16.6), (pylon_r * 0.94, 17.2), (0.0, tip)],
            [ROCK, ROCK, ROCK, GLOW, GLOW, GLOW],
            6,
            phase=math.pi / 2,
        )
        parts.append(shaft.transformed(offset=(x, 0, 0)))
        parts.append(sk.snow_cap((x, 1.5, 0), (half_across * 1.9, 0.25, pylon_r * 1.9), rng, segments=6))
    for a, b in zip(xs[:-1], xs[1:]):
        parts.append(curtain(a + half_across * 0.8, b - half_across * 0.8, rng))
    # Top rail: red and white stripes, like a Swiss road barrier.
    rail_y, rail_h, rail_d = 17.5, 0.8, 0.8
    stripes = int(round((2 * end) / 3.0))
    edges = np.linspace(-end, end, stripes + 1)
    for i in range(stripes):
        colour = RED if i % 2 == 0 else WHITE
        parts.append(sk.box((edges[i], rail_y, -rail_d / 2), (edges[i + 1], rail_y + rail_h, rail_d / 2), colour))
    # Gold padlock in the middle: closed until code opens the zone.
    lock_y = 7.4
    parts.append(sk.block((0, lock_y, 0), (3.0, 2.6, 1.3), (GOLD, GOLD, GOLD), bevel=0.25, segments=12, exponent=0.4))
    shackle = [(1.0 * math.cos(a), lock_y + 2.5 + 1.2 * math.sin(a), 0.0) for a in np.linspace(0, math.pi, 9)]
    parts.append(sk.tube(shackle, 0.26, METAL, segments=8))
    parts.append(disc_z(0, lock_y + 1.5, 0.66, 0.32, 0.1, DARKWOOD, segments=8))
    parts.append(sk.box((-0.12, lock_y + 0.65, 0.61), (0.12, lock_y + 1.45, 0.71), DARKWOOD))

    boxes = [("Foot", (-w / 2, 0, -d / 2), (w / 2, h, d / 2), [], SOLID)]
    attachments = [("LabelAnchor", "Foot", (0.0, h + LABEL_ABOVE, 0.0), [])]
    return sk.combine(*parts), {"boxes": boxes, "attachments": attachments}


# ---------------------------------------------------------------------------
# Templates (issue #144)
# ---------------------------------------------------------------------------

# part, role, size (x, y, z), budget, model tags, mesh builder or None, seed or None,
# mesh transparency (Barrier: "half transparent", issue #144)
STATIONS = [
    ("Scale", "station shell: scale with sell plate and arch landmark (not a tagged Model)", SCALE_SIZE, 3000, [], build_scale, 14410, None),
    ("UpgradeStand", "station shell: upgrade stand", UPGRADE_SIZE, 3000, ["UpgradeStand"], build_upgrade_stand, 14420, None),
    ("EggStation", "station shell: egg station (zones 1 and 5)", EGG_SIZE, 3000, ["EggStation"], build_egg_station, 14430, None),
    ("Barrier", "station shell: half transparent, glowing gate (7.6)", BARRIER_SIZE, 3000, ["Barrier"], build_barrier, 14440, 0.5),
    ("FindPointMarker", "marker, no mesh: FindPoint attachment in an invisible foot", MARKER_FOOT, 0, [], None, None, None),
]


def marker_meta():
    w, h, d = MARKER_FOOT
    boxes = [("Foot", (-w / 2, 0, -d / 2), (w / 2, h, d / 2), [], MARKER)]
    # The find lies on the ground: the point is the underside of the foot.
    attachments = [("FindPoint", "Foot", (0.0, 0.0, 0.0), ["FindPoint"])]
    return {"boxes": boxes, "attachments": attachments}
