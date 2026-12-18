"""Shape helpers of set zone03 of the world1 kit (issue #145): timbers, logs, snow and roofs.

Used by generate.py and hut.py of this set only. Everything is built in studs, Y up, front +Z.
Timbers are faceted (every triangle has its own corners), so a beam keeps hard edges and its top
is lighter than its sides in the baked light; logs, stones and snow are smooth and round.
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
from meshkit import SNOW, TRUNK, WOOD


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
    """Cuts everything below the ground flat: a post or drift sunk a little stands on y = 0."""
    mesh.vertices[:, 1] = np.maximum(mesh.vertices[:, 1], 0.0)
    return mesh


def facet(mesh: mk.Mesh) -> mk.Mesh:
    """Gives every triangle its own corners: hard edges, the triangle count stays."""
    vertices = mesh.vertices[mesh.faces].reshape(-1, 3)
    return mk.Mesh(vertices, np.arange(len(vertices)).reshape(-1, 3), mesh.materials.copy())


def loft(rings, material) -> mk.Mesh:
    """A closed shell through cross-sections with the same number of corners (each convex)."""
    rings = [np.asarray(ring, dtype=np.float64) for ring in rings]
    n = len(rings[0])
    faces = []
    for i in range(len(rings) - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            c, d = (i + 1) * n + (j + 1) % n, (i + 1) * n + j
            faces += [(a, b, c), (a, c, d)]
    last = (len(rings) - 1) * n
    for j in range(1, n - 1):
        faces.append((0, j + 1, j))
        faces.append((last, last + j, last + j + 1))
    mesh = mk.Mesh(np.vstack(rings), np.array(faces), np.full(len(faces), material))
    return mk.orient_outward(mesh)


def prism(polygon, z0, z1, material) -> mk.Mesh:
    """A convex polygon in the XY plane between two depths, with hard edges."""
    polygon = np.asarray(polygon, dtype=np.float64)
    rings = [np.column_stack([polygon, np.full(len(polygon), z)]) for z in (z0, z1)]
    return facet(loft(rings, material))


def box(lo, hi, material) -> mk.Mesh:
    """A squared timber or stone with hard edges: 12 triangles."""
    return prism([(lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1])], lo[2], hi[2], material)


def beam(start, end, width, depth, material) -> mk.Mesh:
    """A squared timber from one point to another (a brace, a ladder rail): 12 triangles."""
    start, end = np.asarray(start, dtype=np.float64), np.asarray(end, dtype=np.float64)
    length = float(np.linalg.norm(end - start))
    upright = box((-width / 2, 0.0, -depth / 2), (width / 2, length, depth / 2), material)
    return upright.transformed(align_y(end - start), offset=start)


def log(rng, radius, length, segments, *, bark=TRUNK, cut=WOOD) -> mk.Mesh:
    """A round log lying along Z around the origin: dark bark, light cut ends."""
    half = length / 2
    profile = [(0.0, -half), (radius, -half), (radius, half), (0.0, half)]
    mesh = mk.lathe(profile, [cut, bark, cut], segments, phase=rng.random() * math.pi)
    return mesh.transformed(mk.rot_x(90))


def post(rng, radius, height, segments, *, cap=0.30, material=TRUNK) -> mk.Mesh:
    """A thick round post standing on y = 0 (sunk a little) with a round snow cap on top."""
    profile = [
        (0.0, -0.2),
        (radius * 1.08, -0.2),
        (radius * 0.94, height - cap),
        (radius * 1.30, height - cap * 0.8),
        (radius * 1.12, height - cap * 0.2),
        (0.0, height),
    ]
    return mk.lathe(profile, [material, material, SNOW, SNOW, SNOW], segments, phase=rng.random() * math.pi)


def soft_block(size, material, *, segments=8, exponent=0.3, bevel=0.25) -> mk.Mesh:
    """A soft-edged block standing on y = 0 around the origin, exactly size = (x, y, z)."""
    w, h, d = size
    phase = math.pi / segments
    theta = phase + 2 * math.pi * np.arange(segments) / segments
    sx = w / 2 / np.max(np.abs(np.cos(theta)) ** exponent)
    sz = d / 2 / np.max(np.abs(np.sin(theta)) ** exponent)
    inset = 1 - bevel / (min(w, d) / 2)
    profile = [(0.0, 0.0), (1.0, 0.0), (1.0, h - bevel), (inset, h), (0.0, h)]
    return mk.lathe(profile, [material] * 4, segments, phase=phase, sx=sx, sz=sz, exponent=exponent)


def blob(rng, size, material, *, segments=7, cap=None, exponent=1.0, noise_amp=0.10) -> mk.Mesh:
    """A lumpy round chunk around the origin, `size` = (x, y, z). `cap` colours the top (snow)."""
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


def snow_mound(rng, radius_x, radius_z, height, segments, *, noise_amp=0.08, material=SNOW) -> mk.Mesh:
    """A low drift (or a heap of loose hay) standing on the ground around the origin."""
    profile = [(0.0, 0.0), (1.0, 0.0), (0.80, 0.55), (0.42, 0.92), (0.0, 1.0)]
    noise = mk.Noise(rng, 4, 2.0, noise_amp)
    bulges = int(rng.integers(2, 5))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * np.cos(bulges * theta + bulge_phase)

    mesh = mk.lathe(profile, [material] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]))


def snow_cap(rng, length_x, length_z, height, *, segments=8) -> mk.Mesh:
    """A soft cap of snow lying on a beam, a log or a ridge, standing on y = 0."""
    profile = [(0.0, 0.0), (1.0, 0.05), (0.8, 0.6), (0.0, 1.0)]
    cap = mk.lathe(profile, [SNOW] * 3, segments, phase=rng.random() * 0.4, exponent=0.6)
    return cap.transformed(np.diag([length_x / 2, height, length_z / 2]))


def gable_roof(rng, eave_x, eave_y, ridge_y, z0, z1, *, wood=0.5, snow=0.9, rings=6, lip=0.4):
    """A gable roof with the ridge along Z over x = 0: two wooden slabs and a thick snow cover
    with a round, wavy lip at the eaves. (eave_x, eave_y) is the lower edge of the underside,
    ridge_y the underside at the ridge. Returns (wood mesh, snow mesh, y of the top of the snow)."""
    run = math.hypot(eave_x, ridge_y - eave_y)
    along = np.array([eave_x, eave_y - ridge_y]) / run  # from the ridge down to the eave
    normal = np.array([-along[1], along[0]])  # out of the roof
    slope = (ridge_y - eave_y) / eave_x

    def point(s, n, side):
        p = np.array([0.0, ridge_y]) + along * s + normal * n
        return (side * p[0], p[1])

    timber, cover = mk.Mesh(), mk.Mesh()
    crest = ridge_y
    over = 0.35  # the snow hangs over the gable ends a little
    steps = np.linspace(z0, z1, rings - 2)
    depths = np.concatenate([[z0 - over], steps, [z1 + over]])
    for side in (1, -1):
        slab = [point(0.0, 0.0, side), point(run, 0.0, side), point(run, wood, side), point(-wood * slope, wood, side)]
        timber = timber.add(prism(slab, z0, z1, WOOD))
        sections = []
        for k, z in enumerate(depths):
            end = k in (0, len(depths) - 1)
            thick = snow * (0.55 if end else 0.92 + 0.16 * rng.random())
            hang = lip * (0.3 if end else 0.6 + 0.8 * rng.random())
            top = wood + thick
            crown = top - 0.22 * thick  # the ridge is rounded off, not a sharp edge
            section = [
                point(-wood * slope, wood, side),
                point(-crown * slope, crown, side),
                point(0.07 * run, top, side),
                point(0.6 * run, top, side),
                point(run + hang - 0.15 * thick, wood + 0.8 * thick, side),
                point(run + hang, wood + 0.35 * thick, side),
                point(run + hang - 0.2, wood - 0.25, side),
            ]
            sections.append([(x, y, z) for x, y in section])
            crest = max(crest, max(y for _, y in section))
        cover = cover.add(loft(sections, SNOW))
    return timber, cover, crest
