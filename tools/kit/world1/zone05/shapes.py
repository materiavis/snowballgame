"""Shape helpers of set zone05 of the world1 kit (issue #151): broken rock, snow, edelweiss.

Only this set uses them. Rock of the Felsgrat is angular and faceted (flat-shaded, hard edges):
a column of polygon rings with the same corners all the way up, so its edges run from the foot to
the tip like the ribs of a real rock needle. Snow is round and smooth-shaded, or lies on the
faces that look up. Everything is drawn from the `rng` passed in: same seed, same mesh.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "shared"))

import meshkit as mk  # noqa: E402
from meshkit import FIR, ROCK, SNOW, WOOD  # noqa: E402


def align_y(direction) -> np.ndarray:
    """Rotation that turns the Y axis (the axis of a column) into `direction`."""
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


def facet(mesh: mk.Mesh) -> mk.Mesh:
    """Every triangle gets its own corners, so the baked light is flat per face: the hard edges
    of broken rock instead of the smooth look of snow. Same triangles, more vertices."""
    corners = mesh.vertices[mesh.faces].reshape(-1, 3)
    return mk.Mesh(corners, np.arange(len(corners)).reshape(-1, 3), mesh.materials.copy())


def snow_on_top(mesh: mk.Mesh, min_up: float, from_y: float) -> mk.Mesh:
    """Faces that look up (normal y above `min_up`) and lie above `from_y` become snow."""
    v = mesh.vertices[mesh.faces]
    normal = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    normal /= np.linalg.norm(normal, axis=1, keepdims=True) + 1e-12
    high = v[:, :, 1].mean(axis=1) > from_y
    mesh.materials = np.where((normal[:, 1] > min_up) & high, SNOW, mesh.materials)
    return mesh


def loft(rings, material, bottom=None, top=None) -> mk.Mesh:
    """A closed shell through polygon rings (bottom to top, each an (n, 3) array with the same
    n). `bottom` and `top` are the points the first and the last ring are closed to; without
    them a ring is closed to its middle."""
    n = len(rings[0])
    vertices = [np.asarray(ring, dtype=np.float64) for ring in rings]
    low = vertices[0].mean(axis=0) if bottom is None else np.asarray(bottom, dtype=np.float64)
    high = vertices[-1].mean(axis=0) if top is None else np.asarray(top, dtype=np.float64)
    points = np.vstack(vertices + [low[None, :], high[None, :]])
    low_i, high_i = len(points) - 2, len(points) - 1
    faces = []
    for j in range(n):
        k = (j + 1) % n
        faces.append((low_i, k, j))
        for i in range(len(rings) - 1):
            a, b = i * n, (i + 1) * n
            faces.append((a + j, a + k, b + k))
            faces.append((a + j, b + k, b + j))
        last = (len(rings) - 1) * n
        faces.append((last + j, last + k, high_i))
    return mk.orient_outward(mk.Mesh(points, np.array(faces), np.full(len(faces), material)))


def crag(
    rng,
    stations,
    *,
    sides,
    squash=1.0,
    lean=(0.0, 0.0),
    ledges=(),
    dip=0.0,
    top_dip=0.0,
    tip=None,
    column_jitter=0.16,
    ring_jitter=0.05,
    angle_jitter=0.30,
    material=ROCK,
) -> mk.Mesh:
    """One angular rock standing on y = 0, not yet faceted.

    stations: [(y, radius), ...] from the ground up, the outline of the rock. Every ring has the
    same `sides` corners at the same angles, so the edges run up the whole rock. `squash` narrows
    it on z, `lean` = (dx, dz) per stud of height tips it. ledges: [(y, depth, direction in
    radians)] steps the rock back by `depth` (share of the radius) on one side from y upward: a
    ledge on that side only, where snow can lie. `dip` tilts the rings like dipping rock layers
    (rise per stud, grows from 0 at the ground), `top_dip` tilts the top ring more: a sloping
    top face. `tip` = (dx, dy, dz) from the middle of the top ring closes the rock to a point;
    without it the top is a nearly flat face."""
    theta = rng.random() * 2 * math.pi + 2 * math.pi * (np.arange(sides) + angle_jitter * (rng.random(sides) - 0.5)) / sides
    column = 1.0 + column_jitter * 2 * (rng.random(sides) - 0.5)
    dip_dir = rng.random() * 2 * math.pi
    ys = [float(y) for y, _ in stations]
    rs = [float(r) for _, r in stations]
    height = ys[-1]
    # Ring heights: the stations, plus two rings close together at every ledge.
    marks = [(y, None) for y in ys]
    for y, depth, direction in ledges:
        if min(abs(float(y) - station) for station in ys) > 1e-6:
            marks.append((float(y), None))
        marks.append((float(y) + 0.02 * height, (depth, direction)))
    marks.sort(key=lambda m: m[0])
    rings = []
    for index, (y, cut) in enumerate(marks):
        if cut is not None:
            depth, direction = cut
            column = column * (1.0 - depth * np.clip(np.cos(theta - direction), 0.0, 1.0) ** 1.5)
        radius = float(np.interp(y, ys, rs)) * column * (1.0 + ring_jitter * 2 * (rng.random(sides) - 0.5))
        x = radius * np.cos(theta)
        z = radius * np.sin(theta) * squash
        grow = min(1.0, y / (0.25 * height))  # flat on the ground, layers dip further up
        slope = dip * grow + (top_dip if index == len(marks) - 1 else 0.0)
        ring_y = y + slope * (x * math.cos(dip_dir) + z * math.sin(dip_dir))
        rings.append(np.stack([x + lean[0] * y, ring_y, z + lean[1] * y], axis=1))
    top = None
    if tip is not None:
        top = rings[-1].mean(axis=0) + np.asarray(tip, dtype=np.float64)
    else:
        top = rings[-1].mean(axis=0) + np.array([0.0, 0.04 * height, 0.0])  # never quite flat
    return loft(rings, material, bottom=(0.0, 0.0, 0.0), top=top)


def stone(rng, size, *, sides=5, rings=2, material=ROCK) -> mk.Mesh:
    """A small broken stone around the origin (y from -size[1] / 2 to size[1] / 2), not yet
    faceted. `rings` = 2 or 3; few corners and a tipped top keep it angular."""
    theta = rng.random() * 2 * math.pi + 2 * math.pi * (np.arange(sides) + 0.4 * (rng.random(sides) - 0.5)) / sides
    column = 1.0 + 0.36 * (rng.random(sides) - 0.5)
    outline = [(-0.24, 0.92), (0.22, 0.74)] if rings == 2 else [(-0.30, 0.80), (0.02, 1.0), (0.30, 0.66)]
    tilt = rng.normal(scale=0.12, size=2)
    loops = []
    for y, radius in outline:
        r = radius * column * (1.0 + 0.16 * (rng.random(sides) - 0.5))
        x, z = r * np.cos(theta), r * np.sin(theta)
        loops.append(np.stack([x, y + (y + 0.5) * (tilt[0] * x + tilt[1] * z), z], axis=1))
    shift = 0.25 * (rng.random(2) - 0.5)
    mesh = loft(loops, material, bottom=(0.0, -0.5, 0.0), top=(shift[0], 0.5, shift[1]))
    return mesh.transformed(np.diag([size[0] / 2, size[1], size[2] / 2]))


def snow_mound(rng, radius_x, radius_z, height, segments, noise_amp=0.07) -> mk.Mesh:
    """A low round drift standing on the ground around the origin (smooth: snow)."""
    profile = [(0.0, 0.0), (1.0, 0.0), (0.80, 0.55), (0.42, 0.92), (0.0, 1.0)]
    noise = mk.Noise(rng, 4, 2.0, noise_amp)
    bulges = int(rng.integers(2, 5))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + noise_amp * np.cos(bulges * theta + bulge_phase)

    mesh = mk.lathe(profile, [SNOW] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]))


def star(rng, radius, points, thickness, material, *, inner=0.36, droop=0.10) -> mk.Mesh:
    """A flat star lying around the origin, looking up: the woolly white bracts of an edelweiss.
    Smooth-shaded, so the tips turn a little blue against white snow."""
    count = 2 * points
    theta = rng.random() * 2 * math.pi + 2 * math.pi * np.arange(count) / count
    reach = np.where(np.arange(count) % 2 == 0, radius * (0.82 + 0.36 * rng.random(count)), radius * inner)
    y = np.where(np.arange(count) % 2 == 0, -droop * radius, 0.0)
    ring = np.stack([reach * np.cos(theta), y, reach * np.sin(theta)], axis=1)
    return loft([ring], material, bottom=(0.0, -thickness, 0.0), top=(0.0, thickness, 0.0))


def edelweiss(rng, radius) -> mk.Mesh:
    """One edelweiss flower around the origin, looking up: a large and a small star of white
    bracts and a round middle. The shared palette has no yellow; the middle is the wood band."""
    outer = star(rng, radius, 6, 0.10 * radius, SNOW)
    inner = star(rng, 0.58 * radius, 5, 0.10 * radius, SNOW, inner=0.42, droop=0.0).transformed(offset=(0.0, 0.12 * radius, 0.0))
    r = 0.21 * radius
    middle = mk.lathe([(0.0, 0.0), (r, 0.0), (0.8 * r, 0.7 * r), (0.0, 1.05 * r)], [WOOD] * 3, 5, phase=rng.random())
    return outer.add(inner).add(middle.transformed(offset=(0.0, 0.16 * radius, 0.0)))


def leaf_tuft(rng, count, length, width, spread) -> mk.Mesh:
    """A rosette of pointed leaves growing out of the origin, the outer ones lying flatter."""
    mesh = mk.Mesh()
    start = rng.random() * 2 * math.pi
    for k in range(count):
        a = start + 2 * math.pi * k / count + 0.5 * (rng.random() - 0.5)
        out = spread * (0.75 + 0.5 * rng.random())
        size = length * (0.75 + 0.5 * rng.random())
        leaf = mk.lathe([(0.0, 0.0), (width, 0.38 * size), (0.0, size)], [FIR, FIR], 4, phase=math.pi / 4, sz=0.45)
        direction = np.array([math.cos(a) * out, 1.0, math.sin(a) * out])
        # The blade is wide along x: turn that across the way it leans, so its flat side looks up.
        mesh = mesh.add(leaf.transformed(align_y(direction) @ mk.rot_y(-math.degrees(a) - 90.0)))
    return mesh


def fit(meshes, size):
    """Scales the meshes together about the origin's axes so their common bounding box gets
    `size` (x, y, z). Returns the scaled meshes: a group built by eye gets its exact footprint."""
    points = np.vstack([m.vertices for m in meshes])
    lo, hi = points.min(axis=0), points.max(axis=0)
    scale = np.asarray(size, dtype=np.float64) / (hi - lo)
    return [m.transformed(np.diag(scale)) for m in meshes]
