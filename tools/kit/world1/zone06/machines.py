"""The three machines of set zone06 of the world1 kit (issue #146): snow cannon, snow groomer
and lift mast. Built in studs, Y up, front +Z; generate.py scales each to the height of the issue.

No machine copies a real product: no name, no logo, no lettering, no type plate. Shapes are the
generic ones of their kind (a fan barrel on a stand, a tracked vehicle with a blade, a tube mast
with a cross arm and rope wheels).

Each builder returns (mesh, meta). meta["boxes"] are the contact boxes as (name, lo, hi) in
builder units, the first being the foot; meta["look"] says what tells the seeds apart.
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
import shapes as sh
from meshkit import RED, ROCK, SNOW
from shapes import BEACON, GLASS, HOLLOW, LAMP, RUBBER, STEEL

CANNON_HEIGHT = 10.0
GROOMER_HEIGHT = 7.5
GROOMER_LENGTH = 13.0  # issue #146: about 2.6 C long at scale 1
MAST_HEIGHT = 20.0


def bounds(mesh: mk.Mesh):
    return mesh.vertices.min(axis=0), mesh.vertices.max(axis=0)


# ---------------------------------------------------------------------------
# Snow cannon
# ---------------------------------------------------------------------------


def cannon_head(rng, body, ring, elevation):
    """The fan barrel, pointing along +Z and up by `elevation`, around its pivot at the origin,
    in the yoke that carries it. Returns (mesh, the barrel's points)."""
    radius = 1.75
    profile = [
        (0.0, -1.95),  # back: the dark grille, set in
        (1.35, -1.95),
        (1.55, -2.30),  # intake bell
        (1.80, -2.12),
        (1.60, -1.50),
        (radius, -0.95),
        (radius, 0.25),
        (radius, 0.80),  # one white band around the barrel
        (radius, 1.62),
        (1.93, 1.74),  # nozzle ring
        (1.93, 2.20),
        (1.72, 2.30),
        (1.48, 1.95),  # front: the dark mouth, set in
        (0.0, 1.95),
    ]
    bands = [HOLLOW, STEEL, STEEL, body, body, body, SNOW, body, ring, ring, ring, HOLLOW, HOLLOW]
    barrel = mk.lathe(profile, bands, 10, phase=math.pi / 10)
    hub = mk.lathe([(0.0, 1.95), (0.55, 1.95), (0.32, 2.24), (0.0, 2.30)], [ring] * 3, 6)
    barrel = barrel.add(hub)
    # A guard cross over the mouth.
    barrel = barrel.add(sh.beam((-1.5, 2.06, 0.0), (1.5, 2.06, 0.0), 0.16, 0.26, STEEL))
    barrel = barrel.add(sh.beam((0.0, 2.06, -1.5), (0.0, 2.06, 1.5), 0.26, 0.16, STEEL))
    # Nozzles: eight small studs on the ring.
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        stud = mk.lathe([(0.0, 0.0), (0.15, 0.0), (0.0, 0.22)], [LAMP, LAMP], 4, phase=a)
        barrel = barrel.add(stud.transformed(offset=(1.82 * math.cos(a), 2.25, 1.82 * math.sin(a))))
    tilt = mk.rot_x(90.0 - elevation)  # the lathe axis (Y) becomes the barrel axis
    barrel = barrel.transformed(tilt)
    # Snow lies on the back half of the barrel, where it is flattest.
    up = np.array([0.0, math.cos(math.radians(elevation)), -math.sin(math.radians(elevation))])
    along = np.array([0.0, math.sin(math.radians(elevation)), math.cos(math.radians(elevation))])
    cap = sh.snow_cap(rng, 2.3 + 0.3 * rng.random(), 2.5 + 0.4 * rng.random(), 0.55)
    barrel = barrel.add(cap.transformed(mk.rot_x(-elevation), offset=up * (radius - 0.16) - along * (0.35 + 0.3 * rng.random())))
    # The yoke: two arms and a cross bar under the barrel, round caps on the pivots.
    arm_x = radius + 0.14
    yoke = sh.box((-arm_x - 0.5, -2.75, -0.6), (arm_x + 0.5, -2.20, 0.6), STEEL)
    for side in (-1.0, 1.0):
        lo, hi = sorted((side * arm_x, side * (arm_x + 0.5)))
        yoke = yoke.add(sh.box((lo, -2.25, -0.5), (hi, 0.5, 0.5), STEEL))
        yoke = yoke.add(sh.wheel(0.56, 0.24, 8, STEEL, ring).transformed(offset=(side * (arm_x + 0.56), 0.0, 0.0)))
    return barrel.add(yoke), barrel.vertices.copy()


def hydrant_and_hose(rng, side, target):
    """A small hydrant in the snow and the hose that runs from it to the stand."""
    spot = np.array([side * (2.5 + 0.3 * rng.random()), 0.0, 1.0 + 0.5 * rng.random()])
    hydrant = mk.lathe(
        [(0.0, 0.0), (0.36, 0.0), (0.36, 0.95), (0.50, 1.02), (0.32, 1.36), (0.0, 1.42)],
        [RED, RED, RED, SNOW, SNOW],
        7,
        phase=rng.random(),
    )
    mesh = hydrant.transformed(offset=spot)
    target = np.asarray(target, dtype=np.float64)
    low = np.array([spot[0] * 0.55, 0.16, spot[2] * 0.35])
    points = [spot + np.array([-side * 0.3, 0.62, 0.0]), spot * 0.82 + np.array([0.0, 0.16, 0.0]), low, target]
    for start, end in zip(points, points[1:]):
        mesh = mesh.add(sh.tube(start, end, 0.21, 6, RUBBER))
    return mesh


def build_snow_cannon(rng):
    """A fan snow cannon: a wide barrel with a nozzle ring, tilted up and pointing to the front
    (+Z), in a yoke on a turntable. One seed stands it on a tube tower with a footing, the other
    on a tripod. A hydrant with a hose stands beside it; snow lies on barrel and footing."""
    tripod = rng.random() < 0.5
    body, ring = (ROCK, RED) if tripod else (RED, ROCK)
    elevation = 22.0 + 10.0 * rng.random()
    head, barrel = cannon_head(rng, body, ring, elevation)
    yaw = mk.rot_y((rng.random() - 0.5) * 24.0)
    head, barrel = head.transformed(yaw), barrel @ yaw.T
    pivot_y = CANNON_HEIGHT - barrel[:, 1].max()
    head = head.transformed(offset=(0.0, pivot_y, 0.0))
    deck = pivot_y - 2.75  # underside of the yoke
    table = mk.lathe([(0.0, deck - 0.5), (1.2, deck - 0.5), (1.2, deck), (0.0, deck)], [STEEL] * 3, 8)
    stand = table
    top = deck - 0.5
    side = 1.0 if rng.random() < 0.5 else -1.0
    if tripod:
        stand = stand.add(mk.lathe([(0.0, top - 1.7), (0.5, top - 1.7), (0.72, top - 0.2), (0.72, top), (0.0, top)], [STEEL] * 4, 8))
        feet = []
        for k in range(3):
            a = math.radians(270.0 + 120.0 * k)  # one leg to the back, two to the front
            foot = np.array([2.6 * math.cos(a), 0.0, 2.6 * math.sin(a)])
            feet.append(foot)
            start = np.array([0.35 * math.cos(a), top - 0.9, 0.35 * math.sin(a)])
            stand = stand.add(sh.tube(start, foot + (0.0, 0.2, 0.0), 0.36, 6, STEEL, end_radius=0.28))
            stand = stand.add(mk.lathe([(0.0, 0.0), (0.7, 0.0), (0.62, 0.3), (0.0, 0.3)], [ROCK] * 3, 8).transformed(offset=foot))
        for k in range(3):
            a, b = feet[k] * 0.55 + (0.0, 1.9, 0.0), feet[(k + 1) % 3] * 0.55 + (0.0, 1.9, 0.0)
            stand = stand.add(sh.beam(a, b, 0.3, 0.3, STEEL))
        box_lo, box_hi = (-0.5, top - 3.0, -1.0), (0.5, top - 1.75, -0.45)
        hose_to = (side * 0.3, top - 2.6, -0.5)
        reach = 2.6 * 0.82
        foot_box = ("Foot", (-reach, 0.0, -reach), (reach, deck, reach * 0.75))
    else:
        footing = sh.soft_block((3.4, 0.6, 3.4), ROCK, top=SNOW, bevel=0.22)
        column = mk.lathe(
            [(0.0, 0.4), (0.66, 0.4), (0.54, top - 0.4), (0.9, top - 0.3), (0.9, top), (0.0, top)],
            [STEEL] * 5,
            8,
            phase=math.pi / 8,
        )
        stand = stand.add(footing).add(column)
        for sx in (-1.0, 1.0):
            for sz in (-1.0, 1.0):
                stand = stand.add(sh.beam((sx * 1.3, 0.5, sz * 1.3), (sx * 0.3, 0.62 * top, sz * 0.3), 0.38, 0.38, STEEL))
        box_lo, box_hi = (-0.48, 0.45 * top, -1.25), (0.48, 0.45 * top + 1.3, -0.5)
        hose_to = (side * 0.45, 1.0, 0.3)
        foot_box = ("Foot", (-1.7, 0.0, -1.7), (1.7, deck, 1.7))
    # Control box on the back of the stand, with snow on it.
    stand = stand.add(sh.box(box_lo, box_hi, body))
    lid = sh.snow_cap(rng, box_hi[0] - box_lo[0] + 0.1, box_hi[2] - box_lo[2] + 0.1, 0.24)
    stand = stand.add(lid.transformed(offset=(0.0, box_hi[1] - 0.03, (box_lo[2] + box_hi[2]) / 2)))
    stand = stand.add(hydrant_and_hose(rng, side, hose_to))
    drift = sh.snow_mound(rng, 1.9 + 0.3 * rng.random(), 1.5 + 0.3 * rng.random(), 0.55, 10, noise_amp=0.07)
    stand = stand.add(drift.transformed(offset=(-side * 1.5, 0.0, -1.2 - 0.4 * rng.random())))
    mesh = sh.on_ground(stand).add(head)
    lo, hi = barrel.min(axis=0), barrel.max(axis=0)
    boxes = [foot_box, ("Barrel", (lo[0], deck, lo[2]), (hi[0], CANNON_HEIGHT, hi[2]))]
    look = ("grey barrel with a red ring on a tripod" if tripod else "red barrel with a grey ring on a tube tower") + f", barrel {elevation:.0f} deg up"
    return mesh, {"boxes": boxes, "look": look, "mouth": (yaw @ np.array([0.0, 0.0, 1.0])).tolist()}


# ---------------------------------------------------------------------------
# Snow groomer
# ---------------------------------------------------------------------------

TRACK_HALF = 3.7  # outer edge of the tracks (x)
TRACK_WIDTH = 1.5
TRACK_TOP = 2.45
# The track seen from the side as (z, y): flat on the snow, slanted up at both ends.
TRACK_END = 4.8
TRACK_OUTLINE = [(-4.0, 0.0), (4.0, 0.0), (TRACK_END, 0.85), (4.7, 1.85), (4.05, TRACK_TOP), (-4.05, TRACK_TOP), (-4.7, 1.85), (-TRACK_END, 0.85)]
# The cab as rings (y, half width, back z, front z): the nose bulges, the windscreen slants back.
CAB = [(2.5, 2.70, -0.5, 3.70), (3.9, 2.75, -0.5, 4.00), (4.3, 2.70, -0.5, 3.88), (6.2, 2.30, -0.2, 2.90), (6.5, 2.08, -0.05, 2.62)]


def cab_point(segment, across, up, face):
    """A point on a cab face between ring `segment` and the next: `up` 0..1 between the rings,
    `across` 0..1 along the face. face: "front", "back", or -1 / 1 for a side."""
    lower, upper = np.array(CAB[segment]), np.array(CAB[segment + 1])
    y, half, back, front = lower + (upper - lower) * up
    if face == "front":
        return (half * (2 * across - 1), y, front)
    if face == "back":
        return (half * (2 * across - 1), y, back)
    return (face * half, y, back + (front - back) * across)


def cab_panel(segment, across, up, face, material, thickness=0.07):
    (a0, a1), (u0, u1) = across, up
    corners = [cab_point(segment, a, u, face) for a, u in ((a0, u0), (a1, u0), (a1, u1), (a0, u1))]
    outward = {"front": (0.0, 0.2, 1.0), "back": (0.0, 0.0, -1.0)}.get(face, (face, 0.0, 0.0))
    return sh.panel(corners, thickness, material, outward)


def build_snow_groomer(rng):
    """A snow groomer: two wide tracks with wheels and cleats, a red body with a white belt, a
    glazed cab at the front, a curved blade before it (+Z) and a tiller behind. Lamps, warning
    lights and an exhaust pipe; snow on roof, deck and tracks. One seed carries blade and
    tiller low and has two warning lights, the other carries both raised and has a light bar."""
    raised = rng.random() < 0.5
    body = RED
    mesh = mk.Mesh()
    for side in (-1.0, 1.0):
        inner, outer = sorted((side * (TRACK_HALF - TRACK_WIDTH), side * TRACK_HALF))
        mesh = mesh.add(sh.side_prism(TRACK_OUTLINE, inner, outer, RUBBER))
        for z in (-3.3, -1.1, 1.1, 3.3):
            mesh = mesh.add(sh.wheel(1.0, 0.5, 8, STEEL, ROCK).transformed(offset=(side * (TRACK_HALF - 0.08), 1.12, z)))
        shift = 0.5 * rng.random()
        for z in np.linspace(-0.3, 3.5, 5) - shift:
            mesh = mesh.add(sh.box((inner - 0.07, TRACK_TOP - 0.05, z - 0.17), (outer + 0.07, TRACK_TOP + 0.17, z + 0.17), ROCK))
        for z, y in ((4.38, 2.12), (-4.38, 2.12)):
            mesh = mesh.add(sh.box((inner - 0.07, y - 0.1, z - 0.2), (outer + 0.07, y + 0.2, z + 0.2), ROCK))
        # Snow thrown up onto the back of the track.
        cap = sh.snow_cap(rng, TRACK_WIDTH * 0.95, 2.0 + 0.5 * rng.random(), 0.34)
        mesh = mesh.add(cap.transformed(offset=(side * (TRACK_HALF - TRACK_WIDTH / 2), TRACK_TOP - 0.04, -2.6 - 0.3 * rng.random())))
    mesh = mesh.add(sh.box((-2.25, 0.75, -4.3), (2.25, 2.6, 4.3), STEEL))
    # Engine deck behind the cab.
    deck_top = 4.3
    deck = [(-4.4, 2.5), (-0.5, 2.5), (-0.5, deck_top), (-3.6, deck_top), (-4.4, 3.6)]
    mesh = mesh.add(sh.side_prism(deck, -2.7, 2.7, body))
    cap = sh.snow_cap(rng, 4.2 + 0.4 * rng.random(), 2.3 + 0.3 * rng.random(), 0.42)
    mesh = mesh.add(cap.transformed(offset=((rng.random() - 0.5) * 0.4, deck_top - 0.04, -2.2)))
    pipe_x = -1.95 if rng.random() < 0.5 else 1.95
    mesh = mesh.add(sh.tube((pipe_x, deck_top - 0.2, -0.95), (pipe_x, 6.3, -0.95), 0.26, 6, STEEL))
    mesh = mesh.add(sh.tube((pipe_x, 6.3, -0.95), (pipe_x, 6.62, -1.3), 0.26, 6, STEEL, end_radius=0.2))
    # Cab: red below, a white belt, the glazed part above it.
    rings = [[(-h, y, b), (h, y, b), (h, y, f), (-h, y, f)] for y, h, b, f in CAB]
    mesh = mesh.add(sh.loft(rings, [body, SNOW, body, body]))
    for across in ((0.06, 0.48), (0.52, 0.94)):
        mesh = mesh.add(cab_panel(2, across, (0.10, 0.90), "front", GLASS))
    for side in (-1.0, 1.0):
        mesh = mesh.add(cab_panel(2, (0.10, 0.56), (0.12, 0.88), side, GLASS))
        mesh = mesh.add(cab_panel(2, (0.62, 0.93), (0.12, 0.88), side, GLASS))
        mesh = mesh.add(cab_panel(0, (0.5 + side * 0.24, 0.5 + side * 0.42), (0.42, 0.82), "front", LAMP, 0.1))
        lo, hi = sorted((side * 2.6, side * 3.2))
        mesh = mesh.add(sh.box((lo, 4.75, 3.25), (hi, 5.55, 3.45), STEEL))  # mirror
        lo, hi = sorted((side * 0.9, side * 1.6))
        mesh = mesh.add(sh.box((lo, 6.2, 2.72), (hi, 6.52, 3.02), LAMP))  # work lamp over the screen
    mesh = mesh.add(cab_panel(2, (0.16, 0.84), (0.2, 0.85), "back", GLASS))
    mesh = mesh.add(cab_panel(0, (0.33, 0.67), (0.38, 0.86), "front", STEEL, 0.1))  # radiator grille
    roof = CAB[-1]
    roof_snow = 0.5 + 0.1 * rng.random()
    cap = sh.snow_cap(rng, 2 * roof[1] * 0.98, (roof[3] - roof[2]) * 0.98, roof_snow)
    mesh = mesh.add(cap.transformed(offset=(0.0, roof[0] - 0.03, (roof[2] + roof[3]) / 2)))
    # Warning lights stand out of the snow on the roof and are the highest point.
    spots = [(0.0, 0.5)] if raised else [(-1.25, 0.45), (1.25, 0.45)]
    if raised:
        mesh = mesh.add(sh.box((-1.3, roof[0], 0.32), (1.3, GROOMER_HEIGHT - 0.42, 0.68), STEEL))
    for x, z in spots:
        light = mk.lathe([(0.0, 0.0), (0.3, 0.0), (0.3, 0.22), (0.25, 0.9), (0.0, 1.0)], [STEEL, STEEL, BEACON, BEACON], 6)
        mesh = mesh.add(light.transformed(offset=(x, GROOMER_HEIGHT - 1.0, z)))
    # Blade: a curved plate with side wings on two push arms.
    lift = 1.0 + 0.2 * rng.random() if raised else 0.12
    blade_half = 4.2
    blade = sh.plank([(0.0, 0.5), (0.55, 0.16), (1.25, 0.0), (1.95, 0.18), (2.5, 0.62)], 2 * blade_half, 0.3, ROCK)
    for side in (-1.0, 1.0):
        lo, hi = sorted((side * (blade_half - 0.12), side * (blade_half + 0.2)))
        blade = blade.add(sh.box((lo, 0.0, -0.1), (hi, 2.55, 0.95), body))
    blade_cap = sh.snow_cap(rng, 3.0 + 2.0 * rng.random(), 0.7, 0.3)
    blade = blade.add(blade_cap.transformed(offset=((rng.random() - 0.5) * 3.0, 2.42, 0.5)))
    blade_z = TRACK_END + 0.2
    blade = blade.transformed(offset=(0.0, lift, blade_z))
    mesh = mesh.add(blade)
    for side in (-1.0, 1.0):
        mesh = mesh.add(sh.beam((side * 1.5, 1.6, 4.1), (side * 1.5, lift + 1.2, blade_z - 0.02), 0.5, 0.5, STEEL))
    front = bounds(blade)[1][2]
    back = front - GROOMER_LENGTH
    # Tiller: a drum housing across the back with a rubber mat trailing behind it.
    drum_z = back + 1.3
    carry = 0.7 if raised else 0.0
    tiller = sh.tube((-3.9, 0.95, drum_z), (3.9, 0.95, drum_z), 0.88, 8, body, phase=math.pi / 8)
    tiller = tiller.add(sh.box((-3.9, 0.06, back), (3.9, 0.34, drum_z - 0.4), RUBBER))
    for side in (-1.0, 1.0):
        lo, hi = sorted((side * 3.9, side * 4.1))
        tiller = tiller.add(sh.box((lo, 0.1, drum_z - 0.75), (hi, 1.7, drum_z + 0.75), STEEL))
        mesh = mesh.add(sh.beam((side * 1.6, 1.7, -4.1), (side * 1.6, 1.3 + carry, drum_z), 0.45, 0.45, STEEL))
    mesh = mesh.add(tiller.transformed(offset=(0.0, carry, 0.0)))
    boxes = [
        ("Foot", (-TRACK_HALF - 0.2, 0.0, back), (TRACK_HALF + 0.2, TRACK_TOP + 0.15, TRACK_END)),
        ("Cab", (-CAB[1][1], TRACK_TOP + 0.15, CAB[0][2]), (CAB[1][1], roof[0] + roof_snow, CAB[1][3])),
        ("Blade", (-blade_half - 0.2, 0.0, TRACK_END), (blade_half + 0.2, lift + 2.55, front)),
    ]
    look = "blade and tiller raised, light bar with one warning light" if raised else "blade and tiller low, two warning lights"
    return mesh, {"boxes": boxes, "look": look, "blade": (TRACK_END, front), "cab": (CAB[0][2], CAB[1][3])}


# ---------------------------------------------------------------------------
# Lift mast
# ---------------------------------------------------------------------------


def build_lift_mast(rng):
    """A chairlift mast: a tube mast on a footing with a red crash pad, a cross arm along X with
    a rocker of four rope wheels at each end (the rope would run along Z), a walkway with a
    rail behind the arm and a ladder on the front (+Z). No rope and no chair: they span masts."""
    footing = sh.soft_block((3.3, 0.7, 3.3), ROCK, top=SNOW, bevel=0.22)
    pad_half = 1.25
    pad = mk.lathe(
        [(0.0, 0.6), (1.0, 0.6), (1.0, 1.55), (1.0, 2.15), (1.0, 3.25), (0.9, 3.5), (0.55, 3.72), (0.0, 3.72)],
        [RED, RED, SNOW, RED, RED, SNOW, SNOW],
        8,
        phase=math.pi / 8,
        sx=pad_half / math.cos(math.pi / 8) ** 0.5,
        sz=pad_half / math.cos(math.pi / 8) ** 0.5,
        exponent=0.5,
    )
    top = 19.3
    mast = mk.lathe(
        [(0.0, 3.4), (0.78, 3.4), (0.70, 9.0), (0.86, 9.2), (0.68, 9.4), (0.60, 14.4), (0.76, 14.6), (0.58, 14.8), (0.50, top), (0.0, top)],
        [ROCK, ROCK, STEEL, STEEL, ROCK, STEEL, STEEL, ROCK, ROCK],
        8,
        phase=math.pi / 8,
    )
    mesh = footing.add(pad).add(mast)
    arm_y, arm_half = 17.5, 4.6
    arm = [(-arm_half, arm_y + 0.35), (-1.0, arm_y - 0.3), (1.0, arm_y - 0.3), (arm_half, arm_y + 0.35), (arm_half, arm_y + 0.8), (-arm_half, arm_y + 0.8)]
    mesh = mesh.add(sh.prism(arm, -0.42, 0.42, ROCK))
    arm_top = arm_y + 0.8
    for side in (-1.0, 1.0):
        mesh = mesh.add(sh.beam((side * 0.4, 15.4, 0.0), (side * 3.0, arm_y + 0.2, 0.0), 0.4, 0.4, STEEL))
        # Rocker with four rope wheels hanging under the end of the arm.
        x = side * (arm_half - 0.35)
        mesh = mesh.add(sh.box((x - 0.22, 16.3, -0.3), (x + 0.22, arm_y + 0.4, 0.3), STEEL))
        mesh = mesh.add(sh.box((x - 0.2, 16.1, -2.6), (x + 0.2, 16.5, 2.6), STEEL))
        for z in (-1.95, -0.65, 0.65, 1.95):
            mesh = mesh.add(sh.wheel(0.58, 0.56, 8, RUBBER, RED).transformed(offset=(x, 16.0, z)))
        cap = sh.snow_cap(rng, 2.4 + 0.5 * rng.random(), 1.0, 0.36 + 0.1 * rng.random())
        mesh = mesh.add(cap.transformed(offset=(side * (2.6 + 0.3 * rng.random()), arm_top - 0.03, 0.0)))
    # Walkway behind the arm, with a rail.
    mesh = mesh.add(sh.box((-3.7, arm_top - 0.2, -1.45), (3.7, arm_top, -0.42), STEEL))
    rail_y = arm_top + 1.25
    for x in (-3.55, -1.8, 1.8, 3.55):
        mesh = mesh.add(sh.box((x - 0.14, arm_top, -1.45), (x + 0.14, rail_y, -1.17), STEEL))
    mesh = mesh.add(sh.box((-3.7, rail_y, -1.47), (3.7, rail_y + 0.28, -1.15), RED))
    mesh = mesh.add(sh.snow_cap(rng, 1.35, 1.35, 0.5).transformed(offset=(0.0, top - 0.08, 0.0)))
    # Ladder on the front, from the pad up to the arm.
    ladder_z, ladder_half = 1.05, 0.48
    low, high = 3.9, arm_y - 0.4
    for side in (-1.0, 1.0):
        mesh = mesh.add(sh.box((side * ladder_half - 0.13, low, ladder_z - 0.13), (side * ladder_half + 0.13, high, ladder_z + 0.13), STEEL))
    rungs = 9
    for k in range(rungs):
        y = low + 0.6 + (high - low - 1.2) * k / (rungs - 1)
        mesh = mesh.add(sh.box((-ladder_half, y - 0.11, ladder_z - 0.11), (ladder_half, y + 0.11, ladder_z + 0.11), STEEL))
    for y in (low + 0.3, (low + high) / 2, high - 0.3):
        mesh = mesh.add(sh.box((-0.16, y - 0.13, 0.4), (0.16, y + 0.13, ladder_z), STEEL))
    drift = sh.snow_mound(rng, 2.5 + 0.3 * rng.random(), 2.1 + 0.3 * rng.random(), 0.65, 10, noise_amp=0.07)
    angle = rng.random() * 2 * math.pi
    mesh = mesh.add(drift.transformed(offset=(1.3 * math.cos(angle), 0.0, -abs(1.3 * math.sin(angle)))))
    # One colliding box: the crash pad's footprint up to the top. A box as wide as the arm
    # would be an invisible wall 9 studs wide.
    boxes = [("Foot", (-pad_half, 0.0, -pad_half), (pad_half, MAST_HEIGHT, pad_half))]
    meta = {"boxes": boxes, "look": "tube mast, cross arm with two rockers of four rope wheels, ladder on the front", "ladder": (low, high, ladder_z)}
    return sh.on_ground(mesh), meta
