"""Generator of set zone10 of the world1 kit: zone 10, Gipfel (issue #155).

    python tools/kit/world1/zone10/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png, <out>/world1_zone10_gate_palette.png
and tools/kit/world1/zone10/parts.json. Every template comes from the fixed seed in PARTS or
GATE_SEED: running it twice gives identical files. Sizes, budgets, roles, tags and scale ranges
are the ones of the issue (starting values of plan F17 / D2: measured against the character
C = 5 studs; the Look review sets the final ones). Only the shape details (Spielraum) are chosen
here. The shared code of the kit is in ../shared; the world gate is in worldgate.py.

Front +Z as in every set. The 180 degree turn of Roblox's mesh import is undone by the kit join
(tools/kit/world1/KitSets.luau, plan D4), never here.
"""

from __future__ import annotations

import hashlib
import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import gatepalette as gp  # noqa: E402
import meshkit as mk  # noqa: E402
import setkit as kit  # noqa: E402
import worldgate as wg  # noqa: E402
from meshkit import RED, ROCK, SNOW, TRUNK, WOOD  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402

SET = "zone10"
ZONE = 10
D_ZONE = 12.46  # D(10), concept 7.3; the issue's gallery sizes are 40 % and 100 % of it
DECO = "decoration"
STATION = "station"
GATE_TEXTURE = "world1_zone10_gate_palette.png"
# Round shapes: a box as wide as the mesh would stick out at the corners (an invisible wall),
# so the contact boxes of round parts cover this share of the mesh width.
ROUND_BOX_SHARE = 0.85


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
    """Cuts everything below the ground flat: a stone sunk a little stands on y = 0."""
    mesh.vertices[:, 1] = np.maximum(mesh.vertices[:, 1], 0.0)
    return mesh


def stone(rng, size, material, *, segments=7, cap=None, exponent=1.0, noise_amp=0.10) -> mk.Mesh:
    """A lumpy flat stone around the origin, `size` = (x, y, z). `cap` colours the top (snow)."""
    profile = [(0.0, -0.5), (0.76, -0.32), (1.0, 0.0), (0.72, 0.34), (0.0, 0.5)]
    bands = [material] * 4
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


def rock(rng, width, height, segments, *, snow_from=0.70, squash=0.85, exponent=0.8, noise_amp=0.09, peak=0.26) -> mk.Mesh:
    """A rock as in zone 1 (bellied, flat foot, snow cap with a wavy lip), but more angular
    (`exponent` < 1) for the summit. `peak` < 0.26 makes a pointed top."""
    h, r = height, width / 2
    profile = [
        (0.0, 0.0),
        (0.78 * r, 0.0),
        (0.96 * r, 0.10 * h),
        (1.00 * r, 0.27 * h),
        (0.90 * r, 0.46 * h),
        (0.72 * r, snow_from * h),  # rock ends here
        (0.76 * r, (snow_from + 0.035) * h),  # snow lip
        (0.55 * r, 0.87 * h),
        (peak * r, 0.975 * h),
        (0.0, h),
    ]
    bands = [ROCK] * 5 + [SNOW] * 4
    noise = mk.Noise(rng, 5, 2.2 / r, noise_amp)
    lumps = mk.Noise(rng, 4, 1.0 / r, noise_amp * 1.8)
    bulges = int(rng.integers(2, 4))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta) * r, ys, np.sin(theta) * r], axis=1)
        return 1.0 + noise(points) + lumps(points) + noise_amp * 1.2 * np.cos(bulges * theta + bulge_phase)

    wave = (0.03 * h, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)
    mesh = mk.lathe(profile, bands, segments, phase=rng.random() * math.pi, sz=squash, exponent=exponent, waves={5: wave, 6: wave}, radial=radial)
    tilt = rng.normal(scale=0.06, size=2)
    share = np.clip(mesh.vertices[:, 1] / h, 0, 1) ** 1.5
    mesh.vertices[:, 1] += share * (tilt[0] * mesh.vertices[:, 0] + tilt[1] * mesh.vertices[:, 2])
    return mesh


