"""Shape helpers of set zone04 of the world1 kit (issue #150): the building blocks the part
builders in generate.py put together. Smooth shapes (snow, shore stones, reed, larch) are lathe
shapes of ../shared/meshkit; ice is built from flat plates and shown faceted.

Holds no part, no size of the issue and no seed: those are in generate.py.
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
from meshkit import SNOW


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


def sunk(mesh: mk.Mesh, depth: float) -> mk.Mesh:
    """Stands a mesh `depth` deep in the ground and cuts it flat there: a tipped plate rests on
    a flat edge instead of on one corner."""
    mesh.vertices[:, 1] -= mesh.vertices[:, 1].min() + depth
    return on_ground(mesh)


def bounds(mesh: mk.Mesh):
    return mesh.vertices.min(axis=0), mesh.vertices.max(axis=0)


def facet(mesh: mk.Mesh) -> mk.Mesh:
    """Every triangle gets its own corners, so the baked light is flat per face: the hard edges
    of broken ice instead of the smooth look of snow. Same triangles, more vertices."""
    corners = mesh.vertices[mesh.faces].reshape(-1, 3)
    return mk.Mesh(corners, np.arange(len(corners)).reshape(-1, 3), mesh.materials.copy())


def face_normals(mesh: mk.Mesh) -> np.ndarray:
    v = mesh.vertices[mesh.faces]
    normal = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    return normal / (np.linalg.norm(normal, axis=1, keepdims=True) + 1e-12)


def snow_on_top(mesh: mk.Mesh, min_up: float) -> mk.Mesh:
    """Faces that look up (normal y above `min_up`) become snow."""
    mesh.materials = np.where(face_normals(mesh)[:, 1] > min_up, SNOW, mesh.materials)
    return mesh


def slice_points(mesh: mk.Mesh, y0: float, y1: float) -> np.ndarray:
    """The corners of the part of a mesh that lies between two heights: its vertices in the band
    and the points where its edges cross the two heights. A contact box around them fits the
    band exactly, also where a large flat face has no vertex of its own in the band."""
    v = mesh.vertices
    points = [v[(v[:, 1] >= y0) & (v[:, 1] <= y1)]]
    tri = mesh.faces
    edges = np.vstack([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    a, b = v[edges[:, 0]], v[edges[:, 1]]
    for level in (y0, y1):
        crossing = (a[:, 1] - level) * (b[:, 1] - level) < 0
        t = (level - a[crossing, 1]) / (b[crossing, 1] - a[crossing, 1])
        points.append(a[crossing] + (b[crossing] - a[crossing]) * t[:, None])
    return np.vstack(points)


def beam(a, b, r0, r1, segments, material, *, end=None, phase=0.0) -> mk.Mesh:
    """A round bar from point a to point b, radius r0 at a and r1 at b; `end` colours the face at b."""
    a, b = np.asarray(a, dtype=np.float64), np.asarray(b, dtype=np.float64)
    length = float(np.linalg.norm(b - a))
    bands = [material, material, material if end is None else end]
    mesh = mk.lathe([(0.0, 0.0), (r0, 0.0), (r1, length), (0.0, length)], bands, segments, phase=phase)
    return mesh.transformed(align_y(b - a), offset=a)


def snow_mound(rng, radius_x, radius_z, height, segments, noise_amp=0.10) -> mk.Mesh:
    """A low round snow drift standing on the ground around the origin (smooth: snow)."""
    noise = mk.Noise(rng, 4, 2.0, noise_amp)
    bulges = int(rng.integers(2, 5))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * np.cos(bulges * theta + bulge_phase)

    profile = [(0.0, 0.0), (1.0, 0.0), (0.80, 0.55), (0.42, 0.92), (0.0, 1.0)]
    mesh = mk.lathe(profile, [SNOW] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]))


def round_stone(rng, size, segments, material, *, snow_from=None) -> mk.Mesh:
    """A water-rounded shore stone around the origin, `size` = (x, y, z), standing on y = 0:
    a smooth flat oval, widest a little below its middle. `snow_from` (share of the height) puts
    a snow cap with a small lip on it."""
    sx, sy, sz = size
    profile = [(0.0, 0.0), (0.70, 0.07), (1.0, 0.42)]
    bands = [material, material]
    waves = None
    if snow_from is None:
        profile += [(0.74, 0.84), (0.0, 1.0)]
        bands += [material, material]
    else:
        profile += [(0.88, snow_from), (0.93, snow_from + 0.05), (0.52, 0.93), (0.0, 1.0)]
        bands += [material, SNOW, SNOW, SNOW]
        lip = (0.035, int(rng.integers(2, 5)), rng.random() * 2 * math.pi)
        waves = {3: lip, 4: lip}
    noise = mk.Noise(rng, 3, 1.6, 0.05)

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points)

    mesh = mk.lathe(profile, bands, segments, phase=rng.random() * math.pi, waves=waves, radial=radial)
    return mesh.transformed(np.diag([sx / 2, sy, sz / 2]))


def shard_outline(rng, width, height, corners, *, peak=0.0) -> np.ndarray:
    """The outline of a broken ice plate in its own plane (x right, y up, around the origin):
    an uneven polygon. `peak` pulls the corner nearest to the top up into a point."""
    start = rng.random() * 2 * math.pi
    angles = start + 2 * math.pi * (np.arange(corners) + 0.5 * (rng.random(corners) - 0.5)) / corners
    reach = 0.78 + 0.30 * rng.random(corners)
    top = int(np.argmax(np.sin(angles)))
    reach[top] = 1.0 + peak
    return np.stack([np.cos(angles) * reach * width / 2, np.sin(angles) * reach * height / 2], axis=1)


def plate(rng, outline, thickness, material, *, relief=0.0, bevel=0.0, inner=0.0) -> mk.Mesh:
    """A flat plate of broken ice: the polygon `outline` (seen from the centre, in the XY plane)
    with the given thickness along Z. `bevel` breaks the edge between face and rim, `inner` adds a
    ring of corners at that share of the outline, and `relief` pushes the inner corners and the
    middle out of the face, so the two large faces break into facets that catch the light."""
    outline = np.asarray(outline, dtype=np.float64)
    count = len(outline)
    # Counter-clockwise seen from +Z, so the front face looks to +Z.
    x, y = outline[:, 0], outline[:, 1]
    if (x * np.roll(y, -1) - np.roll(x, -1) * y).sum() < 0:
        outline = outline[::-1]
    centre = outline.mean(axis=0)
    spoke = outline - centre
    half = thickness / 2
    vertices, faces = [], []

    def ring(points, z):
        first = len(vertices)
        vertices.extend((px, py, pz) for (px, py), pz in zip(points, np.broadcast_to(z, count)))
        return [first + i for i in range(count)]

    def face_side(sign):
        rings = [ring(outline, sign * (half - bevel))]
        if bevel > 0:
            shrink = 1.0 - bevel / np.linalg.norm(spoke, axis=1, keepdims=True)
            rings.append(ring(centre + spoke * shrink, sign * half))
        if inner > 0:
            rings.append(ring(centre + spoke * inner, sign * (half + relief * rng.random(count))))
        middle = len(vertices)
        shift = (rng.random(2) - 0.5) * 0.3 * np.abs(spoke).mean(axis=0) if relief > 0 else np.zeros(2)
        vertices.append((centre[0] + shift[0], centre[1] + shift[1], sign * (half + relief * (0.4 + 0.6 * rng.random()))))
        side = []
        for outer, inside in zip(rings, rings[1:]):
            for i in range(count):
                j = (i + 1) % count
                side += [(inside[i], outer[i], outer[j]), (inside[i], outer[j], inside[j])]
        last = rings[-1]
        side += [(middle, last[i], last[(i + 1) % count]) for i in range(count)]
        faces.extend(side if sign > 0 else [tri[::-1] for tri in side])
        return rings[0]

    front, back = face_side(1.0), face_side(-1.0)
    for i in range(count):
        j = (i + 1) % count
        faces += [(front[i], back[i], back[j]), (front[i], back[j], front[j])]
    mesh = mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), material))
    return mk.orient_outward(mesh)


def blade(length, width, thick, bend, material, tip_material, tip_from, *, phase=0.0) -> mk.Mesh:
    """A reed leaf standing on the origin along +Y: a flat tapered blade with a ridge, bowing
    towards +Z by `bend` at its tip. Above `tip_from` (share of the length) it is `tip_material`."""
    profile = [(0.0, 0.0), (1.0, 0.0), (0.92, 0.40 * length), (0.66, tip_from * length), (0.0, length)]
    mesh = mk.lathe(profile, [material, material, material, tip_material], 4, phase=phase, sx=width / 2, sz=thick / 2)
    mesh.vertices[:, 2] += bend * (mesh.vertices[:, 1] / length) ** 2
    return mesh


def cattail_head(radius, length, segments, material, *, phase=0.0) -> mk.Mesh:
    """The brown seed head of a reed (cattail) along +Y from y = 0, with a snow cap on its end."""
    profile = [
        (0.0, 0.0),
        (0.82 * radius, 0.05 * length),
        (radius, 0.18 * length),
        (radius, 0.70 * length),
        (1.12 * radius, 0.74 * length),  # snow lip
        (0.62 * radius, 0.93 * length),
        (0.0, length),
    ]
    return mk.lathe(profile, [material, material, material, SNOW, SNOW, SNOW], segments, phase=phase)


def bough(length, width, thick, droop, upturn, material) -> mk.Mesh:
    """One branch of the larch from the origin along +X: a flat pad of needles, widest near the
    trunk, that hangs a little (`droop`) and turns up at its tip (`upturn`, both shares of the
    length). Five sides with a flat one on top, where the snow lies."""
    profile = [(0.0, 0.0), (0.72, 0.07 * length), (1.0, 0.36 * length), (0.74, 0.72 * length), (0.0, length)]
    # Lathe corners at 144, 216, 288, 0 and 72 degrees: the edge around 180 degrees is the top
    # once the shape is laid down along +X.
    mesh = mk.lathe(profile, [material] * 4, 5, phase=math.radians(144.0), sx=thick / 2, sz=width / 2)
    mesh = mesh.transformed(mk.rot_z(-90.0))
    share = np.clip(mesh.vertices[:, 0] / length, 0.0, 1.0)
    mesh.vertices[:, 1] += length * (upturn * share**2 - droop * np.sin(0.9 * math.pi * share))
    return snow_on_top(mesh, 0.8)
