"""Generator of set zone02 of the world1 kit: the obstacles of zone 2, Tannenwald (issue #143).

    python tools/kit/world1/zone02/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png and tools/kit/world1/zone02/parts.json.
Every template comes from the fixed seed in PARTS: running it twice gives identical files. Sizes,
budgets, roles, tags and scale ranges are the ones of the issue (starting values of plan F17 / D2:
measured against the character C = 5 studs, the Look review sets the final ones). Only the shape
details (Spielraum) are chosen here. The shared code of the kit is in ../shared, the shape helpers
of this set in shapes.py.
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
from meshkit import FIR, SNOW, TRUNK, WOOD  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402

SET = "zone02"
ZONE = 2
D_ZONE = 4.94  # D(2), concept 7.3; the issue's gallery sizes are 40 % and 100 % of it
# Round shapes: a box as wide as the mesh would stick out at the corners (an invisible wall),
# so the contact boxes of round parts cover this share of the mesh width (as in zone 1).
ROUND_BOX_SHARE = 0.85
BRANCH_BOX_SHARE = 0.90  # the branch is long and flat: its box hugs it a little closer

# Issue #143, section Parts: the sizes besides the height. Builders work in studs with these.
BRANCH_LENGTH, BRANCH_HEIGHT = 5.0, 1.00  # FallenBranch: about 1 C long, 0.2 C high
BUSH_WIDTH = 4.5  # Latschenbusch: about 1.5 x as wide as high (3.00)
GROUP_HEIGHT = 7.69  # FirGroup: the tallest fir; footprint about 1.3 x height square
STAND_LEG_RADIUS = 0.30  # HuntingStand: chunky legs, thin posts flicker on phones (PR #217)


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta); meta may name boxes and points in builder units.
# ---------------------------------------------------------------------------


def build_tree_stump(rng):
    """A cut tree stump: root flares at the foot, a light cut face with a year ring, a snow cap
    that covers the cut or sits on one side of it, a little drift and sometimes a branch stub."""
    r = 0.58 + 0.06 * rng.random()
    cut = 1.02 + 0.05 * rng.random()
    roots = int(rng.integers(3, 6))
    root_phase = rng.random() * 2 * math.pi
    noise = mk.Noise(rng, 4, 2.0, 0.045)

    def radial(theta, ys):
        flare = np.clip(1.0 - ys / (0.5 * cut), 0.0, 1.0) ** 1.5
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + 0.30 * flare * (0.5 + 0.5 * np.cos(roots * theta + root_phase))

    stump = mk.lathe(
        [
            (0.0, 0.0),
            (1.18 * r, 0.0),
            (1.08 * r, 0.15),
            (1.00 * r, 0.40),
            (0.95 * r, cut - 0.07),
            (0.86 * r, cut),  # the fresh edge of the cut
            (0.58 * r, cut),
            (0.46 * r, cut),  # one dark year ring
            (0.0, cut),
        ],
        [TRUNK, TRUNK, TRUNK, TRUNK, WOOD, WOOD, TRUNK, WOOD],
        12,
        phase=rng.random() * math.pi,
        radial=radial,
    )
    full = rng.random() < 0.5
    cap_r = (1.12 if full else 0.76) * r
    lip = (0.03, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)
    cap = mk.lathe(
        [(0.0, 0.0), (0.84, 0.0), (1.0, 0.09), (0.84, 0.24), (0.45, 0.35), (0.0, 0.39)],
        [SNOW] * 5,
        10,
        phase=rng.random() * math.pi,
        sx=cap_r,
        sz=cap_r * (0.90 + 0.10 * rng.random()),
        waves={1: lip, 2: lip},
    )
    angle = rng.random() * 2 * math.pi
    shift = 0.0 if full else 0.26 * r
    cap = cap.transformed(offset=(shift * math.cos(angle), cut - 0.02, shift * math.sin(angle)))
    solid = stump.add(cap)
    # The saw did not run level: the upper half leans with the cut.
    slope = rng.normal(scale=0.07, size=2)
    share = np.clip((solid.vertices[:, 1] - 0.5 * cut) / (0.5 * cut), 0.0, 1.0)
    solid.vertices[:, 1] += share * (slope[0] * solid.vertices[:, 0] + slope[1] * solid.vertices[:, 2])

    mesh = solid
    side = angle + math.pi * (0.6 + 0.8 * rng.random())
    drift = shapes.snow_mound(rng, 0.90 + 0.12 * rng.random(), 0.74 + 0.10 * rng.random(), 0.30, 10, noise_amp=0.07)
    mesh = mesh.add(drift.transformed(mk.rot_y(math.degrees(-side)), offset=(0.72 * r * math.cos(side), 0.0, 0.72 * r * math.sin(side))))
    if rng.random() < 0.5:
        turn = side + math.pi * (0.7 + 0.6 * rng.random())
        out = np.array([math.cos(turn), 0.0, math.sin(turn)])
        start = out * 0.70 * r + np.array([0.0, 0.50, 0.0])
        mesh = mesh.add(shapes.beam(start, start + out * 0.52 + np.array([0.0, 0.24, 0.0]), 0.14, 0.12, 5, TRUNK, end=WOOD, phase=rng.random()))
    return mesh, {"solid": solid.vertices.copy()}


def build_fallen_branch(rng):
    """Built in studs along X: a fir bough broken off the trunk. The thick end is bare with a
    fresh splintered break, then come the flat stepped whorls of needles as on the firs of
    zone 1, with snow only on the side that faces up. A small side twig stands off near the break."""
    length = BRANCH_LENGTH
    bare = (0.30 + 0.05 * rng.random()) * length  # the bare part of the stem
    flat = 0.36 + 0.04 * rng.random()  # a bough is flat: thickness against width
    half_width = 1.25 + 0.10 * rng.random()
    # Built upright like a fir (the stem is the Y axis), then laid down along X.
    whorls, tiers, overlap = mk.Mesh(), 3, 1.5
    step = (length - bare) / (tiers - 1 + overlap)
    for i in range(tiers):
        y0 = bare + i * step
        y1 = length if i == tiers - 1 else y0 + overlap * step
        radius = half_width * (1.0 - 0.48 * i / (tiers - 1)) * (0.95 + 0.1 * rng.random())
        whorls = whorls.add(shapes.fir_tier(rng, radius, y0, y1, 8, i == tiers - 1, 0.04))
    side = 1 if rng.random() < 0.5 else -1
    spread = math.radians(48.0 + 14.0 * rng.random())
    out = np.array([0.0, math.cos(spread), side * math.sin(spread)])
    fork = np.array([0.0, (0.12 + 0.08 * rng.random()) * length, 0.0])
    twig = shapes.fir_tier(rng, 0.50 + 0.08 * rng.random(), 0.0, 1.05 + 0.15 * rng.random(), 6, True, 0.04)
    whorls = whorls.add(twig.transformed(shapes.align_y(out), offset=fork + out * 0.45))
    whorls.vertices[:, 0] *= flat
    stem = shapes.beam((0.0, 0.0, 0.0), (0.0, bare + 0.8 * step, 0.0), 0.24, 0.12, 6, TRUNK, start=WOOD, jag=(0.10, 3, rng.random() * 2 * math.pi), phase=rng.random())
    stem = stem.add(shapes.beam(fork, fork + out * 0.75, 0.11, 0.08, 4, TRUNK, phase=rng.random()))
    mesh = stem.add(whorls).transformed(mk.rot_z(-90.0), offset=(-length / 2, 0.0, 0.0))
    # The break lies on the ground, the bough rests on its widest whorl and bows a little.
    x = mesh.vertices[:, 0]
    rest = flat * half_width
    mesh.vertices[:, 1] += np.interp(x, [-0.5 * length, -0.5 * length + bare, 0.5 * length], [0.20, 0.92 * rest, 0.55 * rest])
    bow = (0.20 + 0.18 * rng.random()) * (1 if rng.random() < 0.5 else -1)
    mesh.vertices[:, 2] += bow * (1.0 - (x / (0.5 * length)) ** 2)
    mesh = shapes.on_ground(mesh)
    # Snow lies only where a needle band faces up.
    v = mesh.vertices[mesh.faces]
    normal = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    normal /= np.linalg.norm(normal, axis=1, keepdims=True) + 1e-12
    mesh.materials = np.where((mesh.materials == SNOW) & (normal[:, 1] < 0.15), FIR, mesh.materials)
    # The issue gives the length against the height: stretch along the branch to exactly that.
    lo, hi = shapes.bounds(mesh)
    mesh.vertices[:, 0] *= BRANCH_LENGTH * (hi[1] - lo[1]) / BRANCH_HEIGHT / (hi[0] - lo[0])
    return mesh, {}


def bush_puff(rng, radius, height, segments, lip, lean=(0.0, 0.0)) -> mk.Mesh:
    """One round head of the mountain pine: lumpy green dome with a snow cap, standing on the ground."""
    noise = mk.Noise(rng, 4, 1.8, 0.07)
    bulges = int(rng.integers(3, 6))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys / height, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + 0.07 * np.cos(bulges * theta + bulge_phase)

    wave = (0.05 * height, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)
    if lip:
        profile = [(0.0, 0.0), (0.80, 0.0), (1.0, 0.28), (0.84, 0.64), (0.89, 0.69), (0.52, 0.91), (0.0, 1.0)]
        bands, waves = [FIR, FIR, FIR, SNOW, SNOW, SNOW], {3: wave, 4: wave}
    else:
        profile = [(0.0, 0.0), (0.82, 0.0), (1.0, 0.32), (0.80, 0.68), (0.46, 0.92), (0.0, 1.0)]
        bands, waves = [FIR, FIR, FIR, SNOW, SNOW], {3: wave}
    mesh = mk.lathe([(r * radius, y * height) for r, y in profile], bands, segments, phase=rng.random() * math.pi, waves=waves, radial=radial)
    mesh.vertices[:, 0] += lean[0] * mesh.vertices[:, 1]
    mesh.vertices[:, 2] += lean[1] * mesh.vertices[:, 1]
    return mesh


def build_latschenbusch(rng):
    """Built in studs: a mountain pine. One round head in the middle sets the height, five lower
    heads lean out around it, so the bush is low and about 1.5 x as wide as high."""
    height = 3.0
    middle = bush_puff(rng, 1.08 + 0.08 * rng.random(), height, 9, True)
    middle = middle.transformed(offset=((rng.random() - 0.5) * 0.3, 0.0, -0.15 - 0.15 * rng.random()))
    mesh = middle
    count = 5
    start = rng.random() * 2 * math.pi
    for k in range(count):
        angle = start + 2 * math.pi * (k + 0.3 * (rng.random() - 0.5)) / count
        radius = 0.86 + 0.14 * rng.random()
        head_height = 1.70 + 0.65 * rng.random()
        out = np.array([math.cos(angle), math.sin(angle)])
        lean = out * (0.16 + 0.10 * rng.random())
        centre = out * np.array([0.50 * BUSH_WIDTH - radius, 0.40 * BUSH_WIDTH - radius])
        head = bush_puff(rng, radius, head_height, 7, False, lean)
        mesh = mesh.add(head.transformed(offset=(centre[0], 0.0, centre[1])))
    # The issue gives the width against the height: widen the bush to exactly that.
    lo, hi = shapes.bounds(mesh)
    wider = np.array([BUSH_WIDTH / (hi[0] - lo[0]), 1.0, BUSH_WIDTH / (hi[0] - lo[0])])
    mesh.vertices *= wider
    return mesh, {"middle": middle.vertices * wider}


# FirGroup: where the firs stand (x, z) and how tall they are (share of the tallest). The tallest
# stands at the back, the smaller ones in front of it, so all of them show from the front (+Z).
# In the group of four the smallest stands straight in front of the second, so those two can
# share one contact box without an empty corner.
GROUP_LAYOUTS = {
    3: [((0.5, -2.0), 1.00), ((-2.85, 1.9), 0.78), ((2.95, 2.5), 0.62)],
    4: [((0.2, -2.3), 1.00), ((-3.05, 0.3), 0.76), ((2.9, 1.9), 0.66), ((-2.9, 3.35), 0.47)],
}
GROUP_BOXES = {3: [("Foot", [0]), ("Second", [1]), ("Third", [2])], 4: [("Foot", [0]), ("Second", [1, 3]), ("Third", [2])]}


def build_fir_group(rng):
    """Built in studs: three or four stepped firs as in zone 1, of different heights."""
    count = 3 + int(rng.integers(0, 2))
    mirror = -1.0 if rng.random() < 0.5 else 1.0
    mesh, firs = mk.Mesh(), []
    for index, ((x, z), share) in enumerate(GROUP_LAYOUTS[count]):
        height = GROUP_HEIGHT * share * (1.0 if index == 0 else 0.96 + 0.08 * rng.random())
        slim = (share - 0.47) / 0.53  # 1 for the tallest fir, 0 for the smallest: small firs are squat
        fir = shapes.fir(
            rng,
            height,
            segments=(10 if count == 3 else 9) if index == 0 else (10 if count == 3 else 8),
            tiers=4 if index == 0 else (2 if share < 0.5 else 3),
            base_radius=(0.44 - 0.12 * slim) * (0.96 + 0.08 * rng.random()),
            trunk_radius=0.085 - 0.03 * slim,
            trunk_height=0.10 - 0.01 * slim,
            top_share=0.52 - 0.14 * slim,
            overlap=1.58,
        )
        place = np.array([mirror * (x + 0.3 * (rng.random() - 0.5)), 0.0, z + 0.3 * (rng.random() - 0.5)])
        fir = fir.transformed(offset=place)
        firs.append((place, height, *shapes.bounds(fir)))
        mesh = mesh.add(fir)
    boxes = []
    for name, members in GROUP_BOXES[count]:
        lo = np.min([firs[m][2] for m in members], axis=0)
        hi = np.max([firs[m][3] for m in members], axis=0)
        centre, half = (lo + hi) / 2, (hi - lo) / 2 * np.array([ROUND_BOX_SHARE, 1.0, ROUND_BOX_SHARE])
        boxes.append((name, centre - half, centre + half))
    return mesh, {"boxes": boxes, "firs": [(place, height) for place, height, _, _ in firs]}


def build_hunting_stand(rng):
    """Built in studs: a raised hide. Four splayed legs with rails and braces, a platform with snow
    on it, an open cabin (plank parapet, corner posts) under a snowy roof, and a ladder on the
    front (+Z)."""
    plat_top = 4.45 + 0.35 * rng.random()
    plat_thick = 0.36
    half_x, half_z = 1.70 + 0.12 * rng.random(), 1.50 + 0.12 * rng.random()
    splay = 0.42 + 0.12 * rng.random()
    leg_r = STAND_LEG_RADIUS
    parapet_h = 1.20 + 0.15 * rng.random()
    planks = 2 + int(rng.integers(0, 2))
    post_h = 2.55 + 0.20 * rng.random()  # platform to the underside of the roof
    tilted = rng.random() < 0.5  # a roof that slopes to the back, or a level tent roof

    def leg_point(sx, sz, y):
        t = (y + 0.25) / (plat_top - plat_thick + 0.25)
        foot = np.array([sx * (half_x + splay), -0.25, sz * (half_z + splay)])
        top = np.array([sx * half_x, plat_top - plat_thick, sz * half_z])
        return foot + (top - foot) * t

    legs = mk.Mesh()
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    for sx, sz in corners:
        leg = shapes.beam(leg_point(sx, sz, -0.25), leg_point(sx, sz, plat_top - plat_thick + 0.05), leg_r, leg_r * 0.86, 8, TRUNK, phase=rng.random())
        legs = legs.add(shapes.on_ground(leg))
    frame = mk.Mesh()
    rail_y = (0.40 + 0.08 * rng.random()) * plat_top
    for k in range(4):
        (ax, az), (bx, bz) = corners[k], corners[(k + 1) % 4]
        if az == 1 and bz == 1:
            continue  # the front stays open for the ladder
        frame = frame.add(shapes.beam(leg_point(ax, az, rail_y), leg_point(bx, bz, rail_y), 0.17, 0.17, 5, TRUNK, phase=rng.random()))
    for sx in (-1, 1):
        low, high = (-1, 1) if rng.random() < 0.5 else (1, -1)
        frame = frame.add(shapes.beam(leg_point(sx, low, rail_y + 0.15), leg_point(sx, high, plat_top - plat_thick - 0.35), 0.15, 0.15, 5, TRUNK, phase=rng.random()))
    back_low, back_high = (-1, 1) if rng.random() < 0.5 else (1, -1)
    frame = frame.add(shapes.beam(leg_point(back_low, -1, rail_y + 0.15), leg_point(back_high, -1, plat_top - plat_thick - 0.35), 0.15, 0.15, 5, TRUNK, phase=rng.random()))

    plat_size = np.array([2 * half_x + 1.10, plat_thick, 2 * half_z + 1.10])
    platform = shapes.slab(plat_size, WOOD, top=SNOW).transformed(offset=(0.0, plat_top - plat_thick / 2, 0.0))
    cabin_x, cabin_z = 2 * half_x + 0.25, 2 * half_z + 0.05
    cabin_back = -0.22  # the cabin sits back a little: a step in front of it for the ladder
    cabin = shapes.plank_wall((cabin_x, parapet_h, cabin_z), planks, WOOD).transformed(offset=(0.0, plat_top - 0.02, cabin_back))
    roof_y0 = plat_top + post_h
    roof_h = 1.75 + 0.20 * rng.random()
    lip = (0.05 * roof_h, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)
    roof = mk.lathe(
        [
            (0.0, roof_y0 + 0.10 * roof_h),  # underside, slightly hollow
            (0.82, roof_y0),
            (1.0, roof_y0 + 0.08 * roof_h),  # eave
            (0.88, roof_y0 + 0.26 * roof_h),  # the boards show below the snow
            (0.93, roof_y0 + 0.32 * roof_h),  # snow lip, sticks out a little
            (0.58, roof_y0 + 0.70 * roof_h),
            (0.24, roof_y0 + 0.94 * roof_h),
            (0.0, roof_y0 + roof_h),  # round top, no spike
        ],
        [TRUNK, TRUNK, WOOD, SNOW, SNOW, SNOW, SNOW],
        12,
        phase=math.pi / 12,
        sx=(cabin_x + 1.30) / 2,
        sz=(cabin_z + 1.30) / 2,
        exponent=0.5,
        waves={3: lip, 4: lip},
    ).transformed(offset=(0.0, 0.0, cabin_back))
    pitch, lift = 0.0, 0.0
    if tilted:
        pitch = 0.16 + 0.06 * rng.random()
        roof.vertices[:, 1] += pitch * (roof.vertices[:, 2] - cabin_back)
        lift = (roof_y0 - 0.10) - roof.vertices[:, 1].min()
        roof.vertices[:, 1] += lift
    for sx, sz in corners:
        foot = np.array([sx * (cabin_x / 2 - 0.34), plat_top + parapet_h - 0.10, cabin_back + sz * (cabin_z / 2 - 0.34)])
        reach = roof_y0 + 0.15 + lift + pitch * (foot[2] - cabin_back)  # a little into the roof
        cabin = cabin.add(shapes.beam(foot, np.array([foot[0], reach, foot[2]]), 0.21, 0.21, 6, TRUNK, phase=rng.random()))

    ladder = mk.Mesh()
    ladder_x = (0.35 + 0.45 * rng.random()) * (1 if rng.random() < 0.5 else -1)
    front = plat_size[2] / 2
    foot_z, top_z = front + 1.05 + 0.20 * rng.random(), front - 0.10
    top_y = plat_top + 0.95
    lean = np.array([0.0, top_y + 0.2, top_z - foot_z])
    lean = lean / np.linalg.norm(lean)
    for sx in (-1, 1):
        base = np.array([ladder_x + sx * 0.52, -0.2, foot_z])
        ladder = ladder.add(shapes.on_ground(shapes.beam(base, base + lean * ((top_y + 0.2) / lean[1]), 0.15, 0.14, 5, TRUNK, end=WOOD, phase=rng.random())))
    rungs = 5
    for k in range(rungs):
        y = 0.75 + (plat_top - 0.35 - 0.75) * k / (rungs - 1)
        middle = np.array([ladder_x, -0.2, foot_z]) + lean * ((y + 0.2) / lean[1])
        ladder = ladder.add(shapes.beam(middle - np.array([0.66, 0.0, 0.0]), middle + np.array([0.66, 0.0, 0.0]), 0.115, 0.115, 5, WOOD, phase=rng.random()))

    mesh = legs.add(frame).add(platform).add(cabin).add(roof).add(ladder)
    for sx, sz in corners:
        at = leg_point(sx, sz, 0.0)
        drift = shapes.snow_mound(rng, 0.72 + 0.2 * rng.random(), 0.66 + 0.2 * rng.random(), 0.30 + 0.1 * rng.random(), 6)
        mesh = mesh.add(drift.transformed(offset=(at[0] + sx * 0.12, 0.0, at[2] + sz * 0.12)))

    legs_lo, legs_hi = shapes.bounds(legs)
    plat_lo, plat_hi = shapes.bounds(platform)
    ladder_lo, ladder_hi = shapes.bounds(ladder)
    top = mesh.vertices[:, 1].max()
    boxes = [
        ("Foot", np.array([legs_lo[0], 0.0, legs_lo[2]]), np.array([legs_hi[0], plat_lo[1], legs_hi[2]])),
        ("Cabin", plat_lo, np.array([plat_hi[0], top, plat_hi[2]])),
        ("Ladder", np.array([ladder_lo[0], 0.0, plat_hi[2]]), np.array([ladder_hi[0], plat_lo[1], ladder_hi[2]])),
    ]
    return mesh, {"boxes": boxes, "platform": plat_top, "ladder": (ladder_lo, ladder_hi)}


# ---------------------------------------------------------------------------
# Templates (issue #143, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("TreeStump", "knock-over obstacle (cut tree stump with snow cap)", KNOCK, 1.40, 400, None, build_tree_stump, [14301, 14302]),
    ("FallenBranch", "knock-over obstacle (fallen fir branch lying in the snow, flat and wide)", KNOCK, 1.00, 400, None, build_fallen_branch, [14311, 14312]),
    ("Latschenbusch", "obstacle, fixed (mountain pine, low and about 1.5 x as wide as high)", FIXED, 3.00, 400, (1.0, 1.3), build_latschenbusch, [14321, 14322]),
    ("FirGroup", "obstacle, fixed (3-4 firs in one Model, footprint about 1.3 x height square)", FIXED, GROUP_HEIGHT, 1200, (1.0, 1.3), build_fir_group, [14331, 14333]),
    ("HuntingStand", "obstacle, fixed (wooden raised hide on four legs)", FIXED, 9.00, 1200, (1.0, 1.3), build_hunting_stand, [14341, 14342]),
]


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes with the Obstacle tag. The first is the foot (PrimaryPart)."""
    points = mesh.vertices
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #143, F14 / D2). The
        # stump's box covers stump and snow cap, not the drift beside it.
        solid = points
        share = BRANCH_BOX_SHARE
        if "solid" in meta:
            solid = mapping(meta["solid"])
            solid[:, 1] = np.clip(solid[:, 1], 0.0, height)
            share = ROUND_BOX_SHARE
        return [kit.band_box(solid, "Foot", 0.0, height, True, share, attributes={"KnockOverSize": height})]
    if "boxes" in meta:
        boxes = []
        for i, (name, lo, hi) in enumerate(meta["boxes"]):
            lo, hi = mapping([lo])[0], mapping([hi])[0]
            lo[1], hi[1] = max(0.0, lo[1]), min(height, hi[1])
            boxes.append(kit.box_entry(name, lo, hi, i == 0))
        return boxes
    # Latschenbusch: the whole bush up to half its height, above that only the middle head.
    middle = mapping(meta["middle"])
    middle[:, 1] = np.clip(middle[:, 1], 0.0, height)
    return [
        kit.band_box(points, "Foot", 0.0, 0.5 * height, True, ROUND_BOX_SHARE),
        kit.band_box(middle, "Top", 0.5 * height, height, False, ROUND_BOX_SHARE),
    ]


def part_fields(entry, meta, mapping):
    """parts.json fields only one part has: the firs of a group, the platform and ladder of a stand."""
    if "firs" in meta:
        entry["firs"] = []
        for place, fir_height in meta["firs"]:
            top = mapping([[place[0], fir_height, place[2]]])[0]
            entry["firs"].append({"height": kit.r4(min(top[1], entry["height"])), "position": [kit.r4(top[0]), kit.r4(top[2])]})
    if "platform" in meta:
        entry["platform"] = kit.r4(mapping([[0.0, meta["platform"], 0.0]])[0][1])
        lo, hi = (mapping([corner])[0] for corner in meta["ladder"])
        entry["ladder"] = {"front": kit.r4(hi[2]), "x": [kit.r4(lo[0]), kit.r4(hi[0])]}


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = kit.build_zone_templates(out, ZONE, PARTS, contact_boxes, part_fields)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [143],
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