def snow_mound(rng, radius_x, radius_z, height, segments, noise_amp=0.08) -> mk.Mesh:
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


def snow_cap(rng, length_x, length_z, height) -> mk.Mesh:
    """A soft cap of snow lying on a beam or a roof ridge, standing on y = 0."""
    cap = mk.lathe([(0.0, 0.0), (1.0, 0.05), (0.8, 0.6), (0.0, 1.0)], [SNOW] * 3, 8, phase=rng.random() * 0.4, exponent=0.6)
    return cap.transformed(np.diag([length_x / 2, height, length_z / 2]))


def feather(rng, base, direction, length, radius) -> mk.Mesh:
    """One rime feather: a flat ice blade growing from `base` into the wind."""
    blade = mk.lathe([(0.0, 0.0), (radius, 0.0), (0.0, length)], [SNOW, SNOW], 4, phase=rng.random() * math.pi, sz=0.45)
    return blade.transformed(align_y(direction), offset=np.asarray(base) - np.asarray(direction) * 0.15 * length)


def wind_direction(rng) -> np.ndarray:
    a = rng.random() * 2 * math.pi
    return np.array([math.cos(a), 0.0, math.sin(a)])


def rime_on_surface(rng, body: mk.Mesh, wind, count, length, radius, min_y) -> mk.Mesh:
    """Rime grows into the wind: feathers on the windward side of `body`, pointing at the wind."""
    normals = mk.vertex_normals(body.vertices, body.faces)
    facing = normals @ wind
    candidates = np.where((facing > 0.25) & (body.vertices[:, 1] > min_y))[0]
    pick = rng.choice(candidates, size=min(count, len(candidates)), replace=False)
    out = mk.Mesh()
    for index in pick:
        direction = 0.9 * wind + 0.45 * normals[index] + np.array([0.0, 0.15, 0.0])
        direction /= np.linalg.norm(direction)
        out = out.add(feather(rng, body.vertices[index], direction, length * (0.6 + 0.7 * rng.random()), radius))
    return out


def rime_on_beam(rng, lo, hi, wind, count, length, radius) -> mk.Mesh:
    """Feathers on the side faces of an axis-aligned beam that face the wind."""
    lo, hi = np.asarray(lo, dtype=np.float64), np.asarray(hi, dtype=np.float64)
    faces = []
    for axis in (0, 2):
        for sign in (-1.0, 1.0):
            normal = np.zeros(3)
            normal[axis] = sign
            dot = float(normal @ wind)
            if dot > 0.2:
                other = 2 - axis
                area = (hi[1] - lo[1]) * (hi[other] - lo[other])
                faces.append((normal, axis, sign, dot * area))
    weights = np.array([f[3] for f in faces])
    out = mk.Mesh()
    for _ in range(count):
        normal, axis, sign, _ = faces[int(rng.choice(len(faces), p=weights / weights.sum()))]
        point = lo + (hi - lo) * rng.random(3)
        point[axis] = hi[axis] if sign > 0 else lo[axis]
        direction = 0.9 * wind + 0.45 * normal + np.array([0.0, 0.15, 0.0])
        direction /= np.linalg.norm(direction)
        out = out.add(feather(rng, point, direction, length * (0.6 + 0.7 * rng.random()), radius))
    return out


def beam(lo, hi, material) -> mk.Mesh:
    """A squared timber with hard edges: 12 triangles."""
    return wg.box(lo, hi, material)


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta); meta may name boxes and solid points in builder units.
# ---------------------------------------------------------------------------


