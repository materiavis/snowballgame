"""Generator of set zone07 of the world1 kit: the obstacles of zone 7, Lawinenhang (issue #152).

    python tools/kit/world1/zone07/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png and tools/kit/world1/zone07/parts.json.
Every template comes from the fixed seed in PARTS: running it twice gives identical files. Sizes,
budgets, roles, tags and scale ranges are the ones of the issue (starting values of plan F17 / D2:
measured against the character C = 5 studs, the Look review sets the final ones). Only the shape
details (Spielraum) are chosen here. The shared code of the kit is in ../shared.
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
from meshkit import FIR, RED, ROCK, SNOW, TRUNK, WOOD  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402

SET = "zone07"
ZONE = 7
D_ZONE = 9.64  # D(7), concept 7.3; the issue's gallery sizes are 40 % and 100 % of it
# Round shapes: a box as wide as the mesh would stick out at the corners (an invisible wall),
# so the contact boxes of round parts cover this share of the mesh width.
ROUND_BOX_SHARE = 0.85

# AvalancheSign, built in studs: a post with one warning board, pictogram only.
SIGN_TOP = 4.00
POST_RADIUS = 0.20
BOARD_DEPTH = 0.22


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
    """Cuts everything below the ground flat: a post or boulder sunk a little stands on y = 0."""
    mesh.vertices[:, 1] = np.maximum(mesh.vertices[:, 1], 0.0)
    return mesh


def extrude(polygon, z0, z1, material) -> mk.Mesh:
    """A flat plate: a convex polygon in the XY plane between two depths (the pictogram)."""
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


def blob(rng, size, material, *, segments=8, cap=None, exponent=1.0, noise_amp=0.10) -> mk.Mesh:
    """A lumpy round chunk around the origin, `size` = (x, y, z). `cap` colours the top (snow)."""
    profile = [(0.0, -0.5), (0.76, -0.32), (1.0, 0.0), (0.72, 0.34), (0.0, 0.5)]
    bands = [material, material, material, material]
    if cap is not None:
        profile = [(0.0, -0.5), (0.78, -0.32), (1.0, -0.02), (0.84, 0.16), (0.60, 0.36), (0.0, 0.5)]
        bands = [material, material, material, cap, cap]
    noise = mk.Noise(rng, 4, 2.4, noise_amp)
    bulges = int(rng.integers(2, 4))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * 0.9 * np.cos(bulges * theta + bulge_phase)

    mesh = mk.lathe(profile, bands, segments, phase=rng.random() * math.pi, exponent=exponent, radial=radial)
    return mesh.transformed(np.diag([size[0] / 2, size[1], size[2] / 2]))


def snow_mound(rng, radius_x, radius_z, height, segments, noise_amp=0.10) -> mk.Mesh:
    """A low snow drift standing on the ground around the origin."""
    profile = [(0.0, 0.0), (1.0, 0.0), (0.80, 0.55), (0.42, 0.92), (0.0, 1.0)]
    noise = mk.Noise(rng, 4, 2.0, noise_amp)
    bulges = int(rng.integers(2, 5))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * np.cos(bulges * theta + bulge_phase)

    mesh = mk.lathe(profile, [SNOW] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]))


def fir_tier(rng, radius, y0, y1, segments, top, snow_wave=0.05) -> mk.Mesh:
    """One stepped fir tier as in zone 1: rounded green rim, snow on the upper part, wavy lip."""
    h = y1 - y0
    profile = [
        (0.0, y0 + 0.10 * h),
        (0.78 * radius, y0),
        (radius, y0 + 0.09 * h),
        (0.72 * radius, y0 + 0.40 * h),
        (0.78 * radius, y0 + 0.45 * h),
        (0.62 * radius, y0 + 0.58 * h),
    ]
    bands = [FIR, FIR, FIR, SNOW, SNOW]
    if top:
        profile += [(0.30 * radius, y1 - 0.08 * h), (0.0, y1)]  # round top, no spike
        bands += [SNOW, SNOW]
    else:
        profile += [(0.0, y1)]  # hidden inside the next tier or around the trunk
        bands += [SNOW]
    waves = {4: (snow_wave * h, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)}
    waves[3] = waves[4]
    return mk.lathe(profile, bands, segments, phase=rng.random() * math.pi, waves=waves)


def splintered_trunk(rng, radius, length, segments=6, break_material=WOOD) -> mk.Mesh:
    """A trunk from y = 0 to `length` whose upper end is a jagged fresh break (lighter wood)."""
    jag = (0.42 * radius * 2, segments // 2, rng.random() * 2 * math.pi)
    return mk.lathe(
        [(0.0, 0.0), (radius * 1.15, 0.0), (radius * 0.92, length), (0.0, length - radius * 0.9)],
        [TRUNK, TRUNK, break_material],
        segments,
        phase=rng.random() * math.pi,
        waves={2: jag},
    )


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta); meta may name boxes in builder units.
# ---------------------------------------------------------------------------


def build_avalanche_snowball(rng):
    """A rolled-up avalanche snowball: a lumpy roll with packed layers, lying in a drift,
    with stones and a twig it picked up on the way and sometimes a small second ball."""
    rings, segments = 8, 14
    profile = []
    for i in range(rings + 1):
        phi = math.pi * i / rings
        layer = 1.0 + (0.07 if i % 2 else -0.05)  # packed layers along the roll axis
        profile.append((0.0 if i in (0, rings) else math.sin(phi) * layer, -math.cos(phi) * (0.80 + 0.08 * rng.random())))
    noise = mk.Noise(rng, 5, 2.2, 0.08)

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points)

    ball = mk.lathe(profile, [SNOW] * rings, segments, phase=rng.random() * math.pi, radial=radial)
    # The roll axis lies flat (a little tilted), turned around Y by the seed.
    turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_z(90.0 + (rng.random() - 0.5) * 24.0)
    centre = np.array([0.0, 0.95, 0.0])
    mesh = on_ground(ball.transformed(turn, offset=centre))
    mesh = mesh.add(snow_mound(rng, 1.12 + 0.08 * rng.random(), 1.05 + 0.08 * rng.random(), 0.34, 10, noise_amp=0.06))

    def outward():
        a, up = rng.random() * 2 * math.pi, 0.15 + 0.6 * rng.random()
        flat = math.sqrt(1 - up * up)
        return np.array([math.cos(a) * flat, up, math.sin(a) * flat])

    # Stones stuck in the upper half.
    for _ in range(2):
        direction = outward()
        s = 0.40 + 0.16 * rng.random()
        stone = blob(rng, (s, s * 0.8, s * 0.85), ROCK, segments=6)
        mesh = mesh.add(stone.transformed(align_y(direction), offset=direction * 0.90 + centre))
    # A broken twig sticking out.
    direction = outward()
    twig = mk.lathe([(0.0, 0.0), (0.075, 0.0), (0.055, 0.62), (0.0, 0.66)], [TRUNK, TRUNK, WOOD], 5, phase=rng.random())
    lean_dir = direction + np.array([0.0, 0.45, 0.0])
    mesh = mesh.add(twig.transformed(align_y(lean_dir), offset=direction * 0.72 + centre))
    if rng.random() < 0.5:
        a = rng.random() * 2 * math.pi
        r = 0.46 + 0.08 * rng.random()
        small = blob(rng, (2 * r, 2 * r * 0.92, 2 * r), SNOW, segments=8, noise_amp=0.07)
        mesh = mesh.add(on_ground(small.transformed(offset=(1.10 * math.cos(a), r * 0.86, 1.10 * math.sin(a)))))
    return mesh, {}


def sign_board(corners, rho):
    """The warning board: a rounded triangle or diamond with a red rim and a white field. Faces +Z."""
    segments = 15 if corners == 3 else 16
    clamp = 1.55 if corners == 3 else 1.28
    sector = 2 * math.pi / corners

    def radial(theta, ys):
        # After the turn to +Z the angle in the board plane is -theta; a corner points up.
        local = np.mod(-theta - math.pi / 2, sector) - sector / 2
        return np.minimum(1.0 / np.cos(local), clamp)

    d, bevel = BOARD_DEPTH, 0.05
    board = mk.lathe(
        [
            (0.0, -d / 2),
            (0.90 * rho, -d / 2),
            (rho, -d / 2 + bevel),
            (rho, d / 2 - bevel),
            (0.90 * rho, d / 2),
            (0.68 * rho, d / 2 + 0.015),
            (0.0, d / 2 + 0.015),
        ],
        [RED, RED, RED, RED, RED, SNOW],
        segments,
        phase=-math.pi / 2,
        radial=radial,
    )
    return board.transformed(mk.rot_x(90)), clamp * rho


def avalanche_pictogram(rng, unit, balls):
    """Pictogram only, no text: a slope with snowballs rolling down it. Dark plates on the field."""
    z0, z1 = BOARD_DEPTH / 2, BOARD_DEPTH / 2 + 0.06
    top, foot = np.array([-0.45, 0.25]), np.array([0.80, -0.50])
    mesh = extrude(np.array([[-0.80, -0.50], foot, top]) * unit, z0, z1, TRUNK)
    along = (foot - top) / np.linalg.norm(foot - top)
    normal = np.array([-along[1], along[0]])
    if normal[1] < 0:
        normal = -normal
    spots = [(0.36, 0.22), (0.80, 0.13)] if balls == 2 else [(0.26, 0.19), (0.62, 0.14), (0.90, 0.10)]
    for share, radius in spots:
        centre = top + along * share * np.linalg.norm(foot - top) + normal * (radius + 0.04)
        turn = rng.random() * math.pi / 4
        disc = [(centre[0] + radius * math.cos(turn + k * math.pi / 4), centre[1] + radius * math.sin(turn + k * math.pi / 4)) for k in range(8)]
        mesh = mesh.add(extrude(np.array(disc) * unit, z0, z1, TRUNK))
    return mesh


def build_avalanche_sign(rng):
    """Built in studs: a wooden post with one warning board (red rim, white field, pictogram)."""
    corners = 3 if rng.random() < 0.5 else 4
    rho = 0.62 if corners == 3 else 0.66
    board, reach = sign_board(corners, rho)
    low = rho if corners == 3 else reach  # how far the board reaches below its centre
    centre_y = SIGN_TOP - 0.10 - reach
    unit = rho if corners == 3 else 0.62 * rho
    balls = 2 + int(rng.integers(0, 2))
    board = board.add(avalanche_pictogram(rng, unit, balls))
    # Snow sitting on the top corner.
    cap = mk.lathe([(0.0, -0.4), (1.0, -0.25), (0.8, 0.3), (0.0, 0.5)], [SNOW] * 3, 8, phase=rng.random(), sx=0.36, sz=0.20)
    board = board.add(cap.transformed(np.diag([1.0, 0.30, 1.0]), offset=(0.0, reach - 0.07, 0.0)))
    tilt = (rng.random() - 0.5) * 7.0
    board = board.transformed(mk.rot_z(tilt), offset=(0.0, centre_y, POST_RADIUS + BOARD_DEPTH / 2 - 0.04))

    post_top = centre_y + 0.30
    post = mk.lathe(
        [
            (0.0, 0.0),
            (POST_RADIUS, 0.0),
            (POST_RADIUS * 0.95, post_top - 0.20),
            (POST_RADIUS * 1.30, post_top - 0.16),
            (POST_RADIUS * 1.15, post_top - 0.06),
            (0.0, post_top),
        ],
        [WOOD, WOOD, SNOW, SNOW, SNOW],
        8,
        phase=math.pi / 8,
    )
    drift = snow_mound(rng, 0.62 + 0.14 * rng.random(), 0.55 + 0.12 * rng.random(), 0.24, 8)
    mesh = post.add(board).add(drift)
    boxes = [
        ("Foot", np.array([-POST_RADIUS, 0.0, -POST_RADIUS]), np.array([POST_RADIUS, post_top, POST_RADIUS])),
        ("Sign", board.vertices.min(axis=0), board.vertices.max(axis=0)),
    ]
    return mesh, {"boxes": boxes, "board": (board.vertices[:, 1].min(), board.vertices[:, 1].max()), "post": (0.0, centre_y - low)}


def build_snapped_fir(rng):
    """A young fir snapped by an avalanche: a splintered stump, and the whole top bent over
    at the break so that its tip rests on the ground."""
    stump_h = 1.10 + 0.12 * rng.random()
    trunk_r = 0.17
    mesh = splintered_trunk(rng, trunk_r, stump_h)
    mesh = mesh.add(snow_mound(rng, 0.62 + 0.1 * rng.random(), 0.58 + 0.1 * rng.random(), 0.26, 8))
    # The top, built upright from the break, then bent over.
    top = splintered_trunk(rng, trunk_r * 0.85, 0.50).transformed(mk.rot_x(180), offset=(0.0, 0.50, 0.0))
    r1 = 0.80 + 0.10 * rng.random()
    top = top.add(fir_tier(rng, r1, 0.35, 1.20, 9, False))
    top = top.add(fir_tier(rng, 0.74 * r1, 0.95, 1.75, 9, False))
    top = top.add(fir_tier(rng, 0.50 * r1, 1.50, 2.30, 9, True))
    bend = 114.0 + 8.0 * rng.random()
    top = top.transformed(mk.rot_z(-bend) @ mk.rot_y(rng.random() * 360.0), offset=(trunk_r * 0.5, stump_h - 0.05, 0.0))
    mesh = mesh.add(on_ground(top))
    # Front +Z: the top falls to one side and a little to the front or back, by the seed.
    return mesh.transformed(mk.rot_y(-25.0 + 50.0 * rng.random() + (180.0 if rng.random() < 0.5 else 0.0))), {}


def build_avalanche_barrier(rng):
    """Built in studs: an avalanche barrier (snow bridge) of round posts leaning back, thick
    cross beams on the front, struts behind, snow on the beams and a drift at the foot."""
    width = 9.6 + 1.4 * rng.random()
    lean = 13.0 + 6.0 * rng.random()
    length = 10.2
    post_r, beam_h, beam_d = 0.42, 0.86, 0.44
    tilt = mk.rot_x(-lean)  # the top leans back (-Z), the beams face the front (+Z)
    solid = mk.Mesh()
    post_x = [-width / 2 + 1.0, 0.0, width / 2 - 1.0]
    for x in post_x:
        post = mk.lathe(
            [
                (0.0, -0.3),
                (post_r, -0.3),
                (post_r * 0.92, length - 0.25),
                (post_r * 1.28, length - 0.18),
                (post_r * 1.10, length + 0.10),
                (0.0, length + 0.26),
            ],
            [TRUNK, TRUNK, SNOW, SNOW, SNOW],
            8,
            phase=rng.random(),
        )
        solid = solid.add(on_ground(post.transformed(tilt, offset=(x, 0.0, 0.0))))
        # Strut from the ground behind up to the post.
        hold = np.array([x, 0.0, 0.0]) + np.array([0.0, 0.60 * length, 0.0]) @ tilt.T
        foot = np.array([x, -0.3, hold[2] - 2.6 - 0.4 * rng.random()])
        reach = np.linalg.norm(hold - foot)
        strut = mk.lathe([(0.0, 0.0), (0.30, 0.0), (0.27, reach), (0.0, reach + 0.05)], [TRUNK] * 3, 6, phase=rng.random())
        solid = solid.add(on_ground(strut.transformed(align_y(hold - foot), offset=foot)))
    count = 4 + int(rng.integers(0, 2))
    first, last = 1.7, length - 0.9
    snow = mk.Mesh()
    for k in range(count):
        along = first + (last - first) * k / (count - 1)
        beam_len = width * (0.96 + 0.04 * rng.random())
        beam = mk.lathe(
            [
                (0.0, -beam_len / 2),
                (0.82, -beam_len / 2),
                (1.0, -beam_len / 2 + 0.14),
                (1.0, beam_len / 2 - 0.14),
                (0.82, beam_len / 2),
                (0.0, beam_len / 2),
            ],
            [WOOD] * 5,
            8,
            phase=math.pi / 8,
            sx=beam_h / 2,
            sz=beam_d / 2,
            exponent=0.4,
        )
        # Lathe axis Y -> X; the beam sits on the front of the posts and is never quite level.
        place = tilt @ mk.rot_z(90.0 + (rng.random() - 0.5) * 3.0)
        offset = np.array([(rng.random() - 0.5) * 0.3, along, post_r + beam_d / 2 - 0.08]) @ tilt.T
        solid = solid.add(beam.transformed(place, offset=offset))
        if k == count - 1 or rng.random() < 0.7:
            strip_len = beam_len * (0.30 + 0.16 * rng.random()) if k < count - 1 else beam_len * 0.47
            shift = 0.0 if k == count - 1 else (rng.random() - 0.5) * (beam_len - 2 * strip_len)
            strip = mk.lathe(
                [(0.0, -0.5), (1.0, -0.35), (1.0, 0.1), (0.0, 0.5)],
                [SNOW] * 3,
                8,
                phase=math.pi / 8,
                sx=strip_len,
                sz=beam_d * 0.72,
                exponent=0.5,
            )
            strip = strip.transformed(np.diag([1.0, 0.34 + 0.12 * rng.random(), 1.0]))
            lift = np.array([shift, along + beam_h / 2 + 0.08, post_r + beam_d / 2 - 0.02]) @ tilt.T
            snow = snow.add(strip.transformed(offset=lift))
    drift = snow_mound(rng, width * 0.56, 2.1 + 0.3 * rng.random(), 1.15 + 0.3 * rng.random(), 16, noise_amp=0.07)
    drift = drift.transformed(offset=(0.0, 0.0, 0.3))
    return solid.add(snow).add(drift), {"solid": solid.vertices.copy()}


def build_avalanche_debris(rng):
    """Built in studs: a cone of avalanche debris. A lumpy snow cone with broken snow blocks,
    rocks the avalanche carried along, a snapped trunk and a fir top stuck in it."""
    height = 7.0
    rx, rz = 4.7 + 0.5 * rng.random(), 4.1 + 0.5 * rng.random()
    flank = [(1.00, 0.0), (0.94, 0.07), (0.76, 0.25), (0.54, 0.48), (0.34, 0.70), (0.17, 0.88)]
    profile = [(0.0, 0.0)] + [(r, y * height) for r, y in flank] + [(0.0, 0.95 * height)]
    noise = mk.Noise(rng, 5, 2.0, 0.07)
    bulges = int(rng.integers(3, 6))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys / height, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + 0.06 * np.cos(bulges * theta + bulge_phase)

    lean = np.array([(rng.random() - 0.5) * 1.2, (rng.random() - 0.5) * 0.8])
    cone = mk.lathe(profile, [SNOW] * (len(profile) - 1), 20, phase=rng.random() * math.pi, radial=radial)
    cone = cone.transformed(np.diag([rx, 1.0, rz]))
    # The summit sits off centre, as debris piles up against the slope.
    share = (cone.vertices[:, 1] / height) ** 1.3
    cone.vertices[:, 0] += share * lean[0]
    cone.vertices[:, 2] += share * lean[1]
    mesh = cone

    def surface(angle, level, out=1.0):
        """A point on the cone flank at this angle and height share."""
        ys = [y for _, y in flank] + [0.95]
        rs = [r for r, _ in flank] + [0.0]
        r = float(np.interp(level, ys, rs)) * out
        lift = level**1.3
        return np.array([math.cos(angle) * r * rx + lift * lean[0], level * height, math.sin(angle) * r * rz + lift * lean[1]])

    # Broken snow blocks: a ring at the foot, some on the flank, one on the summit.
    start = rng.random() * 2 * math.pi
    spots = [(start + 2 * math.pi * k / 4 + 0.5 * rng.random(), 0.02, 1.02) for k in range(4)]
    spots += [(start + 0.8 + 2 * math.pi * k / 3 + 0.6 * rng.random(), 0.30 + 0.25 * rng.random(), 0.95) for k in range(3)]
    for angle, level, out in spots:
        s = 1.5 + 0.9 * rng.random() if level < 0.1 else 1.2 + 0.6 * rng.random()
        block = blob(rng, (s, s * (0.55 + 0.2 * rng.random()), s * (0.75 + 0.2 * rng.random())), SNOW, segments=8, exponent=0.7, noise_amp=0.08)
        turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_z((rng.random() - 0.5) * 36.0)
        centre = surface(angle, level, out) + np.array([0.0, 0.18 * s, 0.0])
        mesh = mesh.add(on_ground(block.transformed(turn, offset=centre)))
    s = 1.5 + 0.3 * rng.random()
    summit = blob(rng, (s, s * 0.7, s * 0.9), SNOW, segments=8, exponent=0.7, noise_amp=0.08)
    mesh = mesh.add(summit.transformed(mk.rot_z((rng.random() - 0.5) * 30.0), offset=surface(0.0, 0.93) + np.array([0.0, 0.1, 0.0])))
    # Rocks carried along, with a little snow on top.
    for k in range(3):
        angle = start + 1.9 + 2 * math.pi * k / 3 + 0.7 * rng.random()
        level = 0.10 + 0.42 * rng.random()
        s = 1.3 + 0.8 * rng.random()
        rock = blob(rng, (s, s * 0.72, s * 0.85), ROCK, segments=8, cap=SNOW)
        centre = surface(angle, level, 0.98) + np.array([0.0, 0.12 * s, 0.0])
        mesh = mesh.add(on_ground(rock.transformed(mk.rot_y(rng.random() * 360.0), offset=centre)))
    # A snapped trunk sticking out of the flank.
    angle = start + 0.3 + rng.random()
    base = surface(angle, 0.42, 0.75)
    out_dir = np.array([math.cos(angle) * 0.55, 0.85, math.sin(angle) * 0.55])
    mesh = mesh.add(splintered_trunk(rng, 0.26, 2.3 + 0.5 * rng.random()).transformed(align_y(out_dir), offset=base))
    # A fir top lying on the other flank, tip pointing down the cone.
    angle += math.pi * (0.8 + 0.4 * rng.random())
    r1 = 0.95 + 0.15 * rng.random()
    fir = fir_tier(rng, r1, 0.0, 1.0, 8, False).add(fir_tier(rng, 0.66 * r1, 0.66, 1.75, 8, True))
    down = np.array([math.cos(angle) * 0.80, -0.38, math.sin(angle) * 0.80])
    centre = surface(angle, 0.50, 1.0) + np.array([0.0, 0.45, 0.0])
    mesh = mesh.add(fir.transformed(align_y(down), offset=centre))
    return mesh, {}


# ---------------------------------------------------------------------------
# Templates (issue #152, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("AvalancheSnowball", "knock-over obstacle (rolled-up avalanche snowball)", KNOCK, 2.50, 400, None, build_avalanche_snowball, [15201, 15202]),
    ("AvalancheSign", "obstacle, fixed (avalanche warning sign on a post, pictogram only, no text)", FIXED, 4.00, 400, None, build_avalanche_sign, [15211, 15214]),
    ("SnappedFir", "knock-over obstacle (young fir snapped by an avalanche)", KNOCK, 3.00, 400, None, build_snapped_fir, [15221, 15222]),
    ("AvalancheBarrier", "obstacle, fixed (avalanche barrier fence on the slope)", FIXED, 10.00, 1200, (1.0, 1.3), build_avalanche_barrier, [15231, 15232]),
    ("AvalancheDebris", "obstacle, fixed (cone of avalanche debris)", FIXED, 7.50, 1200, (1.0, 1.3), build_avalanche_debris, [15241, 15242]),
]


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes with the Obstacle tag. The first is the foot (PrimaryPart)."""
    points = mesh.vertices
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #152, F14 / D2).
        return [kit.band_box(points, "Foot", 0.0, height, True, ROUND_BOX_SHARE, attributes={"KnockOverSize": height})]
    if "boxes" in meta:
        boxes = []
        for i, (name, lo, hi) in enumerate(meta["boxes"]):
            lo, hi = mapping([lo])[0], mapping([hi])[0]
            lo[1], hi[1] = max(0.0, lo[1]), min(height, hi[1])
            boxes.append(kit.box_entry(name, lo, hi, i == 0))
        return boxes
    if part == "AvalancheBarrier":
        # Posts, struts and beams only: the drift at the foot is snow, not a wall. The fence
        # leans back, so three boxes follow it.
        solid = mapping(meta["solid"])
        solid[:, 1] = np.clip(solid[:, 1], 0.0, height)
        return [
            kit.band_box(solid, "Foot", 0.0, 0.36 * height, True, 1.0),
            kit.band_box(solid, "Middle", 0.36 * height, 0.68 * height, False, 1.0),
            kit.band_box(solid, "Top", 0.68 * height, height, False, 1.0),
        ]
    return [
        kit.band_box(points, "Foot", 0.0, 0.30 * height, True, ROUND_BOX_SHARE),
        kit.band_box(points, "Middle", 0.30 * height, 0.62 * height, False, ROUND_BOX_SHARE),
        kit.band_box(points, "Top", 0.62 * height, height, False, ROUND_BOX_SHARE),
    ]


def sign_fields(entry, meta, mapping):
    """parts.json fields only the sign has: where the bare post ends and where the board sits."""
    if "board" not in meta:
        return
    bottom, top = (kit.r4(mapping([[0.0, y, 0.0]])[0][1]) for y in meta["board"])
    entry["post"] = {"from": 0.0, "to": kit.r4(mapping([[0.0, meta["post"][1], 0.0]])[0][1])}
    entry["board"] = {"bottom": bottom, "top": min(top, entry["height"])}


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = kit.build_zone_templates(out, ZONE, PARTS, contact_boxes, sign_fields)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [152],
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
