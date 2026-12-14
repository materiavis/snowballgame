"""Station shells and the find point marker of the world1 kit (issue #144, kit batch 3).

Used by generate.py. Every station is built in studs (front +Z) and then fitted to its exact size.
Sizes, tags, budgets and the scale range (none) come from issue #144; the look, the light
placement, the shape of the scale and the size of the egg station come from the Look review of
2026-12-12 on that issue (it wins over the issue body). Only what that comment leaves open is
chosen here (Spielraum): bulb size and count, exact shapes, how deep the egg sits.

Each builder returns (mesh, meta). meta["boxes"] are the invisible parts of the template, in the
same stud coordinates as the mesh: (name, lo, hi, tags, options). meta["attachments"] are
(name, box name, point, tags). meta["lights"] is the string of lights (stationkit.Lights), kept
apart from the mesh because its bulbs glow in the texture. meta["groups"] lists the triangles per
detail group.
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
import stationkit as sk
from stationkit import (
    BLUE,
    DARK,
    DARKWOOD,
    FLAKE,
    GLOW,
    GLOWGOLD,
    GOLD,
    GREEN,
    ICE,
    METAL,
    RED,
    ROOF,
    SNOW,
    STEEL,
    STRAW,
    TWIG,
    WHITE,
    WOOD,
)

# Sizes, (x, y, z) = (width, height, depth) in studs. Scale and EggStation: Look review
# 2026-12-12; UpgradeStand and Barrier: owner decision 2026-12-08.
SCALE_SIZE = (16.0, 10.0, 16.0)  # footprint 16 x 16; with the candy canes about 10 high
SCALE_DECK = 0.5  # top of the weighing plate: the step a ball rolls up, and where the ScalePlate stands
SCALE_PLATE = (14.0, 4.0, 14.0)
SCALE_BALL = 12.5  # the zone-10 ball, which must fit between the canes and on the plate
UPGRADE_SIZE = (10.0, 10.0, 6.0)
EGG_SIZE = (4.0, 2.5, 4.0)  # base 1.5 + nest 1.0, bulbs included
EGG_BASE_HEIGHT = 1.5
EGG_SEAT_Y = 1.8  # floor of the nest hollow: the egg (3.5 high) ends at 5.3, below the limit of 6
EGG_HOLLOW_RADIUS = 1.3  # the egg of kit `eggs` is 2.5 wide
EGG_LABEL_Y = 7.0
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




def _scaled(mesh: mk.Mesh, factor: float) -> mk.Mesh:
    return mesh.transformed(np.eye(3) * factor)


def _lean(slope: float) -> np.ndarray:
    """Shear along X by `slope` studs per stud of height: a leaning crystal whose foot stays flat
    on the ground."""
    return np.array([[1.0, slope, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]])


# ---------------------------------------------------------------------------
# Scale: a kitchen scale (metallic grey) on short feet, four candy-cane pillars with lights
# ---------------------------------------------------------------------------

CANE_RADIUS = 0.42
CANE_HOOK = 0.52  # radius of the bend at the top
CANE_AT = 7.25  # the canes stand at (+-7.25, +-7.25); bulbs included they stay inside 16 x 16
CANE_BULB = 0.26
CANE_BULBS = 10


def candy_cane(x, z, base_y, height) -> mk.Mesh:
    """A candy cane standing at (x, z): red and white diagonal stripes, bent at the top toward
    the middle of the scale. The bend is small and high, so the zone-10 ball passes under it."""
    yc = height - CANE_RADIUS - CANE_HOOK
    straight = 11
    points = [(0.0, base_y + (yc - base_y) * i / straight, 0.0) for i in range(straight)]
    for k in range(7):  # 0 .. 180 degrees: over the top; no curl back down, the ball needs the room
        phi = math.radians(30 * k)
        points.append((CANE_HOOK - CANE_HOOK * math.cos(phi), yc + CANE_HOOK * math.sin(phi), 0.0))
    mesh = sk.striped_tube(points, CANE_RADIUS, lambda i, j, half: RED if (j - i - half) % 4 < 2 else WHITE, 8, cap_start=False)
    return mesh.transformed(mk.rot_y(math.degrees(math.atan2(z, -x))), offset=(x, 0.0, z))


def build_scale(rng):
    w, h, d = SCALE_SIZE
    deck = SCALE_DECK
    g = sk.Groups()
    lights = sk.Lights()

    # Body: a flat metal slab on four short feet (look only), the brighter weighing plate on it.
    slab_y0, slab_y1 = 0.24, 0.43
    for sx in (1, -1):
        for sz in (1, -1):
            g.add("feet", sk.cylinder(sx * 6.7, sz * 6.7, 0.0, slab_y0 + 0.02, 1.1, DARK, segments=6))
    g.add("body", sk.block((0, slab_y0, 0), (w, slab_y1 - slab_y0, d), (DARK, METAL, METAL), bevel=0.07, segments=12, exponent=0.2))
    g.add("body", sk.block((0, slab_y1, 0), (SCALE_PLATE[0], deck - slab_y1, SCALE_PLATE[2]), (METAL, STEEL, STEEL), bevel=0.04, segments=12, exponent=0.25))
    # A little snow on the plate, away from the middle.
    for x, z, sw, sd, sh in ((-4.4, 4.7, 4.2, 3.0, 0.42), (4.7, -3.4, 3.2, 4.0, 0.38), (4.6, 5.2, 2.2, 2.0, 0.3)):
        g.add("snow", sk.snow_cap((x, deck - 0.02, z), (sw, sh, sd), rng, segments=8))

    # Dial at the back edge, facing the front: neck, round housing, white face, ticks, red needle.
    back_z, dial_y, dial_r = -7.5, 4.3, 2.7
    g.add("dial", sk.block((0, slab_y1, back_z), (2.6, dial_y - dial_r - slab_y1 + 0.5, 0.8), (METAL, METAL, METAL), bevel=0.1))
    g.add("dial", disc_z(0, dial_y, back_z, dial_r, 0.9, METAL, segments=16, rim=STEEL))
    face_z = back_z + 0.45
    g.add("dial", disc_z(0, dial_y, face_z, 2.25, 0.1, FLAKE, segments=12))
    for i in range(7):
        angle = 150 - i * 20
        tick = sk.box((-0.09, 1.55, -0.03), (0.09, 2.05, 0.03), DARK).transformed(mk.rot_z(angle - 90))
        g.add("dial", tick.transformed(offset=(0, dial_y, face_z + 0.07)))
    needle = prism([(-0.16, -0.3), (0.16, -0.3), (0.0, 1.75)], -0.04, 0.04, RED).transformed(mk.rot_z(-35 + 50 * rng.random()))
    g.add("dial", needle.transformed(offset=(0, dial_y, face_z + 0.11)))
    g.add("dial", disc_z(0, dial_y, face_z + 0.13, 0.32, 0.12, GOLD, segments=8))
    g.add("snow", sk.snow_cap((0, dial_y + dial_r - 0.22, back_z), (3.0, 0.5, 0.86), rng, segments=8))

    # A candy cane at each corner with a string of lights wound around it.
    for sx, sz in ((-1, 1), (1, 1), (-1, -1), (1, -1)):
        x, z = sx * CANE_AT, sz * CANE_AT
        g.add("candy canes", candy_cane(x, z, slab_y1 - 0.05, h))
        g.add("candy canes", sk.cylinder(x, z, slab_y1, deck + 0.3, CANE_RADIUS + 0.15, (METAL, STEEL, STEEL), segments=8))
        start = rng.random() * 360
        for k in range(CANE_BULBS):
            theta = math.radians(start + k * 100)
            normal = np.array([math.cos(theta), 0.0, math.sin(theta)])
            lights.bulb(np.array([x, 1.15 + k * 0.8, z]) + CANE_RADIUS * normal, normal, CANE_BULB)

    plate_lo = (-SCALE_PLATE[0] / 2, deck, -SCALE_PLATE[2] / 2)
    plate_hi = (SCALE_PLATE[0] / 2, deck + SCALE_PLATE[1], SCALE_PLATE[2] / 2)
    half = CANE_RADIUS + 0.03
    boxes = [
        ("Foot", (-w / 2, 0, -d / 2), (w / 2, deck, d / 2), [], SOLID),
        ("Dial", (-dial_r, deck, -d / 2), (dial_r, dial_y + dial_r, back_z + 0.5), [], SOLID),
    ]
    for name, sx, sz in (("CaneFrontLeft", -1, 1), ("CaneFrontRight", 1, 1), ("CaneBackLeft", -1, -1), ("CaneBackRight", 1, -1)):
        x, z = sx * CANE_AT, sz * CANE_AT
        boxes.append((name, (x - half, deck, z - half), (x + half, h, z + half), [], SOLID))
    boxes.append(("ScalePlate", plate_lo, plate_hi, ["ScalePlate"], VOLUME))
    # The MAX arrow (ADR 0002) points at the middle of the sell volume.
    attachments = [("ScaleAnchor", "ScalePlate", (0.0, deck + SCALE_PLATE[1] / 2, 0.0), ["ScaleAnchor"])]
    return g.mesh(), {"boxes": boxes, "attachments": attachments, "lights": lights, "groups": g.counts}


# ---------------------------------------------------------------------------
# Upgrade stand: a Christmas market hut with snow, icicles, lights, counter props and a gold arrow
# ---------------------------------------------------------------------------

ROOF_BULB = 0.25


def shovel() -> mk.Mesh:
    """A snow shovel standing on its blade (blade faces +Z), about 2.75 high before scaling."""
    blade = sk.block((0, 0, 0), (1.0, 1.0, 0.2), (BLUE, BLUE, BLUE), bevel=0.08, exponent=0.45)
    handle = sk.tube([(0, 0.85, 0), (0, 2.6, 0)], 0.1, WOOD, segments=5)
    grip = sk.tube([(-0.3, 2.65, 0), (0.3, 2.65, 0)], 0.12, RED, segments=5)
    return sk.combine(blade, handle, grip)


def mitten(side: int) -> mk.Mesh:
    """A mitten standing on its white cuff, thumb toward `side` (+1 / -1), about 1.1 high."""
    cuff = sk.cylinder(0, 0, 0.0, 0.3, 0.3, WHITE, segments=6).transformed(np.diag([1.0, 1.0, 0.65]))
    hand = sk.blob([(0.0, 0.2), (0.3, 0.26), (0.36, 0.55), (0.33, 0.85), (0.18, 1.05), (0.0, 1.1)], GREEN, 6, sz=0.6)
    thumb = sk.blob([(0.0, 0.0), (0.12, 0.1), (0.11, 0.3), (0.0, 0.4)], GREEN, 5).transformed(mk.rot_z(-48 * side), offset=(side * 0.3, 0.38, 0.0))
    return sk.combine(cuff, hand, thumb)


def sled() -> mk.Mesh:
    """A wooden sled on red runners, front toward +X, about 2.7 long, 1.0 wide, 0.8 high."""
    parts = []
    for z in (0.42, -0.42):
        runner = [(-1.3, 0.08, z), (0.85, 0.08, z), (1.22, 0.24, z), (1.36, 0.52, z), (1.2, 0.78, z)]
        parts.append(sk.tube(runner, 0.08, RED, segments=4))
        for x in (-0.95, 0.45):
            parts.append(sk.box((x - 0.07, 0.1, z - 0.06), (x + 0.07, 0.56, z + 0.06), DARKWOOD))
    for z in (-0.34, 0.0, 0.34):
        parts.append(sk.box((-1.2, 0.56, z - 0.14), (0.8, 0.68, z + 0.14), WOOD))
    parts.append(sk.box((1.1, 0.7, -0.5), (1.24, 0.82, 0.5), DARKWOOD))
    return sk.combine(*parts)


def build_upgrade_stand(rng):
    w, h, d = UPGRADE_SIZE
    g = sk.Groups()
    lights = sk.Lights()
    base = 0.3
    g.add("body", sk.block((0, 0, 0), (w - 0.4, base, d - 0.4), (DARKWOOD, DARKWOOD, WOOD), bevel=0.08))
    counter_z, counter_d = 1.6, 2.2
    g.add("body", sk.block((0, base, counter_z), (9.0, 2.85, counter_d), (DARKWOOD, WOOD, WOOD), bevel=0.1))
    top = base + 2.85 + 0.3
    g.add("body", sk.block((0, top - 0.3, counter_z), (9.6, 0.3, 2.6), (DARKWOOD, DARKWOOD, WOOD), bevel=0.08))
    front = counter_z + counter_d / 2
    g.add("body", sk.box((-3.6, base + 0.4, front - 0.02), (3.6, top - 0.5, front + 0.08), RED))
    g.add("body", sk.box((-3.6, top - 0.62, front + 0.04), (3.6, top - 0.5, front + 0.1), WHITE))
    g.add("body", sk.box((-3.6, base + 0.4, front + 0.04), (3.6, base + 0.52, front + 0.1), WHITE))

    eave, rise, half = 6.0, 1.7, 2.5
    back_z = -2.3
    g.add("body", sk.block((0, base, back_z), (9.0, eave - base, 0.5), (DARKWOOD, DARKWOOD, WOOD), bevel=0.08))
    for x in (4.3, -4.3):
        for z in (2.3, back_z):
            g.add("body", sk.cylinder(x, z, base, eave + 0.1, 0.24, DARKWOOD, segments=6))

    # Roof with a snow cap on each slope, a fascia board along both eaves.
    roof_w = 2 * (w / 2 - ROOF_BULB * (1 + sk.Lights.SINK))
    g.add("roof and snow", sk.gable_roof((0, eave, 0.0), roof_w, 2 * half, rise, 0.3, ROOF, rng))
    fascia = d / 2 - ROOF_BULB * (1 + sk.Lights.SINK) - 0.12
    for sign in (1, -1):
        g.add("roof and snow", sk.box((-roof_w / 2 + 0.1, eave - 0.3, sign * fascia - 0.12), (roof_w / 2 - 0.1, eave + 0.12, sign * fascia + 0.12), DARKWOOD))

    # String of lights all along the roof edge: both eaves and the four sloping edges.
    eave_xs = np.linspace(-4.3, 4.3, 11)
    for x in eave_xs:
        lights.bulb((x, eave - 0.08, fascia + 0.12), (0, 0, 1), ROOF_BULB)
    for sx in (1, -1):
        # The string runs on: front eave, right edge front to back, back eave, left edge back to front.
        for s in (0.14, 0.42, 0.7, 1.0, 1.3, 1.58, 1.86)[::sx]:  # front eave .. ridge (1.0) .. back eave
            z = half * (1 - s)
            lights.bulb((sx * roof_w / 2, eave + rise * (1 - abs(1 - s)), z), (sx, 0, 0), ROOF_BULB)
        if sx == 1:
            for x in eave_xs[::-1]:
                lights.bulb((x, eave - 0.08, -fascia - 0.12), (0, 0, -1), ROOF_BULB)
    # Icicles under both eaves, between the bulbs; thick, so they do not flicker on a phone.
    mid_xs = (eave_xs[:-1] + eave_xs[1:]) / 2
    for sign in (1, -1):
        for x in mid_xs:
            length, radius = 0.45 + 0.55 * rng.random(), 0.2 + 0.06 * rng.random()
            g.add("icicles", sk.icicle(x, eave - 0.3, sign * fascia, length, radius))

    # Arrow sign on the ridge, in glowing gold on red, seen from the front and the back.
    sign_y, sign_h = eave + rise - 0.05, 2.05
    g.add("arrow sign", sk.block((0, sign_y, 0.0), (3.6, sign_h, 0.4), (DARKWOOD, DARKWOOD, DARKWOOD), bevel=0.1))
    for z_panel, z_arrow in (((0.2, 0.25), (0.25, 0.36)), ((-0.25, -0.2), (-0.36, -0.25))):
        g.add("arrow sign", sk.box((-1.5, sign_y + 0.2, z_panel[0]), (1.5, sign_y + sign_h - 0.15, z_panel[1]), RED))
        g.add("arrow sign", up_arrow(0, sign_y + 0.3, z_arrow[0], z_arrow[1], 1.7, 1.5, GLOWGOLD))
    g.add("roof and snow", sk.snow_cap((0, sign_y + sign_h - 0.03, 0.0), (3.5, h - (sign_y + sign_h - 0.03), 0.42), rng, segments=8))
    # The same arrow on the counter front.
    g.add("arrow sign", up_arrow(0, base + 0.6, front + 0.06, front + 0.2, 1.8, 1.75, GLOWGOLD))

    # On the counter: a shovel, a pair of gloves and a sled.
    g.add("props: shovel", _scaled(shovel(), 0.8).transformed(mk.rot_z(-16) @ mk.rot_x(-10), offset=(-3.3, top, 1.9)))
    g.add("props: gloves", _scaled(mitten(-1), 1.25).transformed(mk.rot_y(14), offset=(-1.55, top, 1.7)))
    g.add("props: gloves", _scaled(mitten(1), 1.25).transformed(mk.rot_y(-10), offset=(-0.45, top, 1.75)))
    g.add("props: sled", _scaled(sled(), 1.12).transformed(mk.rot_y(18), offset=(2.55, top, 1.6)))

    boxes = [
        ("Foot", (-w / 2 + 0.2, 0, -d / 2 + 0.2), (w / 2 - 0.2, top, d / 2 - 0.1), [], SOLID),
        ("Back", (-4.5, top, back_z - 0.25), (4.5, eave, back_z + 0.25), [], SOLID),
        ("Roof", (-roof_w / 2, eave - 0.3, -half), (roof_w / 2, eave + rise + 0.15, half), [], SOLID),
    ]
    attachments = [("LabelAnchor", "Foot", (0.0, h + LABEL_ABOVE, 0.0), [])]
    return g.mesh(), {"boxes": boxes, "attachments": attachments, "lights": lights, "groups": g.counts}


# ---------------------------------------------------------------------------
# Egg station: a base with a bird's nest and a string of lights. The egg is NOT part of this
# mesh (kit `eggs`, #174); the attachment EggSeat marks where its foot stands.
# ---------------------------------------------------------------------------

EGG_BULB = 0.2
EGG_BULBS = 12


def build_egg_station(rng):
    w, h, d = EGG_SIZE
    r = w / 2
    g = sk.Groups()
    lights = sk.Lights()
    top = EGG_BASE_HEIGHT
    # Base: a wooden plinth, a red drum with a gold band, a wooden lip under the nest.
    profile = [(r - 0.04, 0.0), (r, 0.06), (r, 0.3), (r - 0.1, 0.38), (1.62, 0.38), (1.62, 0.74), (1.69, 0.78), (1.69, 1.0), (1.62, 1.04), (1.62, 1.26), (1.8, 1.32), (1.8, top), (0.0, top)]
    bands = [DARKWOOD, DARKWOOD, WOOD, WOOD, RED, GOLD, GOLD, GOLD, RED, WOOD, WOOD, WOOD]
    g.add("base", mk.lathe(profile, bands, 16))
    # Snow on the plinth's ledge (a closed ring).
    ring = [(1.6, 0.36), (r - 0.06, 0.36), (r - 0.03, 0.47), (1.82, 0.6), (1.6, 0.56), (1.6, 0.36)]
    g.add("snow", mk.lathe(ring, [SNOW] * 5, 16, waves={3: (0.03, 5, rng.random() * 2 * math.pi)}))

    # Nest: 1 stud high, a hollow 2.6 wide for the egg, its floor at EGG_SEAT_Y.
    hollow = EGG_HOLLOW_RADIUS
    nest = [(0.0, top), (1.56, top), (1.78, top + 0.45), (1.7, top + 0.8), (1.52, h), (hollow + 0.04, h - 0.1), (hollow, EGG_SEAT_Y), (0.0, EGG_SEAT_Y)]
    waves = {3: (0.06, 7, rng.random() * 2 * math.pi), 5: (0.04, 5, rng.random() * 2 * math.pi)}
    g.add("nest", mk.lathe(nest, [TWIG, TWIG, STRAW, STRAW, STRAW, TWIG, STRAW], 16, phase=rng.random(), waves=waves))
    # Twigs woven into the nest wall.
    for i in range(10):
        a0 = 2 * math.pi * (i + 0.6 * rng.random()) / 10
        a1 = a0 + math.radians(30 + 14 * rng.random())
        y0, y1 = top + 0.2 + 0.6 * rng.random(), top + 0.2 + 0.6 * rng.random()
        reach = 1.86
        twig = sk.tube([(reach * math.cos(a0), y0, reach * math.sin(a0)), (reach * math.cos(a1), y1, reach * math.sin(a1))], 0.07, DARKWOOD if i % 2 else TWIG, segments=4)
        g.add("nest", twig)
    # String of lights around the nest.
    bulb_y, wall = top + 0.5, 1.775
    start = rng.random() * 2 * math.pi
    for k in range(EGG_BULBS):
        a = start + 2 * math.pi * k / EGG_BULBS
        normal = (math.cos(a), 0.0, math.sin(a))
        lights.bulb((wall * normal[0], bulb_y, wall * normal[2]), normal, EGG_BULB, segments=8)

    share = 0.85  # round shapes: the box stays inside the round edge (as in batch 1)
    boxes = [
        ("Foot", (-r * share, 0, -r * share), (r * share, top, r * share), [], SOLID),
        ("Nest", (-r * share, top, -r * share), (r * share, h, r * share), [], SOLID),
    ]
    attachments = [
        # Where the foot of the egg stands (kit `eggs`); found by name, no tag.
        ("EggSeat", "Foot", (0.0, EGG_SEAT_Y, 0.0), []),
        ("LabelAnchor", "Foot", (0.0, EGG_LABEL_Y, 0.0), []),
    ]
    return g.mesh(), {"boxes": boxes, "attachments": attachments, "lights": lights, "groups": g.counts}


# ---------------------------------------------------------------------------
# Barrier: ice-crystal pillars, a glowing curtain with snowflakes, a striped rail with lights
# and icicles, and a big gold padlock
# ---------------------------------------------------------------------------

RAIL_Y, RAIL_HALF = 17.05, 0.42
RAIL_BULB = 0.52
CURTAIN_HALF = 0.1


def _flat(tris_xy, z: float, material: int) -> mk.Mesh:
    """Flat shapes in the plane z, drawn on both faces of the curtain: the front ones face +Z,
    the mirrored ones -Z."""
    vertices, faces = [], []
    for sign in (1, -1):
        for tri in tris_xy:
            base = len(vertices)
            (ax, ay), (bx, by), (cx, cy) = tri
            ccw = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax) > 0
            vertices += [(ax, ay, sign * z), (bx, by, sign * z), (cx, cy, sign * z)]
            faces.append((base, base + 1, base + 2) if ccw == (sign > 0) else (base, base + 2, base + 1))
    return mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), material))


def _fan(points):
    return [(points[0], points[i], points[i + 1]) for i in range(1, len(points) - 1)]


def snowflake(x, y, radius, *, barbs: bool, turn: float = 0.0):
    """Triangles (2D) of a six-armed snowflake: three crossing bars with pointed ends, and on a
    big flake a pair of barbs on every arm. Thick lines, so it reads from the game camera."""
    tris = []
    half = 0.1 * radius if barbs else 0.16 * radius

    def at(angle, along, across=0.0):
        c, s = math.cos(angle), math.sin(angle)
        return (x + along * c - across * s, y + along * s + across * c)

    for k in range(3):
        a = turn + math.radians(90 + 60 * k)
        if barbs:
            outline = [at(a, -radius), at(a, -radius + half, -half), at(a, radius - half, -half), at(a, radius), at(a, radius - half, half), at(a, -radius + half, half)]
        else:
            outline = [at(a, -radius), at(a, 0, -half), at(a, radius), at(a, 0, half)]
        tris += _fan(outline)
    if barbs:
        for k in range(6):
            a = turn + math.radians(90 + 60 * k)
            for side in (1, -1):
                b = a + side * math.radians(55)
                root0, root1 = at(a, 0.42 * radius), at(a, 0.62 * radius)
                mid = at(a, 0.52 * radius)
                tip = (mid[0] + 0.36 * radius * math.cos(b), mid[1] + 0.36 * radius * math.sin(b))
                tris.append((root0, root1, tip))
    return tris


def sparkle(x, y, radius):
    """A four-pointed glint (2D triangles) for the shimmer of the padlock."""
    w = 0.22 * radius
    return _fan([(x - radius, y), (x, y - w), (x + radius, y), (x, y + w)]) + _fan([(x, y - radius), (x + w, y), (x, y + radius), (x - w, y)])


def build_barrier(rng):
    w, h, d = BARRIER_SIZE
    g = sk.Groups()
    lights = sk.Lights()
    pylon_r = d / 2  # a hexagonal crystal: two corners reach the depth of 2
    half_across = pylon_r * math.cos(math.pi / 6)
    end = w / 2 - half_across
    xs = np.linspace(-end, end, 6)
    rail_top, rail_bottom = RAIL_Y + RAIL_HALF, RAIL_Y - RAIL_HALF

    # Tall ice crystals of different heights carry the rail; each has smaller crystals leaning
    # against it and a snow mound at its foot. One of them reaches the full 20 studs.
    heights = 18.3 + 1.4 * rng.random(6)
    heights[int(rng.integers(1, 5))] = h
    for i, (x, height) in enumerate(zip(xs, heights)):
        g.add("ice crystals", sk.crystal(height, pylon_r, 6, tip=3.2, shoulder=0.42, phase=math.pi / 2).transformed(offset=(x, 0, 0)))
        sides = [1] if i == 0 else [-1] if i == len(xs) - 1 else [1, -1]
        for side in sides:
            side_h = (0.3 + 0.28 * rng.random()) * height
            small = sk.crystal(side_h, 0.62, 5, tip=1.6, phase=rng.random()).transformed(_lean(side * (0.2 + 0.14 * rng.random())), offset=(x + side * 1.0, 0, 0))
            g.add("ice crystals", small)
        mound_w = 4.2
        mound_x = x + (sides[0] * (mound_w / 2 - half_across) if len(sides) == 1 else 0.0)
        g.add("snow", sk.snow_cap((mound_x, 0.0, 0), (mound_w, 0.9, d * 0.96), rng, segments=5))
    # Shorter crystal groups in the middle of the spans (not where the padlock hangs).
    for i, (a, b) in enumerate(zip(xs[:-1], xs[1:])):
        if i == 2:
            continue
        x = (a + b) / 2 + 3.0 * (rng.random() - 0.5)
        height = 6.0 + 4.5 * rng.random()
        g.add("ice crystals", sk.crystal(height, 0.9, 6, tip=2.2, phase=math.pi / 2).transformed(offset=(x, 0, 0)))
        for side in (1, -1):
            small = sk.crystal((0.45 + 0.25 * rng.random()) * height, 0.55, 5, tip=1.3, phase=rng.random())
            g.add("ice crystals", small.transformed(_lean(side * (0.24 + 0.14 * rng.random())), offset=(x + side * 0.9, 0, 0)))

    # Glowing curtain between the crystals, with a snowflake pattern on both faces.
    flake_z = CURTAIN_HALF + 0.04
    for i, (a, b) in enumerate(zip(xs[:-1], xs[1:])):
        g.add("curtain", sk.box((a, 0.0, -CURTAIN_HALF), (b, rail_bottom + 0.1, CURTAIN_HALF), GLOW))
        span = b - a
        if i != 2:
            for share, y in ((0.27, 11.6 + 1.2 * rng.random()), (0.73, 9.4 + 1.2 * rng.random())):
                tris = snowflake(a + share * span, y, 2.9, barbs=True, turn=math.radians(30) * rng.random())
                g.add("snowflakes", _flat(tris, flake_z, FLAKE))
            small = ((0.12, 6.2), (0.45, 14.3), (0.55, 4.6), (0.9, 13.6))
        else:
            small = ((0.12, 11.0), (0.2, 4.4), (0.82, 4.9), (0.88, 12.2))
        for share, y in small:
            tris = snowflake(a + share * span, y + 0.8 * rng.random(), 1.25, barbs=False, turn=math.radians(30) * rng.random())
            g.add("snowflakes", _flat(tris, flake_z, FLAKE))

    # Red and white rail with snow on top.
    stripes = 30
    rail_points = [(x, RAIL_Y, 0.0) for x in np.linspace(-end, end, stripes + 1)]
    g.add("rail", sk.striped_tube(rail_points, RAIL_HALF * math.sqrt(2), lambda i, j, half: RED if i % 2 == 0 else WHITE, 4, phase=math.pi / 4))
    snow_xs = np.linspace(-end, end, 21)
    vertices, faces = [], []
    for x in snow_xs:
        rise = 0.2 + 0.16 * rng.random()
        vertices += [(x, rail_top - 0.03, -RAIL_HALF * 0.98), (x, rail_top + rise, -0.22), (x, rail_top + rise, 0.22), (x, rail_top - 0.03, RAIL_HALF * 0.98)]
    for i in range(len(snow_xs) - 1):
        p, q = 4 * i, 4 * (i + 1)
        for k in range(3):
            faces += [(p + k, p + k + 1, q + k + 1), (p + k, q + k + 1, q + k)]
    snow = sk.outward_from(mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), SNOW)), (0.0, rail_top - 5.0, 0.0))
    g.add("snow", snow)

    # String of lights wound around the rail: front, top, back; the fourth place of each turn is
    # the underside, where the icicles hang.
    step = 3.0
    places = int((2 * end) // step)
    first = -step * places / 2
    for k in range(places + 1):
        x = first + k * step
        if np.abs(xs - x).min() < pylon_r + RAIL_BULB:
            continue  # a crystal stands here
        turn = k % 4
        if turn == 0:
            lights.bulb((x, RAIL_Y, RAIL_HALF), (0, 0, 1), RAIL_BULB)
        elif turn == 1:
            lights.bulb((x, rail_top + 0.12, 0.0), (0, 1, 0), RAIL_BULB)
        elif turn == 2:
            lights.bulb((x, RAIL_Y, -RAIL_HALF), (0, 0, -1), RAIL_BULB)
    # Icicles on the rail: thick, of different lengths.
    icicle_step = 4.5
    count = int((2 * end) // icicle_step)
    for k in range(count + 1):
        x = -icicle_step * count / 2 + k * icicle_step + 0.8 * (rng.random() - 0.5)
        if np.abs(xs - x).min() < pylon_r + 0.5 or abs(x) < 2.4:
            continue
        length, radius = 1.8 + 1.8 * rng.random(), 0.42 + 0.12 * rng.random()
        g.add("icicles", sk.icicle(x, rail_bottom + 0.02, 0.0, length, radius, segments=4))

    # A big padlock in shimmering gold in the middle: closed until code opens the zone.
    lock_y, lock_w, lock_h, lock_d = 6.3, 6.6, 5.0, 1.5
    # The body is a soft-cornered slab laid on its back and stood up, so its front is flat.
    body = sk.block((0, 0, 0), (lock_w, lock_d, lock_h), (GOLD, GOLD, GOLD), bevel=0.3, segments=12, exponent=0.4)
    g.add("padlock", body.transformed(mk.rot_x(90), offset=(0, lock_y + lock_h / 2, -lock_d / 2)))
    sx, sy = 1.95, lock_y + lock_h - 0.3
    shackle = [(-sx, sy, 0.0), (-sx, sy + 1.7, 0.0)]
    shackle += [(sx * math.cos(a), sy + 1.7 + 1.95 * math.sin(a), 0.0) for a in np.linspace(math.pi, 0, 8)[1:-1]]
    shackle += [(sx, sy + 1.7, 0.0), (sx, sy, 0.0)]
    g.add("padlock", sk.tube(shackle, 0.45, GOLD, segments=6))
    g.add("padlock", disc_z(0, lock_y + 3.0, 0.0, 0.75, lock_d + 0.14, DARK, segments=8))
    g.add("padlock", sk.box((-0.26, lock_y + 1.1, -lock_d / 2 - 0.07), (0.26, lock_y + 2.9, lock_d / 2 + 0.07), DARK))
    glints = sparkle(-2.0, lock_y + lock_h - 1.2, 0.8) + sparkle(2.1, lock_y + 1.3, 0.55)
    g.add("padlock", _flat(glints, lock_d / 2 + 0.03, FLAKE))

    boxes = [("Foot", (-w / 2, 0, -d / 2), (w / 2, h, d / 2), [], SOLID)]
    attachments = [("LabelAnchor", "Foot", (0.0, h + LABEL_ABOVE, 0.0), [])]
    return g.mesh(), {"boxes": boxes, "attachments": attachments, "lights": lights, "groups": g.counts}


# ---------------------------------------------------------------------------
# Templates (issue #144)
# ---------------------------------------------------------------------------

# part, role, size (x, y, z), budget, model tags, mesh builder or None, seed or None,
# mesh transparency (Barrier: "half transparent", issue #144)
STATIONS = [
    ("Scale", "station shell: kitchen scale with sell plate and four candy-cane pillars (not a tagged Model)", SCALE_SIZE, 3000, [], build_scale, 14410, None),
    ("UpgradeStand", "station shell: upgrade stand (Christmas market hut)", UPGRADE_SIZE, 3000, ["UpgradeStand"], build_upgrade_stand, 14420, None),
    ("EggStation", "station shell: base and nest of the egg station (zones 1 and 5); the egg is a template of kit eggs", EGG_SIZE, 3000, ["EggStation"], build_egg_station, 14430, None),
    ("Barrier", "station shell: half transparent, glowing gate (7.6)", BARRIER_SIZE, 3000, ["Barrier"], build_barrier, 14440, 0.5),
    ("FindPointMarker", "marker, no mesh: FindPoint attachment in an invisible foot", MARKER_FOOT, 0, [], None, None, None),
]


def marker_meta():
    w, h, d = MARKER_FOOT
    boxes = [("Foot", (-w / 2, 0, -d / 2), (w / 2, h, d / 2), [], MARKER)]
    # The find lies on the ground: the point is the underside of the foot.
    attachments = [("FindPoint", "Foot", (0.0, 0.0, 0.0), ["FindPoint"])]
    return {"boxes": boxes, "attachments": attachments}