def build_cairn(rng):
    """A Steinmann: flat stones stacked to a slim tower, an upright capstone, snow on some."""
    mesh = snow_mound(rng, 1.05 + 0.1 * rng.random(), 0.95 + 0.1 * rng.random(), 0.24, 8, noise_amp=0.06)
    count = 5 + int(rng.integers(0, 2))
    base_w = 1.55 + 0.15 * rng.random()
    y, drift = 0.0, np.zeros(2)
    for k in range(count):
        top = k == count - 1
        share = 1.0 - 0.5 * k / (count - 1)
        w = base_w * share * (0.92 + 0.14 * rng.random())
        h = 0.34 + 0.10 * rng.random()
        if top:
            w, h = 0.60 + 0.1 * rng.random(), 0.78 + 0.12 * rng.random()  # upright, longer than wide
        cap = SNOW if top or rng.random() < 0.4 else None
        piece = stone(rng, (w, h, w * (0.72 + 0.2 * rng.random())), ROCK, cap=cap, exponent=0.85, noise_amp=0.08)
        drift += rng.normal(scale=0.05, size=2) * w  # the pile is never quite straight
        turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_z((rng.random() - 0.5) * 10.0)
        mesh = mesh.add(piece.transformed(turn, offset=(drift[0], y + h / 2, drift[1])))
        y += h * 0.80
    return on_ground(mesh), {}


def build_rime_rock(rng):
    """A rock with a snow cap whose windward side is grown over with rime feathers."""
    body = rock(rng, 2.5 + 0.3 * rng.random(), 2.3, 9, snow_from=0.68, squash=0.82 + 0.1 * rng.random(), exponent=0.8)
    wind = wind_direction(rng)
    rime = rime_on_surface(rng, body, wind, 20, 0.75, 0.16, 0.35)
    drift = snow_mound(rng, 1.55 + 0.1 * rng.random(), 1.35 + 0.1 * rng.random(), 0.30, 8, noise_amp=0.06)
    return on_ground(body.add(rime).add(drift)), {}


def build_summit_book_box(rng):
    """A small metal summit book box with a gable lid on a squared post in a pile of stones.
    The front (+Z) carries a white cross; one seed paints the box red, the other leaves it grey."""
    red = rng.random() < 0.5
    body_mat, lid_mat = (RED, ROCK) if red else (ROCK, RED)
    post_h = 2.40 + 0.10 * rng.random()
    half = 0.13
    mesh = beam((-half, 0.0, -half), (half, post_h, half), WOOD)
    # Stones piled around the foot of the post, and a drift.
    start = rng.random() * 2 * math.pi
    for k in range(4):
        a = start + 2 * math.pi * k / 4 + 0.4 * rng.random()
        s = 0.55 + 0.2 * rng.random()
        piece = stone(rng, (s, s * 0.6, s * 0.85), ROCK, segments=6, cap=SNOW if rng.random() < 0.5 else None)
        mesh = mesh.add(piece.transformed(mk.rot_y(rng.random() * 360.0), offset=(0.32 * math.cos(a), 0.12, 0.32 * math.sin(a))))
    mesh = mesh.add(snow_mound(rng, 0.78, 0.72, 0.22, 8, noise_amp=0.06))
    # The box, its gable lid with snow on the ridge, and the cross on the front.
    bw, bh, bd = 0.92, 0.64, 0.58
    y0 = post_h - 0.04
    lid_y = y0 + bh
    box = beam((-bw / 2, y0, -bd / 2), (bw / 2, lid_y, bd / 2), body_mat)
    lid = wg.prism([(-bw / 2 - 0.07, lid_y), (bw / 2 + 0.07, lid_y), (0.0, lid_y + 0.30)], -bd / 2 - 0.07, bd / 2 + 0.07, lid_mat)
    snow = snow_cap(rng, 0.42, bd + 0.16, 0.12).transformed(offset=(0.0, lid_y + 0.24, 0.0))
    cy = y0 + bh / 2
    front = bd / 2
    emblem = mk.Mesh()
    if not red:
        emblem = beam((-0.25, cy - 0.25, front), (0.25, cy + 0.25, front + 0.03), RED)
        front += 0.03
    emblem = emblem.add(beam((-0.06, cy - 0.19, front), (0.06, cy + 0.19, front + 0.03), SNOW))
    emblem = emblem.add(beam((-0.19, cy - 0.06, front), (0.19, cy + 0.06, front + 0.03), SNOW))
    head = box.add(lid).add(snow).add(emblem)
    # Never quite level: a small tilt about the top of the post.
    tilt = (rng.random() - 0.5) * 6.0
    head = head.transformed(offset=(0.0, -post_h, 0.0)).transformed(mk.rot_z(tilt), offset=(0.0, post_h, 0.0))
    return on_ground(mesh.add(head)), {}


