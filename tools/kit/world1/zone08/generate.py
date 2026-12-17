"""Generator of set zone08 of the world1 kit: the obstacles of zone 8, Gletscherzunge (issue #153).

    python tools/kit/world1/zone08/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png and tools/kit/world1/zone08/parts.json.
Every template comes from the fixed seed in PARTS: running it twice gives identical files. Sizes,
budgets, roles, tags and scale ranges are the ones of the issue (starting values of plan F17 / D2:
measured against the character C = 5 studs, the Look review sets the final ones). Only the shape
details (Spielraum) are chosen here. The shared code of the kit is in ../shared.

Ice: the shared palette has no ice colour (snow, fir, trunk, rock, wood, red). Ice is built in
the snow band, which runs from a cool blue in the shadow to white, and told apart from snow by
its shape: ice is faceted (flat-shaded, hard edges), snow is round and smooth-shaded.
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
from meshkit import RED, ROCK, SNOW, WOOD  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402

SET = "zone08"
ZONE = 8
D_ZONE = 10.58  # D(8), concept 7.3; the issue's gallery sizes are 40 % and 100 % of it
ICE = SNOW  # no ice band in the shared palette: ice is the snow band, faceted (see above)
# Round shapes: a box as wide as the mesh would stick out at the corners (an invisible wall),
# so the contact boxes of round parts cover this share of the mesh width.
ROUND_BOX_SHARE = 0.85
BLOCK_BOX_SHARE = 0.92  # the ice block is boxy: its boxes may reach further out

# SurveyPole, built in studs: a striped stake sticking out of a small ice hummock.
POLE_TOP = 3.00
POLE_RADIUS = 0.16
STRIPE = 0.50  # red and white stripes, as on a real ablation stake


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def align_y(direction) -> np.ndarray:
    """Rotation that turns the Y axis (the axis of a lathe shape) into `direction`."""
    d = np.asarray(direction, dtype=np.float64)
    d = d / np.linalg.norm(d)
    axis = np.cross([0.0, 1.0, 0.0], d)
    s, c = np.linalg.norm(axis), d[1]
    if s < 1e-9:
        return np.eye(3) if c > 0 else mk.rot_x(180)
    k = axis / s
    cross = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + s * cross + (1 - c) * (cross @ cross)


def on_ground(mesh: mk.Mesh) -> mk.Mesh:
    """Cuts everything below the ground flat: a part sunk a little stands on y = 0."""
    mesh.vertices[:, 1] = np.maximum(mesh.vertices[:, 1], 0.0)
    return mesh


def facet(mesh: mk.Mesh) -> mk.Mesh:
    """Every triangle gets its own corners, so the baked light is flat per face: hard edges
    (ice, broken rock) instead of the smooth look of snow. Same triangles, more vertices."""
    corners = mesh.vertices[mesh.faces].reshape(-1, 3)
    return mk.Mesh(corners, np.arange(len(corners)).reshape(-1, 3), mesh.materials.copy())


def snow_on_top(mesh: mk.Mesh, min_up: float, from_share: float) -> mk.Mesh:
    """Faces that look up (normal y above `min_up`) in the upper part of the mesh become snow."""
    v = mesh.vertices[mesh.faces]
    normal = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    normal /= np.linalg.norm(normal, axis=1, keepdims=True) + 1e-12
    lo, hi = mesh.vertices[:, 1].min(), mesh.vertices[:, 1].max()
    upper = v[:, :, 1].mean(axis=1) > lo + from_share * (hi - lo)
    mesh.materials = np.where((normal[:, 1] > min_up) & upper, SNOW, mesh.materials)
    return mesh


def extrude(polygon, z0, z1, material) -> mk.Mesh:
    """A flat plate: a convex polygon in the XY plane between two depths (flag, tag board)."""
    polygon = np.asarray(polygon, dtype=np.float64)
    n = len(polygon)
    vertices = [(x, y, z0) for x, y in polygon] + [(x, y, z1) for x, y in polygon]
    faces = []
    for i in range(1, n - 1):
        faces.append((n, n + i, n + i + 1))
        faces.append((0, i + 1, i))
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j))
        faces.append((i, n + j, n + i))
    return mk.orient_outward(mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), material)))


def snow_mound(rng, radius_x, radius_z, height, segments, noise_amp=0.10, material=SNOW) -> mk.Mesh:
    """A low round drift standing on the ground around the origin (smooth: snow)."""
    profile = [(0.0, 0.0), (1.0, 0.0), (0.80, 0.55), (0.42, 0.92), (0.0, 1.0)]
    noise = mk.Noise(rng, 4, 2.0, noise_amp)
    bulges = int(rng.integers(2, 5))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * np.cos(bulges * theta + bulge_phase)

    mesh = mk.lathe(profile, [material] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]))


def angular_rock(rng, size, *, segments, profile=None, noise_amp=0.16, material=ROCK) -> mk.Mesh:
    """A broken, angular stone around the origin (y from -0.5 to 0.5 of size[1]), not yet faceted.
    Few segments and strong noise per corner make it chunky rather than round."""
    if profile is None:
        profile = [(0.0, -0.5), (0.80, -0.42), (1.0, -0.12), (0.92, 0.16), (0.66, 0.38), (0.0, 0.5)]
    noise = mk.Noise(rng, 5, 2.6, noise_amp)
    jitter = 1.0 + noise_amp * (rng.random((len(profile), segments)) - 0.5)
    rows = iter(range(len(profile)))

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return (1.0 + noise(points)) * jitter[next(rows)]

    mesh = mk.lathe(profile, [material] * (len(profile) - 1), segments, phase=rng.random() * math.pi, radial=radial)
    # Tip the top a little, so no stone sits like a pot.
    tilt = rng.normal(scale=0.10, size=2)
    share = np.clip(mesh.vertices[:, 1] + 0.5, 0.0, 1.0)
    mesh.vertices[:, 0] += share * tilt[0]
    mesh.vertices[:, 2] += share * tilt[1]
    return mesh.transformed(np.diag([size[0] / 2, size[1], size[2] / 2]))


def ice_crystal(rng, radius, length, segments=6) -> mk.Mesh:
    """One ice shard along +Y from y = 0: a pointed prism with an off-centre tip, faceted later."""
    profile = [(0.0, 0.0), (radius, 0.0), (1.08 * radius, 0.42 * length), (0.62 * radius, 0.78 * length), (0.0, length)]
    jitter = 1.0 + 0.22 * (rng.random((len(profile), segments)) - 0.5)
    rows = iter(range(len(profile)))

    def radial(theta, ys):
        return jitter[next(rows)]

    mesh = mk.lathe(profile, [ICE] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    # The last vertex is the tip (pole): move it off the axis, a broken shard is never even.
    mesh.vertices[-1, 0] += (rng.random() - 0.5) * radius
    mesh.vertices[-1, 2] += (rng.random() - 0.5) * radius
    return mesh


def gravel(rng, count, ring_x, ring_z, size, start=None) -> mk.Mesh:
    """A few small stones on the ground around the origin (moraine grit)."""
    mesh = mk.Mesh()
    start = rng.random() * 2 * math.pi if start is None else start
    for k in range(count):
        a = start + 2 * math.pi * k / count + 0.6 * (rng.random() - 0.5)
        s = size * (0.7 + 0.6 * rng.random())
        stone = angular_rock(rng, (s, 0.62 * s, 0.85 * s), segments=5, noise_amp=0.20)
        stone = stone.transformed(mk.rot_y(rng.random() * 360.0), offset=(ring_x * math.cos(a), 0.18 * s, ring_z * math.sin(a)))
        mesh = mesh.add(on_ground(stone))
    return facet(mesh)


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta); meta may name the vertices the boxes cover.
# ---------------------------------------------------------------------------


def build_ice_shards(rng):
    """A group of ice shards sticking up out of the glacier: 5 or 6 faceted crystals leaning
    out from one middle, the tallest near the centre, on a small snow drift with ice chips."""
    count = 5 + int(rng.integers(0, 2))
    shards = mk.Mesh()
    start = rng.random() * 2 * math.pi
    for k in range(count):
        centre = k == 0
        a = start + 2 * math.pi * k / max(1, count - 1) + 0.5 * (rng.random() - 0.5)
        length = (1.0 if centre else 0.48 + 0.34 * rng.random()) * 2.5
        radius = (0.34 if centre else 0.20 + 0.08 * rng.random())
        lean = 0.0 if centre else 0.40 + 0.35 * rng.random()  # how far the shard leans out
        direction = np.array([math.cos(a) * lean, 1.0, math.sin(a) * lean])
        if centre:
            direction += np.array([(rng.random() - 0.5) * 0.25, 0.0, (rng.random() - 0.5) * 0.25])
        foot = np.array([0.0, -0.15, 0.0]) if centre else np.array([0.42 * math.cos(a), -0.15, 0.36 * math.sin(a)])
        crystal = ice_crystal(rng, radius, length)
        shards = shards.add(on_ground(crystal.transformed(align_y(direction), offset=foot)))
    shards = facet(shards)
    drift = snow_mound(rng, 1.05 + 0.1 * rng.random(), 0.95 + 0.1 * rng.random(), 0.32, 10, noise_amp=0.07)
    chips = mk.Mesh()
    for k in range(3):
        a = start + 0.9 + 2.1 * k + 0.4 * rng.random()
        chip = ice_crystal(rng, 0.13, 0.38, segments=4)
        turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_z(70.0 + 25.0 * rng.random())  # lying down
        chips = chips.add(on_ground(chip.transformed(turn, offset=(1.25 * math.cos(a), 0.05, 1.10 * math.sin(a)))))
    mesh = shards.add(drift).add(facet(chips))
    return mesh, {"solid": shards.vertices.copy()}


def build_moraine_stone(rng):
    """A moraine stone: an angular, broken block of rock the glacier left behind, a smaller
    stone leaning on it, grit at its foot and a little snow only on the faces that look up."""
    w = 1.30 + 0.20 * rng.random()
    main = angular_rock(
        rng,
        (w, 1.0, w * (0.78 + 0.12 * rng.random())),
        segments=9,
        profile=[(0.0, -0.5), (0.86, -0.46), (1.0, -0.20), (0.96, 0.06), (0.80, 0.28), (0.52, 0.44), (0.0, 0.5)],
    )
    main = on_ground(main.transformed(mk.rot_y(rng.random() * 360.0), offset=(0.0, 0.42, 0.0)))
    a = rng.random() * 2 * math.pi
    s = 0.55 + 0.12 * rng.random()
    side = angular_rock(rng, (s, 0.9 * s, 0.8 * s), segments=7)
    side = side.transformed(mk.rot_z(18.0 + 14.0 * rng.random()) @ mk.rot_y(rng.random() * 360.0))
    side = on_ground(side.transformed(offset=(0.60 * w * math.cos(a), 0.22, 0.50 * w * math.sin(a))))
    stones = snow_on_top(facet(main.add(side)), 0.72, 0.55)
    grit = gravel(rng, 4, 0.62 * w, 0.52 * w, 0.26, start=a + 1.2)
    return stones.add(grit), {"solid": stones.vertices.copy()}


def build_survey_pole(rng):
    """Built in studs: a glacier survey pole (ablation stake), red and white stripes, sticking out
    of a small faceted ice hummock and leaning a little where the ice melted around it. One kind
    carries a small red flag on top, the other a blank wooden tag board on its front (+Z)."""
    flag = rng.random() < 0.5
    bottom = -0.40
    profile = [(0.0, bottom), (POLE_RADIUS, bottom)]
    bands = [RED]
    y, red = 0.0, True
    stripe = STRIPE * (0.92 + 0.16 * rng.random())
    while y + stripe < POLE_TOP - 0.06:
        y += stripe
        profile.append((POLE_RADIUS, y))
        bands.append(RED if red else SNOW)
        red = not red
    profile += [(POLE_RADIUS, POLE_TOP - 0.05), (0.0, POLE_TOP)]
    bands += [RED if red else SNOW, RED if red else SNOW]
    pole = mk.lathe(profile, bands, 8, phase=math.pi / 8)

    extras = mk.Mesh()
    if flag:
        tip = POLE_TOP - 0.10
        wave = 0.10 * (rng.random() - 0.5)
        cloth = [(POLE_RADIUS * 0.6, tip), (POLE_RADIUS + 0.72, tip - 0.12 + wave), (POLE_RADIUS + 0.72, tip - 0.46 + wave), (POLE_RADIUS * 0.6, tip - 0.52)]
        extras = extras.add(extrude(cloth, -0.03, 0.03, RED))
    else:
        top = POLE_TOP - 0.55 - 0.25 * rng.random()
        board = [(-0.26, top), (0.26, top), (0.26, top - 0.34), (-0.26, top - 0.34)]
        extras = extras.add(extrude(board, POLE_RADIUS - 0.02, POLE_RADIUS + 0.06, WOOD))
    # The flag hangs to one side, by the seed; the board stays on the front.
    if flag and rng.random() < 0.5:
        extras = extras.transformed(mk.rot_y(180.0))
    lean_dir = rng.random() * 2 * math.pi
    lean = 3.0 + 5.0 * rng.random()
    tilt = mk.rot_y(math.degrees(lean_dir)) @ mk.rot_x(lean) @ mk.rot_y(-math.degrees(lean_dir))
    solid = on_ground(pole.add(extras).transformed(tilt))

    hummock = angular_rock(
        rng,
        (1.25 + 0.2 * rng.random(), 0.36, 1.10 + 0.2 * rng.random()),
        segments=8,
        profile=[(0.0, -0.5), (1.0, -0.5), (0.86, -0.05), (0.42, 0.40), (0.0, 0.5)],
        noise_amp=0.12,
        material=ICE,
    )
    hummock = facet(on_ground(hummock.transformed(offset=(0.0, 0.14, 0.0))))
    drift = snow_mound(rng, 0.85 + 0.1 * rng.random(), 0.75 + 0.1 * rng.random(), 0.16, 8, noise_amp=0.06)
    return solid.add(hummock).add(drift), {"solid": solid.vertices.copy()}


def ice_body(rng, width, depth, segments=12):
    """The block: a boxy superellipse with ledges (layers of glacier ice) and chipped corners."""
    profile = [
        (0.0, 0.0),
        (0.92, 0.0),
        (1.00, 0.06),
        (0.98, 0.29),
        (1.04, 0.34),
        (1.00, 0.57),
        (0.95, 0.61),
        (0.97, 0.84),
        (0.86, 0.95),
        (0.0, 1.0),
    ]
    jitter = 1.0 + 0.10 * (rng.random((len(profile), segments)) - 0.5)
    rows = iter(range(len(profile)))
    noise = mk.Noise(rng, 4, 2.0, 0.05)

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return (1.0 + noise(points)) * jitter[next(rows)]

    waves = {8: (0.04, int(rng.integers(2, 4)), rng.random() * 2 * math.pi)}
    body = mk.lathe(profile, [ICE] * 9, segments, phase=math.pi / segments, sx=width / 2, sz=depth / 2, exponent=0.35, waves=waves, radial=radial)
    return body


def build_ice_block(rng):
    """A glacier ice block, calved and tipped a little: boxy faceted ice with layer ledges,
    stones of the moraine frozen into it, a snow cap with a round lip on top, a broken-off
    chunk at its foot and grit around it. Its wide side looks to the front (+Z)."""
    width = 1.25 + 0.15 * rng.random()
    depth = 0.80 + 0.10 * rng.random()
    body = ice_body(rng, width, depth)
    # Stones frozen into the ice, on the mid-height corners of the body.
    stones = mk.Mesh()
    mid = body.vertices[(body.vertices[:, 1] > 0.18) & (body.vertices[:, 1] < 0.78)]
    picks = rng.choice(len(mid), size=3, replace=False)
    for index in picks:
        spot = mid[index] * np.array([0.96, 1.0, 0.96])
        s = 0.16 + 0.08 * rng.random()
        stones = stones.add(angular_rock(rng, (s, 0.7 * s, 0.8 * s), segments=5, noise_amp=0.2).transformed(mk.rot_y(rng.random() * 360.0), offset=spot))
    cap = mk.lathe(
        [(0.0, 0.90), (0.90, 0.90), (1.02, 0.95), (0.98, 1.00), (0.72, 1.07), (0.0, 1.10)],
        [SNOW] * 5,
        12,
        phase=math.pi / 12,
        sx=width / 2,
        sz=depth / 2,
        exponent=0.5,
        waves={2: (0.025, int(rng.integers(3, 6)), rng.random() * 2 * math.pi), 3: (0.02, 3, rng.random() * 2 * math.pi)},
    )
    block = facet(body.add(stones)).add(cap)
    # Calved: tipped a little to one side and turned a little, the wide side stays to the front.
    block = on_ground(block.transformed(mk.rot_y((rng.random() - 0.5) * 14.0) @ mk.rot_z((rng.random() - 0.5) * 8.0), offset=(0.0, -0.02, 0.0)))
    # A broken-off chunk at the foot, on the left or the right.
    side = -1.0 if rng.random() < 0.5 else 1.0
    s = 0.32 + 0.06 * rng.random()
    chunk = ice_body(rng, 1.1 * s, 0.9 * s, segments=8).transformed(np.diag([1.0, 1.25 * s, 1.0]))
    chunk = chunk.transformed(mk.rot_y(rng.random() * 360.0) @ mk.rot_x((rng.random() - 0.5) * 30.0))
    chunk = facet(on_ground(chunk.transformed(offset=(side * (width / 2 + 0.12), -0.04, (rng.random() - 0.3) * 0.3))))
    solid = block.add(chunk)
    grit = gravel(rng, 4, 0.62 * width, 0.70 * depth + 0.08, 0.10)
    drift = snow_mound(rng, 0.38, 0.30, 0.10, 8, noise_amp=0.05).transformed(offset=(-side * width * 0.42, 0.0, depth * 0.40))
    return solid.add(grit).add(drift), {"solid": solid.vertices.copy()}


def boulder_half(rng, width, height, depth, flat_side):
    """One rock of the erratic. `flat_side` (-1, 0, 1) cuts one side flat: the face of a split."""
    profile = [(0.0, -0.5), (0.84, -0.48), (1.0, -0.26), (1.02, -0.02), (0.92, 0.20), (0.70, 0.38), (0.36, 0.48), (0.0, 0.5)]
    rock = angular_rock(rng, (width, height, depth), segments=12, profile=profile, noise_amp=0.12)
    if flat_side:
        x = rock.vertices[:, 0] * flat_side
        rock.vertices[:, 0] = np.where(x < 0, rock.vertices[:, 0] * 0.55, rock.vertices[:, 0])
    return rock


def build_erratic_boulder(rng):
    """A large erratic boulder the glacier carried and set down: a heavy angular rock, wider than
    high, split in two by frost on one seed or with a slab leaning on it on the other. Snow on the
    faces that look up, a drift and moraine grit at the foot. Wide side to the front (+Z)."""
    split = rng.random() < 0.5
    w, d = 1.30 + 0.12 * rng.random(), 0.88 + 0.08 * rng.random()
    if split:
        gap = -0.16  # the halves overlap low down: only the frost crack at the top shows
        left = boulder_half(rng, 0.82 * w, 1.0, d, 1.0)
        right = boulder_half(rng, 0.72 * w, 0.90, 0.94 * d, -1.0)
        left = left.transformed(mk.rot_z(3.0 + 3.0 * rng.random()), offset=(0.0, 0.47, 0.0))
        right = right.transformed(mk.rot_z(-4.0 - 4.0 * rng.random()), offset=(0.0, 0.42, 0.04))
        # Placed by their split faces, measured on the rocks themselves.
        left.vertices[:, 0] -= left.vertices[:, 0].max() + gap / 2
        right.vertices[:, 0] -= right.vertices[:, 0].min() - gap / 2
        rock = on_ground(left).add(on_ground(right))
    else:
        main = on_ground(boulder_half(rng, w, 1.0, d, 0).transformed(offset=(0.0, 0.47, 0.0)))
        side = -1.0 if rng.random() < 0.5 else 1.0
        slab = angular_rock(rng, (0.42 * w, 0.55, 0.62 * d), segments=8, noise_amp=0.14)
        slab = slab.transformed(mk.rot_z(side * (24.0 + 8.0 * rng.random())), offset=(side * 0.50 * w, 0.24, 0.10 * d))
        rock = main.add(on_ground(slab))
    rock = snow_on_top(facet(rock.transformed(mk.rot_y((rng.random() - 0.5) * 16.0))), 0.62, 0.50)
    drift = snow_mound(rng, 0.50 * w, 0.56 * d, 0.12, 14, noise_amp=0.06).transformed(offset=(0.0, 0.0, 0.06 * d))
    grit = gravel(rng, 5, 0.58 * w, 0.62 * d, 0.10)
    return rock.add(drift).add(grit), {"solid": rock.vertices.copy()}


# ---------------------------------------------------------------------------
# Templates (issue #153, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("IceShards", "knock-over obstacle (group of ice shards sticking up)", KNOCK, 2.50, 400, None, build_ice_shards, [15301, 15302]),
    ("MoraineStone", "knock-over obstacle (moraine stone)", KNOCK, 2.00, 400, None, build_moraine_stone, [15311, 15312]),
    ("SurveyPole", "knock-over obstacle (glacier survey pole)", KNOCK, 3.00, 400, None, build_survey_pole, [15321, 15323]),
    ("IceBlock", "obstacle, fixed (glacier ice block)", FIXED, 8.00, 1200, (1.0, 1.3), build_ice_block, [15331, 15332]),
    ("ErraticBoulder", "obstacle, fixed (large erratic boulder on the ice)", FIXED, 10.00, 1200, (1.0, 1.3), build_erratic_boulder, [15341, 15343]),
]


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes with the Obstacle tag. The first is the foot (PrimaryPart). They cover the
    solid part only (shards, stones, pole, block, boulder): drifts and grit on the ground are no wall."""
    solid = mapping(meta["solid"])
    solid[:, 1] = np.clip(solid[:, 1], 0.0, height)
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #153, F14 / D2).
        share = 1.0 if part == "SurveyPole" else ROUND_BOX_SHARE
        return [kit.band_box(solid, "Foot", 0.0, height, True, share, attributes={"KnockOverSize": height})]
    share = BLOCK_BOX_SHARE if part == "IceBlock" else ROUND_BOX_SHARE
    return [
        kit.band_box(solid, "Foot", 0.0, 0.34 * height, True, share),
        kit.band_box(solid, "Middle", 0.34 * height, 0.68 * height, False, share),
        kit.band_box(solid, "Top", 0.68 * height, height, False, share),
    ]


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = kit.build_zone_templates(out, ZONE, PARTS, contact_boxes)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [153],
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
