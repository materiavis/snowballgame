"""Shape helpers of set zone02 of the world1 kit (issue #143): the building blocks the part
builders in generate.py put together. Everything is built from lathe shapes of ../shared/meshkit,
so every shell is closed and the look matches zone 1 (stepped, rounded, snow with a wavy lip).

Holds no part, no size of the issue and no seed: those are in generate.py.
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
from meshkit import FIR, SNOW, TRUNK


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
    """Cuts everything below the ground flat: a bar or lobe sunk a little lies on y = 0."""
    mesh.vertices[:, 1] = np.maximum(mesh.vertices[:, 1], 0.0)
    return mesh


def bounds(mesh: mk.Mesh):
    return mesh.vertices.min(axis=0), mesh.vertices.max(axis=0)


def beam(a, b, r0, r1, segments, material, *, start=None, end=None, phase=0.0, jag=None) -> mk.Mesh:
    """A round bar from point a to point b, radius r0 at a and r1 at b. `start` / `end` colour
    the two end faces (a fresh cut); `jag` = (amplitude, count, phase) splinters the end at a."""
    a, b = np.asarray(a, dtype=np.float64), np.asarray(b, dtype=np.float64)
    length = float(np.linalg.norm(b - a))
    bands = [material if start is None else start, material, material if end is None else end]
    mesh = mk.lathe([(0.0, 0.0), (r0, 0.0), (r1, length), (0.0, length)], bands, segments, phase=phase, waves={1: jag} if jag else None)
    return mesh.transformed(align_y(b - a), offset=a)


def slab(size, material, *, segments=8, exponent=0.3, bevel=0.08, top=None) -> mk.Mesh:
    """A rounded board lying flat around the origin, `size` = (x, y, z). `top` colours its upper
    face. With 8 segments it is a rectangle with cut corners."""
    sx, sy, sz = size
    b = min(bevel, 0.4 * sy)
    upper = material if top is None else top
    # The corners of a superellipse with few segments do not reach its full width: make up for it.
    reach = math.cos(math.pi / segments) ** exponent
    return mk.lathe(
        [(0.0, -sy / 2), (0.9, -sy / 2), (1.0, -sy / 2 + b), (1.0, sy / 2 - b), (0.9, sy / 2), (0.0, sy / 2)],
        [material, material, material, upper, upper],
        segments,
        phase=math.pi / segments,
        sx=sx / 2 / reach,
        sz=sz / 2 / reach,
        exponent=exponent,
    )


def plank_wall(size, planks, material, *, segments=8, exponent=0.25, groove=0.06) -> mk.Mesh:
    """A closed cabin body standing on y = 0: `planks` thick rounded boards stacked, with a
    groove between them, so each board reads as its own row. `size` = (x, y, z)."""
    sx, sy, sz = size
    step = sy / planks
    profile, bands = [(0.0, 0.0)], []
    for k in range(planks):
        y0, y1 = k * step, (k + 1) * step
        profile += [(1.0 - groove, y0), (1.0, y0 + 0.22 * step), (1.0, y1 - 0.22 * step)]
        bands += [material, material, material]
    profile += [(1.0 - groove, sy), (0.0, sy)]
    bands += [material, material]
    reach = math.cos(math.pi / segments) ** exponent
    return mk.lathe(profile, bands, segments, phase=math.pi / segments, sx=sx / 2 / reach, sz=sz / 2 / reach, exponent=exponent)


def snow_mound(rng, radius_x, radius_z, height, segments, noise_amp=0.10) -> mk.Mesh:
    """A low snow drift standing on the ground around the origin."""
    noise = mk.Noise(rng, 4, 2.0, noise_amp)
    bulges = int(rng.integers(2, 5))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * np.cos(bulges * theta + bulge_phase)

    mesh = mk.lathe([(0.0, 0.0), (1.0, 0.0), (0.80, 0.55), (0.42, 0.92), (0.0, 1.0)], [SNOW] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]))


def snow_pillow(rng, size, segments, *, exponent=0.5, wave=0.06) -> mk.Mesh:
    """A soft snow layer around the origin, `size` = (x, y, z), with a wavy lower lip (the snow on
    a roof or a board). Segments must be even and it starts at angle 0, so the points at z = 0 lie
    on one line and the pillow can be bent into a ridge there."""
    sx, sy, sz = size
    lip = (wave, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)
    mesh = mk.lathe(
        [(0.0, -0.5), (0.92, -0.42), (1.0, -0.12), (0.80, 0.30), (0.0, 0.5)],
        [SNOW] * 4,
        segments,
        sx=sx / 2,
        sz=sz / 2,
        exponent=exponent,
        waves={1: lip, 2: lip},
    )
    return mesh.transformed(np.diag([1.0, sy, 1.0]))


def fir_tier(rng, radius, y0, y1, segments, top, snow_wave=0.05, lean=(0.0, 0.0)) -> mk.Mesh:
    """One stepped fir tier as in zone 1: rounded green rim, snow on the upper part, wavy lip."""
    h = y1 - y0
    profile = [
        (0.0, y0 + 0.10 * h),  # underside, slightly hollow
        (0.78 * radius, y0),
        (radius, y0 + 0.09 * h),  # soft rim
        (0.72 * radius, y0 + 0.40 * h),  # green flank up to the snow
        (0.78 * radius, y0 + 0.45 * h),  # snow lip, sticks out a little
        (0.62 * radius, y0 + 0.58 * h),
    ]
    bands = [FIR, FIR, FIR, SNOW, SNOW]
    if top:
        profile += [(0.30 * radius, y1 - 0.08 * h), (0.0, y1)]  # round top, no spike
        bands += [SNOW, SNOW]
    else:
        profile += [(0.0, y1)]  # hidden inside the next tier
        bands += [SNOW]
    waves = {4: (snow_wave * h, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)}
    waves[3] = waves[4]
    mesh = mk.lathe(profile, bands, segments, phase=rng.random() * math.pi, waves=waves)
    return mesh.transformed(offset=(lean[0], 0.0, lean[1]))


def fir(rng, height, *, segments, tiers, base_radius, trunk_radius, trunk_height, top_share, overlap) -> mk.Mesh:
    """A stepped fir standing on the origin, `height` studs tall. The other sizes are shares of
    the height, as for the firs of zone 1."""
    mesh = mk.lathe(
        [(0.0, 0.0), (trunk_radius, 0.0), (trunk_radius * 0.9, trunk_height * 1.4), (0.0, trunk_height * 1.45)],
        [TRUNK, TRUNK, TRUNK],
        6,
        phase=rng.random(),
    )
    step = (1.0 - trunk_height) / (tiers - 1 + overlap)
    for i in range(tiers):
        y0 = trunk_height + i * step
        y1 = 1.0 if i == tiers - 1 else y0 + overlap * step
        radius = base_radius * (1.0 - (1.0 - top_share) * i / (tiers - 1)) * (0.95 + 0.1 * rng.random())
        lean = rng.normal(scale=0.025 * base_radius, size=2) * (i / max(1, tiers - 1))
        mesh = mesh.add(fir_tier(rng, radius, y0, y1, segments, i == tiers - 1, 0.05, lean))
    return mesh.transformed(np.eye(3) * height)