def build_summit_crag(rng):
    """Built in studs: the summit rock. A wide angular foot with two slabs standing on it,
    leaning apart, the taller one with a pointed top: a jagged crag with several peaks, not a
    stack. Snow lies on the ledges; two boulders and a drift at the foot."""
    solid = on_ground(rock(rng, 10.5 + 1.0 * rng.random(), 4.2, 14, snow_from=0.80, squash=0.78 + 0.08 * rng.random(), exponent=0.6, noise_amp=0.12))
    side = 1.0 if rng.random() < 0.5 else -1.0
    tall = rock(rng, 4.6 + 0.6 * rng.random(), 7.2, 12, snow_from=0.78, squash=0.72, exponent=0.6, noise_amp=0.12, peak=0.10)
    lean = mk.rot_y(rng.random() * 40.0 - 20.0) @ mk.rot_z(-side * (8.0 + 6.0 * rng.random()))
    solid = solid.add(tall.transformed(lean, offset=(side * (1.6 + 0.6 * rng.random()), 3.0, (rng.random() - 0.5) * 1.2)))
    short = rock(rng, 4.2 + 0.6 * rng.random(), 4.8, 10, snow_from=0.76, squash=0.75, exponent=0.6, noise_amp=0.12, peak=0.14)
    lean = mk.rot_y(rng.random() * 40.0 - 20.0) @ mk.rot_z(side * (12.0 + 8.0 * rng.random()))
    solid = solid.add(short.transformed(lean, offset=(-side * (2.4 + 0.6 * rng.random()), 2.8, (rng.random() - 0.5) * 1.6)))
    start = rng.random() * 2 * math.pi
    for k in range(2):
        a = start + math.pi * k + 0.8 * rng.random()
        boulder = rock(rng, 2.6 + 0.8 * rng.random(), 1.8 + 0.4 * rng.random(), 9, snow_from=0.72, squash=0.85, exponent=0.65)
        solid = solid.add(boulder.transformed(mk.rot_y(rng.random() * 360.0), offset=(4.6 * math.cos(a), 0.0, 3.8 * math.sin(a))))
    solid = on_ground(solid)
    drift = snow_mound(rng, 6.2 + 0.4 * rng.random(), 5.2 + 0.4 * rng.random(), 1.0, 14)
    return solid.add(drift), {"solid": solid.vertices.copy()}


def build_rime_tower(rng):
    """Built in studs: a slim rock tower of four blocks, each turned and tipped its own way and
    the whole leaning, snow only on the ledges, rime feathers on the windward side."""
    widths = np.array([6.0, 5.4, 4.4, 3.2]) * (0.95 + 0.1 * rng.random())
    heights = [4.8, 4.4, 4.2, 4.2]
    segments = [11, 11, 10, 9]
    solid, y, lean = mk.Mesh(), 0.0, np.zeros(2)
    for k, (w, h, n) in enumerate(zip(widths, heights, segments)):
        piece = rock(rng, w, h, n, snow_from=0.80 + 0.04 * rng.random(), squash=0.72 + 0.12 * rng.random(), exponent=0.6, noise_amp=0.12, peak=0.12 if k == 3 else 0.30)
        turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_z((rng.random() - 0.5) * 22.0) @ mk.rot_x((rng.random() - 0.5) * 14.0)
        solid = solid.add(piece.transformed(turn, offset=(lean[0], y, lean[1])))
        y += 0.74 * h
        lean += rng.normal(scale=0.45, size=2)
    solid = on_ground(solid)
    wind = wind_direction(rng)
    rime = rime_on_surface(rng, solid, wind, 32, 1.4, 0.30, 1.2)
    drift = snow_mound(rng, 4.2 + 0.3 * rng.random(), 3.8 + 0.3 * rng.random(), 0.9, 12)
    return on_ground(solid.add(rime)).add(drift), {"solid": solid.vertices.copy()}


