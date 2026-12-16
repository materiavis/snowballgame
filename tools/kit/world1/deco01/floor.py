"""The round floor of the village square, SquareFloor_1 (issue #193): one mesh of set deco01.

One solid hard plate like concrete, 100 studs across and 0.2 high, with no snow on it (Look
review of 2026-12-16 on PR #211). Its top is flat. The mesh is the top and the edge only: it
has no underside (see UNDERSIDE below). The slab pattern (joints in rings and rays)
is colour only: every vertex of the pattern lies at the same height, and the joints are darker
places in the rock band of the kit palette. The edge is a plain chamfer with no step, never
higher than the top; with smooth normals it is shaded like a soft edge. No lights (look
reference: lights only on large firs and stations).

How the pattern is made without a texture of its own: the kit has one palette texture, so a
joint cannot be painted. Each slab is its own flat polygon. Its outline lies on the middle
lines of the joints and has the joint colour (dark); a second outline JOINT studs inside it has
the slab's colour (light). The strip between the two is a soft gradient, the joint. Slabs next
to each other share the dark outline, so the top has no gaps and no T-joints.

Built directly in studs: 1 unit = 1 stud, Y up, front +Z, origin at the bottom centre. The
shape is the same after a turn of 60 degrees, so it has no front of its own; the shade of each
slab is drawn from the seed, and that makes the mesh one that the check can tell from a turned
one. Everything is drawn from one seed in a fixed order: the same seed gives the same mesh.
generate.py writes it, check.py rebuilds it to compare with the .glb.
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
from meshkit import ROCK

SEED = 19301
DIAMETER = 100.0
HEIGHT = 0.2
BUDGET = 1200

# The edge, from the ground up: (radius, height). The last point is the rim of the flat top.
# A plain chamfer: a second ring in the edge would cost 96 triangles, and they are spent on the
# inner joint rings instead, which showed their corners with 24 vertices (owner, 2026-12-16).
#
# No underside (decision of the Development Manager on PR #211, 2026-12-16): the plate lies on
# the snow ground at y 0, so its underside is never seen and would lie in the plane of the
# ground top, where it could only flicker against it. Its 48 triangles pay for the rounder ring
# in the middle. The mesh is therefore open at the bottom: its only open border is the lowest
# ring of the edge, on the ground.
EDGE_SEGMENTS = 48  # a multiple of 4: vertices lie on the x and z axes, the box is exactly 100
EDGE_PROFILE = [(DIAMETER / 2, 0.0), (49.6, HEIGHT)]
TOP_R = EDGE_PROFILE[-1][0]

# The pattern: a round slab in the middle and three rings of slabs around it. Each entry is
# (outer radius of the ring's joint, vertices on that joint, slabs in the ring, angle of its
# first ray). The rays of a ring never meet the rays of the next one (a bond, like bricks), and
# the slabs are about as long as they are wide (about 14 studs) in every ring. A joint ring is
# no further from a true circle than 0.08 studs (36 vertices at radius 8, 48 from 21.5 on).
CENTRE_R, CENTRE_SEGMENTS = 8.0, 36
RINGS = [
    (21.5, 48, 6, 30.0),
    (35.5, 48, 12, 15.0),
    (TOP_R, EDGE_SEGMENTS, 24, 7.5),
]
JOINT = 0.6  # studs from the middle of a joint to the full slab colour (a joint is 1.2 wide)

# Colours: palette band rock, look reference #7C7FA8 (dark, t = 0) to #B9BCD9 (light, t = 1).
# The baked light stays at 1, so no colour of the plate is darker than #7C7FA8.
LIGHT = 1.0
JOINT_T = 0.0
SLAB_T = (0.8, 1.0)  # each slab draws its own shade from the seed


class _Builder:
    def __init__(self):
        self.vertices: list[tuple[float, float, float]] = []
        self.tone: list[float] = []
        self.faces: list[tuple[int, int, int]] = []

    def vertex(self, radius: float, degrees: float, y: float, tone: float) -> int:
        a = math.radians(degrees)
        # Exact zeros and radii on the axes, so the bounding box is exactly the diameter.
        c, s = round(math.cos(a), 15), round(math.sin(a), 15)
        self.vertices.append((radius * c, y, radius * s))
        self.tone.append(tone)
        return len(self.vertices) - 1

    def ring(self, radius: float, count: int, y: float, tone: float) -> list[int]:
        return [self.vertex(radius, 360.0 * k / count, y, tone) for k in range(count)]

    def quad(self, a: int, b: int, c: int, d: int):
        self.faces.append((a, b, c))
        self.faces.append((a, c, d))

    def bridge(self, lower: list[tuple[float, int]], upper: list[tuple[float, int]]):
        """Triangles between two open chains of (angle, vertex), both with rising angles."""
        i = j = 0
        while i < len(lower) - 1 or j < len(upper) - 1:
            step_lower = j == len(upper) - 1 or (i < len(lower) - 1 and lower[i + 1][0] <= upper[j + 1][0])
            if step_lower:
                self.faces.append((lower[i][1], lower[i + 1][1], upper[j][1]))
                i += 1
            else:
                self.faces.append((lower[i][1], upper[j + 1][1], upper[j][1]))
                j += 1


def _arc(ring: list[int], start_deg: float, end_deg: float) -> list[tuple[float, int]]:
    """The vertices of a joint ring from start to end, as (angle, vertex). Both ends must lie
    on a vertex of the ring: that is what keeps the plate free of T-joints."""
    step = 360.0 / len(ring)
    first, last = start_deg / step, end_deg / step
    if abs(first - round(first)) > 1e-9 or abs(last - round(last)) > 1e-9:
        raise ValueError(f"a ray at {start_deg} or {end_deg} degrees does not meet a vertex of its ring")
    return [(k * step, ring[k % len(ring)]) for k in range(round(first), round(last) + 1)]


def _inset_arc(b: _Builder, arc: list[tuple[float, int]], radius: float, tone: float) -> list[tuple[float, int]]:
    """The slab's own outline next to a joint arc: the same angles, but the two ends stand
    JOINT away from the rays (measured across the ray, so a ray's joint is as wide as a ring's)."""
    shift = math.degrees(math.asin(JOINT / radius))
    angles = [angle for angle, _ in arc]
    angles[0] += shift
    angles[-1] -= shift
    return [(angle, b.vertex(radius, angle, HEIGHT, tone)) for angle in angles]


def build(seed: int = SEED):
    """The floor: (mesh, shade per vertex, slabs). `slabs` lists every slab as
    {"ring": 0 (middle) .. 3, "angle": the middle of the slab in degrees, "tone": its shade}."""
    rng = np.random.default_rng(seed)
    b = _Builder()
    slabs = []

    def slab_tone():
        return SLAB_T[0] + (SLAB_T[1] - SLAB_T[0]) * float(rng.random())

    # The slab in the middle: its joint ring, its own outline inside, a fan to the centre.
    inner_ring = b.ring(CENTRE_R, CENTRE_SEGMENTS, HEIGHT, JOINT_T)
    tone = slab_tone()
    slabs.append({"ring": 0, "angle": 0.0, "tone": tone})
    own = b.ring(CENTRE_R - JOINT, CENTRE_SEGMENTS, HEIGHT, tone)
    centre = b.vertex(0.0, 0.0, HEIGHT, tone)
    for k in range(CENTRE_SEGMENTS):
        n = (k + 1) % CENTRE_SEGMENTS
        b.quad(own[k], own[n], inner_ring[n], inner_ring[k])
        b.faces.append((centre, own[n], own[k]))

    # The rings of slabs. The last ring's outer joint is the rim of the top.
    inner_r = CENTRE_R
    for index, (outer_r, count, slab_count, first_ray) in enumerate(RINGS, start=1):
        outer_ring = b.ring(outer_r, count, HEIGHT, JOINT_T)
        span = 360.0 / slab_count
        for s in range(slab_count):
            start, end = first_ray + s * span, first_ray + (s + 1) * span
            tone = slab_tone()
            slabs.append({"ring": index, "angle": (start + end) / 2 % 360.0, "tone": tone})
            low, high = _arc(inner_ring, start, end), _arc(outer_ring, start, end)
            own_low = _inset_arc(b, low, inner_r + JOINT, tone)
            own_high = _inset_arc(b, high, outer_r - JOINT, tone)
            # The four joint strips of the slab (dark outline to its own outline), then its face.
            for k in range(len(low) - 1):
                b.quad(low[k][1], low[k + 1][1], own_low[k + 1][1], own_low[k][1])
            for k in range(len(high) - 1):
                b.quad(own_high[k][1], own_high[k + 1][1], high[k + 1][1], high[k][1])
            b.quad(low[0][1], own_low[0][1], own_high[0][1], high[0][1])
            b.quad(own_low[-1][1], low[-1][1], high[-1][1], own_high[-1][1])
            b.bridge(own_low, own_high)
        inner_ring, inner_r = outer_ring, outer_r
    top_faces = len(b.faces)

    # The edge below the rim of the top, in the joint colour. Nothing closes the mesh below it.
    upper = inner_ring
    for radius, y in reversed(EDGE_PROFILE[:-1]):
        lower = b.ring(radius, EDGE_SEGMENTS, y, JOINT_T)
        for k in range(EDGE_SEGMENTS):
            n = (k + 1) % EDGE_SEGMENTS
            b.quad(lower[k], lower[n], upper[n], upper[k])
        upper = lower

    vertices = np.array(b.vertices, dtype=np.float64)
    faces = np.array(b.faces, dtype=np.int64)
    # Every face looks away from the inside: the top up, the edge outwards.
    tri = vertices[faces]
    normal = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    mid = tri.mean(axis=1)
    outward = mid - np.array([0.0, HEIGHT / 2, 0.0])
    outward[:top_faces] = (0.0, 1.0, 0.0)
    flip = np.einsum("ij,ij->i", normal, outward) < 0
    faces[flip] = faces[flip][:, ::-1]
    mesh = mk.Mesh(vertices, faces, np.full(len(faces), ROCK, dtype=np.int64))
    return mesh, np.array(b.tone, dtype=np.float64), slabs


def bake(mesh: mk.Mesh, tone: np.ndarray):
    """Positions, normals, UVs and indices for the .glb. The whole plate is one material, so no
    vertex is split. The shade is set per vertex here instead of meshkit's light from above: a
    plate 0.2 high is lit the same everywhere, and its pattern is drawn with the shade."""
    normals = mk.vertex_normals(mesh.vertices, mesh.faces)
    material = np.full(len(mesh.vertices), ROCK, dtype=np.int64)
    uvs = mk.band_uv(material, tone, np.full(len(mesh.vertices), LIGHT))
    return (
        mesh.vertices.astype(np.float32),
        normals.astype(np.float32),
        uvs.astype(np.float32),
        mesh.faces.astype(np.uint16),
    )
