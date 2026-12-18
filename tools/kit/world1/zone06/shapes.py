"""Shape helpers of set zone06 of the world1 kit (issue #146): machine parts, snow and tones.

Used by generate.py and machines.py of this set only. Everything is built in studs, Y up,
front +Z. Machine parts are faceted (every triangle has its own corners), so a plate keeps hard
edges and its top is lighter than its sides in the baked light; tubes, wheels and snow are
smooth and round.

Tones: the shared palette (meshkit) has six bands and nothing dark, so a rubber track would be
the brown of a tree trunk and a window the grey of a rock. The palette already holds the shadow
of every band in its dark columns. A tone is a material number of this set that `tone_uv` maps
to a band of the shared palette with a fixed share of the baked light. The texture stays the
shared `world1_palette.png`, byte for byte; only where a mesh looks into it changes.
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
from meshkit import ROCK, SNOW, TRUNK, WOOD

# Tone materials of this set (numbers after the six bands of the shared palette).
RUBBER, GLASS, LAMP, BEACON, STEEL, HOLLOW = 6, 7, 8, 9, 10, 11
# tone -> (band, share of the baked light, light added, fixed height gradient or None)
TONES = {
    RUBBER: (TRUNK, 0.14, 0.00, None),  # tracks, tyres, hoses: the deep shadow of the trunk band
    GLASS: (ROCK, 0.30, 0.02, 0.0),  # windows: the deep, blue shadow of the rock band
    LAMP: (SNOW, 0.00, 1.00, 1.0),  # headlights: always the lightest snow
    BEACON: (WOOD, 0.20, 0.80, 1.0),  # warning lights: the lightest wood (amber)
    STEEL: (ROCK, 0.55, 0.00, 0.0),  # dark machine steel: the half shadow of the rock band
    HOLLOW: (ROCK, 0.10, 0.00, 0.0),  # the inside of a barrel: the deepest shadow of the rock band
}


def tone_uv(material, t, light):
    """The `uv` of meshkit.bake for this set: bands as in meshkit, tones as in TONES."""
    band = np.array(material, dtype=np.int64)
    t = np.array(t, dtype=np.float64)
    light = np.array(light, dtype=np.float64)
    for i, value in enumerate(band):
        tone = TONES.get(int(value))
        if tone is None:
            continue
        band[i] = tone[0]
        light[i] = tone[2] + tone[1] * light[i]
        if tone[3] is not None:
            t[i] = tone[3]
    return mk.band_uv(band, t, light)


def band_of(material: int) -> int:
    """The palette band a material or tone of this set is drawn with."""
    return TONES[material][0] if material in TONES else material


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


def loft(rings, material, *, hard=True) -> mk.Mesh:
    """A closed shell through cross-sections with the same number of corners (each convex).
    `material` is one material or one per segment between two rings; the end caps take the
    material of the segment next to them."""
    rings = [np.asarray(ring, dtype=np.float64) for ring in rings]
    n, count = len(rings[0]), len(rings) - 1
    per_segment = [material] * count if np.isscalar(material) else list(material)
    assert len(per_segment) == count
    faces, materials = [], []
    for i in range(count):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            c, d = (i + 1) * n + (j + 1) % n, (i + 1) * n + j
            faces += [(a, b, c), (a, c, d)]
            materials += [per_segment[i]] * 2
    last = count * n
    for j in range(1, n - 1):
        faces.append((0, j + 1, j))
        materials.append(per_segment[0])
        faces.append((last, last + j, last + j + 1))
        materials.append(per_segment[-1])
    mesh = mk.orient_outward(mk.Mesh(np.vstack(rings), np.array(faces), np.array(materials)))
    return facet(mesh) if hard else mesh


def prism(polygon, z0, z1, material) -> mk.Mesh:
    """A convex polygon in the XY plane between two depths, with hard edges."""
    polygon = np.asarray(polygon, dtype=np.float64)
    return loft([np.column_stack([polygon, np.full(len(polygon), z)]) for z in (z0, z1)], material)


def side_prism(outline, x0, x1, material) -> mk.Mesh:
    """A convex outline of (z, y) points, seen from the side, between two x: a track, a cab."""
    return loft([[(x, y, z) for z, y in outline] for x in (x0, x1)], material)


def box(lo, hi, material) -> mk.Mesh:
    """A block with hard edges: 12 triangles."""
    return prism([(lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1])], lo[2], hi[2], material)


def beam(start, end, width, depth, material) -> mk.Mesh:
    """A squared bar from one point to another (a strut, a push arm): 12 triangles."""
    start, end = np.asarray(start, dtype=np.float64), np.asarray(end, dtype=np.float64)
    length = float(np.linalg.norm(end - start))
    upright = box((-width / 2, 0.0, -depth / 2), (width / 2, length, depth / 2), material)
    return upright.transformed(align_y(end - start), offset=start)


def panel(corners, thickness, material, outward) -> mk.Mesh:
    """A flat plate on a face: four corners in a plane, raised by `thickness` towards
    `outward` (a rough direction away from the body). A window, a lamp: 12 triangles."""
    corners = np.asarray(corners, dtype=np.float64)
    normal = np.cross(corners[1] - corners[0], corners[3] - corners[0])
    normal /= np.linalg.norm(normal)
    if normal @ np.asarray(outward, dtype=np.float64) < 0:
        normal = -normal
    return loft([corners - normal * 0.03, corners + normal * thickness], material)


def plank(path, widths, thickness, material) -> mk.Mesh:
    """A bent board with hard edges: cross-sections along a path of (y, z) points, as wide as
    `widths` along X and as thick as `thickness` across the path (a ski, a blade). `material`
    is one material or one per segment."""
    path = np.asarray(path, dtype=np.float64)
    tangent = np.gradient(path, axis=0)
    tangent /= np.linalg.norm(tangent, axis=1, keepdims=True)
    count = len(path)
    widths = np.broadcast_to(np.asarray(widths, dtype=np.float64), (count,))
    thickness = np.broadcast_to(np.asarray(thickness, dtype=np.float64), (count,))
    rings = []
    for (y, z), (ty, tz), w, th in zip(path, tangent, widths, thickness):
        ny, nz = -tz * th / 2, ty * th / 2  # across the path, in the YZ plane
        rings.append([(-w / 2, y - ny, z - nz), (w / 2, y - ny, z - nz), (w / 2, y + ny, z + nz), (-w / 2, y + ny, z + nz)])
    return loft(rings, material)


def tube(start, end, radius, segments, material, *, end_radius=None, phase=0.0) -> mk.Mesh:
    """A round bar from one point to another (a leg, a hose, a mast)."""
    start, end = np.asarray(start, dtype=np.float64), np.asarray(end, dtype=np.float64)
    length = float(np.linalg.norm(end - start))
    r1 = radius if end_radius is None else end_radius
    upright = mk.lathe([(0.0, 0.0), (radius, 0.0), (r1, length), (0.0, length)], [material] * 3, segments, phase=phase)
    return upright.transformed(align_y(end - start), offset=start)


def wheel(radius, width, segments, rim, face) -> mk.Mesh:
    """A wheel around the origin with its axle along X: `rim` on the tread, `face` on both sides."""
    half = width / 2
    upright = mk.lathe([(0.0, -half), (radius, -half), (radius, half), (0.0, half)], [face, rim, face], segments, phase=math.pi / segments)
    return upright.transformed(mk.rot_z(90))


def soft_block(size, material, *, top=None, segments=8, exponent=0.3, bevel=0.2) -> mk.Mesh:
    """A soft-edged block standing on y = 0 around the origin, exactly size = (x, y, z).
    `top` colours the bevel and the top face (snow lying on it)."""
    w, h, d = size
    phase = math.pi / segments
    theta = phase + 2 * math.pi * np.arange(segments) / segments
    sx = w / 2 / np.max(np.abs(np.cos(theta)) ** exponent)
    sz = d / 2 / np.max(np.abs(np.sin(theta)) ** exponent)
    inset = 1 - bevel / (min(w, d) / 2)
    cover = material if top is None else top
    profile = [(0.0, 0.0), (1.0, 0.0), (1.0, h - bevel), (inset, h), (0.0, h)]
    return mk.lathe(profile, [material, material, cover, cover], segments, phase=phase, sx=sx, sz=sz, exponent=exponent)


def blob(rng, size, material, *, segments=7, exponent=1.0, noise_amp=0.10) -> mk.Mesh:
    """A lumpy round chunk around the origin, `size` = (x, y, z)."""
    profile = [(0.0, -0.5), (0.76, -0.32), (1.0, 0.0), (0.72, 0.34), (0.0, 0.5)]
    noise = mk.Noise(rng, 4, 2.4, noise_amp)
    bulges = int(rng.integers(2, 4))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * 0.9 * np.cos(bulges * theta + bulge_phase)

    mesh = mk.lathe(profile, [material] * 4, segments, phase=rng.random() * math.pi, exponent=exponent, radial=radial)
    return mesh.transformed(np.diag([size[0] / 2, size[1], size[2] / 2]))


def snow_mound(rng, radius_x, radius_z, height, segments, *, noise_amp=0.08, profile=None) -> mk.Mesh:
    """A low drift (or a heap) standing on the ground around the origin."""
    profile = profile or [(0.0, 0.0), (1.0, 0.0), (0.80, 0.55), (0.42, 0.92), (0.0, 1.0)]
    noise = mk.Noise(rng, 4, 2.0, noise_amp)
    bulges = int(rng.integers(2, 5))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * np.cos(bulges * theta + bulge_phase)

    mesh = mk.lathe(profile, [SNOW] * (len(profile) - 1), segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]))


def snow_cap(rng, length_x, length_z, height, *, segments=8) -> mk.Mesh:
    """A soft cap of snow lying on a roof, an arm or a barrel, standing on y = 0."""
    profile = [(0.0, 0.0), (1.0, 0.05), (0.8, 0.6), (0.0, 1.0)]
    cap = mk.lathe(profile, [SNOW] * 3, segments, phase=rng.random() * 0.4, exponent=0.6)
    return cap.transformed(np.diag([length_x / 2, height, length_z / 2]))