def build_summit_cross(rng):
    """Built in studs: a wooden summit cross on a small pile of rocks. The cross faces the
    front (+Z) with a dark joint plate, snow lies on the arms and the top, rime on the windward
    side of the timbers."""
    base = on_ground(rock(rng, 2.5, 1.1, 9, snow_from=0.66, squash=0.85))
    upper = rock(rng, 1.7, 0.9, 9, snow_from=0.62, squash=0.85).transformed(mk.rot_y(rng.random() * 360.0), offset=(0.0, 0.85, 0.0))
    pedestal = base.add(upper)
    post_w, post_d = 0.30, 0.24
    post_top = 12.3
    arm_y, arm_len, arm_h, arm_d = 9.0, 4.8, 0.26, 0.22
    post_lo, post_hi = (-post_w, 1.1, -post_d), (post_w, post_top, post_d)
    arm_lo, arm_hi = (-arm_len / 2, arm_y - arm_h, -arm_d), (arm_len / 2, arm_y + arm_h, arm_d)
    timber = beam(post_lo, post_hi, WOOD).add(beam(arm_lo, arm_hi, WOOD))
    plate = wg.prism([(0.0, arm_y - 0.52), (0.52, arm_y), (0.0, arm_y + 0.52), (-0.52, arm_y)], post_d, post_d + 0.05, TRUNK)
    snow = snow_cap(rng, 2 * post_w + 0.08, 2 * post_d + 0.1, 0.2).transformed(offset=(0.0, post_top - 0.02, 0.0))
    for side in (-1, 1):
        cap = snow_cap(rng, arm_len / 2 - post_w - 0.1, 2 * arm_d + 0.08, 0.16)
        snow = snow.add(cap.transformed(offset=(side * (arm_len / 4 + post_w / 2), arm_y + arm_h - 0.02, 0.0)))
    wind = wind_direction(rng)
    rime = rime_on_beam(rng, post_lo, post_hi, wind, 18, 0.42, 0.10).add(rime_on_beam(rng, arm_lo, arm_hi, wind, 8, 0.36, 0.09))
    drift = snow_mound(rng, 1.8, 1.6, 0.35, 10, noise_amp=0.06)
    mesh = on_ground(pedestal.add(timber).add(plate).add(snow).add(rime).add(drift))
    return mesh, {"pedestal": base.vertices.copy()}


# ---------------------------------------------------------------------------
# Templates (issue #155, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("Cairn", "knock-over obstacle (stacked stone cairn)", KNOCK, 2.75, 400, None, build_cairn, [15501, 15502]),
    ("RimeRock", "knock-over obstacle (rock covered in rime ice)", KNOCK, 3.00, 400, None, build_rime_rock, [15511, 15512]),
    ("SummitBookBox", "knock-over obstacle (small metal summit book box on a post)", KNOCK, 3.50, 400, None, build_summit_book_box, [15522, 15525]),
    ("SummitCrag", "obstacle, fixed (summit crag)", FIXED, 12.00, 1200, (1.0, 1.3), build_summit_crag, [15531, 15532]),
    ("RimeTower", "obstacle, fixed (rock tower covered in rime ice)", FIXED, 15.00, 1200, (1.0, 1.3), build_rime_tower, [15541, 15542]),
    ("SummitCross", "decoration (summit cross); may stand in the path (F7); one colliding box without tag", DECO, 12.50, 1200, None, build_summit_cross, [15551]),
]
GATE_SEED = 15561
GATE_BUDGET = 3000


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes. The first is the foot (PrimaryPart)."""
    points = mesh.vertices
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #155, F14 / D2).
        return [kit.band_box(points, "Foot", 0.0, height, True, ROUND_BOX_SHARE, attributes={"KnockOverSize": height})]
    if kind == DECO:
        # Issue #155: one invisible colliding box without tag (the ball loses no size). It
        # covers the rock pedestal up to the top: a box as wide as the arms would be a wall.
        pedestal = mapping(meta["pedestal"])
        entry = kit.band_box(pedestal, "Foot", 0.0, height, True, ROUND_BOX_SHARE)
        entry["tags"] = []
        return [entry]
    # Fixed: rock only. The drift at the foot is snow, not a wall, and rime feathers stick out.
    solid = mapping(meta["solid"])
    solid[:, 1] = np.clip(solid[:, 1], 0.0, height)
    return [
        kit.band_box(solid, "Foot", 0.0, 0.36 * height, True, ROUND_BOX_SHARE),
        kit.band_box(solid, "Middle", 0.36 * height, 0.68 * height, False, ROUND_BOX_SHARE),
        kit.band_box(solid, "Top", 0.68 * height, height, False, ROUND_BOX_SHARE),
    ]


def build_gate(out: Path, png: bytes):
    """The WorldGate template: a station shell like the barrier (stations set), one variant."""
    rng = np.random.default_rng(GATE_SEED)
    raw, meta = wg.build_world_gate(rng)
    mesh, mapping = wg.fit(raw, wg.GATE_SIZE)
    low = 0.08 * rng.random()
    gradient = (low, 1.0 - 0.08 * rng.random())
    positions, normals, uvs, indices = wg.bake(mesh, gradient)
    name = "WorldGate_1"
    data = mk.write_glb(out / "glb" / f"{name}.glb", name, positions, normals, uvs, indices, png, "world1_zone10_gate_palette")
    mesh_size, mesh_centre = kit.mesh_bounds(positions)
    boxes = []
    for i, (box_name, lo, hi, tags, options) in enumerate(meta["boxes"]):
        lo, hi = mapping([lo])[0], mapping([hi])[0]
        entry = kit.box_entry(box_name, lo, hi, i == 0)
        entry["tags"] = list(tags)
        entry.update(options)
        boxes.append(entry)
    by_name = {b["name"]: b for b in boxes}
    attachments = []
    for a_name, box_name, point, tags in meta["attachments"]:
        world = mapping([point])[0]
        local = world - np.array(by_name[box_name]["position"])
        attachments.append(
            {
                "name": a_name,
                "box": box_name,
                "position": [kit.r4(v) for v in local],
                "worldPosition": [kit.r4(v) for v in world],
                "tags": list(tags),
            }
        )
    size = list(wg.GATE_SIZE)
    return {
        "template": name,
        "part": "WorldGate",
        "role": "station shell at the end of zone 10: half transparent, glowing gate (7.6), like the barrier",
        "kind": STATION,
        "zone": ZONE,
        "variant": 1,
        "seed": GATE_SEED,
        "mesh": f"glb/{name}.glb",
        "texture": GATE_TEXTURE,
        "glbSha256": hashlib.sha256(data).hexdigest(),
        "triangles": int(len(indices)),
        "budget": GATE_BUDGET,
        "size": size,
        "height": size[1],
        "meshSize": mesh_size,
        "meshCentre": mesh_centre,
        # Issue #155 / plan 4.3: "half transparent, glowing", as the barrier (Transparency 0.5).
        "meshTransparency": 0.5,
        "scaleMin": None,
        "scaleMax": None,
        "modelTags": ["WorldGate"],
        "streamingMode": "Atomic",
        "boxes": boxes,
        "attachments": attachments,
        "triangleGroups": dict(meta["groups"]),
    }


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = kit.build_zone_templates(out, ZONE, PARTS, contact_boxes)
    gate_png = gp.palette_png_bytes()
    (out / GATE_TEXTURE).write_bytes(gate_png)
    templates.append(build_gate(out, gate_png))
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [155],
        "units": kit.UNITS,
        "zone": ZONE,
        "character": kit.CHARACTER,
        "ballMaxD": D_ZONE,
        "texture": kit.texture_entry(kit.PALETTE_FILE, (mk.TEX_W, mk.TEX_H), png, mk.MATERIAL_NAMES),
        "gateTexture": kit.texture_entry(GATE_TEXTURE, (gp.TEX_W, gp.TEX_H), gate_png, gp.MATERIAL_NAMES),
        "templates": templates,
    }
    kit.write_parts(parts_path, parts, out)


if __name__ == "__main__":
    main()
