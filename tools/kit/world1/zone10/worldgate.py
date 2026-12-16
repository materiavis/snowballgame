"""The WorldGate of set zone10 (issue #155): the station shell at the end of zone 10.

Used by generate.py. Built in studs, front +Z, then fitted to the size of the issue: 150 wide,
20 high, 2 deep, like the barrier (plan F16), with a gate in the middle. Half transparent and
glowing like the barrier (plan 4.3, concept 7.6); the glow is in the texture (gatepalette.py).
The sign "New world coming soon" is code, not mesh (issue #155), so the mesh has no text.

What the gate shows (Spielraum, shape details only):
- in the middle an arch of ice blocks on two rock pillars, with a gold keystone and a glowing
  gold star on both faces;
- inside the arch a glowing portal with broken rings (a swirl) and glints;
- left and right a glowing curtain between ice crystals, as on the barrier, with snowflakes;
- snow drifts at every foot.

build_world_gate returns (mesh, meta); meta["boxes"] are the invisible parts of the template
(name, lo, hi, tags, options) and meta["attachments"] (name, box name, point, tags), in the same
stud coordinates as the mesh. meta["groups"] lists the triangles per detail group.
"""

from __future__ import annotations

import math

import numpy as np

import gatepalette as gp
import meshkit as mk
from gatepalette import FLAKE, GLOW, GLOWGOLD, GOLD, ICE, ROCK, SNOW

GATE_SIZE = (150.0, 20.0, 2.0)  # (x, y, z) = width, height, depth; issue #155, plan F16
ARCH_INNER, ARCH_OUTER = 10.5, 13.5  # the opening is 21 wide
ARCH_SPRING = GATE_SIZE[1] - ARCH_OUTER  # the arch springs here, so its top is the height 20
ARCH_DEPTH = 0.8  # half depth of the ice blocks; the star sits on top of them, inside +-1
PORTAL_HALF = 0.1
RING_CENTRE = 8.0
CURTAIN_TOP = 9.0
CRYSTAL_R = 1.0  # hexagonal crystal: two corners reach the depth of 2
# LabelAnchor: one stud above the top, where code puts the sign (ADR 0009), as on the barrier.
LABEL_ABOVE = 1.0
SOLID = {"canCollide": True}


class Groups:
    """The shapes of the gate by detail group, so parts.json can say what costs triangles."""

    def __init__(self):
        self.mesh = mk.Mesh()
        self.counts: dict[str, int] = {}

    def add(self, group: str, mesh: mk.Mesh):
        self.mesh = self.mesh.add(mesh)
        self.counts[group] = self.counts.get(group, 0) + mesh.triangle_count


def prism(polygon, z0, z1, material) -> mk.Mesh:
    """A convex polygon in the XY plane, extruded between two depths."""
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


def flat(tris_xy, z: float, material: int) -> mk.Mesh:
    """Flat 2D shapes on both faces of a thin plate: at +z facing +Z and at -z facing -Z."""
    vertices, faces = [], []
    for sign in (1, -1):
        for (ax, ay), (bx, by), (cx, cy) in tris_xy:
            base = len(vertices)
            ccw = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax) > 0
            vertices += [(ax, ay, sign * z), (bx, by, sign * z), (cx, cy, sign * z)]
            faces.append((base, base + 1, base + 2) if ccw == (sign > 0) else (base, base + 2, base + 1))
    return mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), material))


def fan(points):
    return [(points[0], points[i], points[i + 1]) for i in range(1, len(points) - 1)]


def box(lo, hi, material) -> mk.Mesh:
    """A plain box with hard edges (each face its own corners): 12 triangles."""
    lo, hi = np.asarray(lo, dtype=np.float64), np.asarray(hi, dtype=np.float64)
    corners = np.array([[(hi if (i >> k) & 1 else lo)[k] for k in range(3)] for i in range(8)])
    quads = [(0, 2, 6, 4), (1, 5, 7, 3), (0, 4, 5, 1), (2, 3, 7, 6), (0, 1, 3, 2), (4, 6, 7, 5)]
    vertices, faces = [], []
    for quad in quads:
        base = len(vertices)
        vertices.extend(corners[list(quad)])
        faces.extend([(base, base + 1, base + 2), (base, base + 2, base + 3)])
    mesh = mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), material))
    centre = (lo + hi) / 2
    v = mesh.vertices[mesh.faces]
    normal = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    outward = np.einsum("ij,ij->i", normal, v.mean(axis=1) - centre) > 0
    mesh.faces = np.where(outward[:, None], mesh.faces, mesh.faces[:, ::-1])
    return mesh


def block(x, z, size, material, *, bevel=0.25, segments=8, exponent=0.3) -> mk.Mesh:
    """A soft-edged block standing on y = 0 (rounded-rectangle prism), exactly size = (w, h, d)."""
    w, h, d = size
    phase = math.pi / segments
    theta = phase + 2 * math.pi * np.arange(segments) / segments
    sx = w / 2 / np.max(np.abs(np.cos(theta)) ** exponent)
    sz = d / 2 / np.max(np.abs(np.sin(theta)) ** exponent)
    rb = bevel / (min(w, d) / 2)
    profile = [(0.0, 0.0), (1.0, 0.0), (1.0, h - bevel), (1 - rb, h), (0.0, h)]
    mesh = mk.lathe(profile, [material] * 4, segments, phase=phase, sx=sx, sz=sz, exponent=exponent)
    return mesh.transformed(offset=(x, 0.0, z))


def crystal(height, radius, segments, *, tip, phase=0.0) -> mk.Mesh:
    """An upright ice crystal with a pointed tip, open at the bottom (it stands in the snow)."""
    return mk.lathe([(radius, 0.0), (radius, height - tip), (0.0, height)], [ICE, ICE], segments, phase=phase)


def mound(rng, x, radius_x, radius_z, height, segments=8) -> mk.Mesh:
    """A low snow drift on the ground, kept inside the depth of the gate."""
    profile = [(0.0, 0.0), (1.0, 0.0), (0.78, 0.55), (0.40, 0.92), (0.0, 1.0)]
    noise = mk.Noise(rng, 4, 2.0, 0.06)

    def radial(theta, ys):
        return 1.0 + noise(np.stack([np.cos(theta), ys, np.sin(theta)], axis=1))

    mesh = mk.lathe(profile, [SNOW] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]), offset=(x, 0.0, 0.0))


def snowflake(x, y, radius, turn):
    """Six-armed snowflake (2D triangles): three crossing bars with pointed ends."""
    tris, half = [], 0.16 * radius
    for k in range(3):
        a = turn + math.radians(90 + 60 * k)
        c, s = math.cos(a), math.sin(a)

        def at(along, across=0.0, c=c, s=s):
            return (x + along * c - across * s, y + along * s + across * c)

        tris += fan([at(-radius), at(0, -half), at(radius), at(0, half)])
    return tris


def star(x, y, radius, points=5, inner=0.45, turn=0.0):
    """A star (2D triangles) with `points` tips, one pointing up."""
    tris = []
    for k in range(points):
        a = turn + math.pi / 2 + 2 * math.pi * k / points
        tip = (x + radius * math.cos(a), y + radius * math.sin(a))
        left = a + math.pi / points
        right = a - math.pi / points
        lp = (x + inner * radius * math.cos(left), y + inner * radius * math.sin(left))
        rp = (x + inner * radius * math.cos(right), y + inner * radius * math.sin(right))
        tris += [((x, y), rp, tip), ((x, y), tip, lp)]
    return tris


def sparkle(x, y, radius):
    """A four-pointed glint (2D triangles)."""
    w = 0.22 * radius
    return fan([(x - radius, y), (x, y - w), (x + radius, y), (x, y + w)]) + fan([(x, y - radius), (x + w, y), (x, y + radius), (x - w, y)])


def arc_strip(cx, cy, radius, width, a0, a1, segments):
    """A curved strip (2D triangles) from angle a0 to a1."""
    tris = []
    angles = np.linspace(a0, a1, segments + 1)
    r0, r1 = radius - width / 2, radius + width / 2
    for p, q in zip(angles[:-1], angles[1:]):
        a = (cx + r0 * math.cos(p), cy + r0 * math.sin(p))
        b = (cx + r1 * math.cos(p), cy + r1 * math.sin(p))
        c = (cx + r1 * math.cos(q), cy + r1 * math.sin(q))
        d = (cx + r0 * math.cos(q), cy + r0 * math.sin(q))
        tris += [(a, b, c), (a, c, d)]
    return tris


def build_world_gate(rng):
    w, h, d = GATE_SIZE
    g = Groups()

    # The arch: two rock pillars, nine ice blocks over the half circle, the middle one gold.
    pillar_w = ARCH_OUTER - ARCH_INNER
    for side in (-1, 1):
        x = side * (ARCH_INNER + ARCH_OUTER) / 2
        g.add("arch", block(x, 0.0, (pillar_w, ARCH_SPRING, d), ROCK))
        g.add("snow", mound(rng, x + side * 0.4, 2.3, 0.86, 0.9))
    pieces, gap = 9, math.radians(1.2)
    for k in range(pieces):
        a0 = math.pi * k / pieces + gap
        a1 = math.pi * (k + 1) / pieces - gap
        angles = (a0, (a0 + a1) / 2, a1) if k != pieces // 2 else (a0, math.pi / 2, a1)
        outline = [(ARCH_INNER * math.cos(a), ARCH_SPRING + ARCH_INNER * math.sin(a)) for a in angles]
        outline += [(ARCH_OUTER * math.cos(a), ARCH_SPRING + ARCH_OUTER * math.sin(a)) for a in reversed(angles)]
        material = GOLD if k == pieces // 2 else ICE
        g.add("arch", prism(outline, -ARCH_DEPTH, ARCH_DEPTH, material))
    mid = (ARCH_INNER + ARCH_OUTER) / 2
    g.add("star", flat(star(0.0, ARCH_SPRING + mid, 1.25), ARCH_DEPTH + 0.04, GLOWGOLD))

    # The portal: a glowing surface in the opening, broken rings like a swirl, glints.
    opening = [(-ARCH_INNER, 0.0), (ARCH_INNER, 0.0)]
    opening += [(ARCH_INNER * math.cos(a), ARCH_SPRING + ARCH_INNER * math.sin(a)) for a in np.linspace(0, math.pi, 17)]
    g.add("portal", prism(opening[1:] + opening[:1], -PORTAL_HALF, PORTAL_HALF, GLOW))
    turn = rng.random() * 2 * math.pi
    for i, radius in enumerate((2.4, 4.8, 7.2)):
        tris = []
        for k in range(3):
            a0 = turn + 0.7 * i + 2 * math.pi * k / 3
            tris += arc_strip(0.0, RING_CENTRE, radius, 0.42, a0, a0 + math.radians(88), 6)
        g.add("portal", flat(tris, PORTAL_HALF + 0.04, FLAKE))
    glints = []
    for _ in range(5):
        a, r = rng.random() * 2 * math.pi, 1.5 + 6.5 * rng.random()
        glints += sparkle(r * math.cos(a), RING_CENTRE + r * math.sin(a), 0.55 + 0.35 * rng.random())
    g.add("portal", flat(glints, PORTAL_HALF + 0.05, FLAKE))

    # Left and right: ice crystals with a glowing curtain between them, as on the barrier.
    half_across = CRYSTAL_R * math.cos(math.pi / 6)
    end = w / 2 - half_across
    xs = np.linspace(ARCH_OUTER + 4.0, end, 6)
    for side in (-1, 1):
        heights = 11.5 + 2.2 * rng.random(6)
        heights[int(rng.integers(0, 6))] = 14.0
        posts = [ARCH_OUTER - half_across] + list(xs)
        for x, height in zip(xs, heights):
            g.add("ice crystals", crystal(height, CRYSTAL_R, 6, tip=2.4, phase=math.pi / 2).transformed(offset=(side * x, 0, 0)))
            for lean in (1, -1):
                if side * x + lean * 1.0 > w / 2 - 0.6 or side * x + lean * 1.0 < -w / 2 + 0.6:
                    continue  # the outer end: no crystal beyond the size of the gate
                small_h = (0.3 + 0.2 * rng.random()) * height
                small = crystal(small_h, 0.55, 5, tip=1.3, phase=rng.random())
                tilt = mk.rot_z(-lean * math.degrees(0.2 + 0.14 * rng.random()))
                g.add("ice crystals", small.transformed(tilt, offset=(side * x + lean * 0.95, 0, 0)))
            # Kept inside the width of the gate at the outer end.
            g.add("snow", mound(rng, side * min(x, w / 2 - 2.2), 1.9, 0.86, 0.7))
        for a, b in zip(posts[:-1], posts[1:]):
            lo_x, hi_x = sorted((side * (a + half_across), side * (b - half_across)))
            g.add("curtain", box((lo_x, 0.0, -PORTAL_HALF), (hi_x, CURTAIN_TOP, PORTAL_HALF), GLOW))
            g.add("curtain", box((lo_x, CURTAIN_TOP, -0.18), (hi_x, CURTAIN_TOP + 0.35, 0.18), ICE))
            span = hi_x - lo_x
            flakes = snowflake(lo_x + 0.3 * span, 5.6 + 1.4 * rng.random(), 1.5, math.radians(30) * rng.random())
            flakes += snowflake(lo_x + 0.72 * span, 3.0 + 1.2 * rng.random(), 1.0, math.radians(30) * rng.random())
            g.add("snowflakes", flat(flakes, PORTAL_HALF + 0.04, FLAKE))

    boxes = [("Foot", (-w / 2, 0.0, -d / 2), (w / 2, h, d / 2), [], SOLID)]
    attachments = [("LabelAnchor", "Foot", (0.0, h + LABEL_ABOVE, 0.0), [])]
    mesh = g.mesh
    mesh.vertices[:, 1] = np.maximum(mesh.vertices[:, 1], 0.0)  # tilted crystals stand in the snow
    return mesh, {"boxes": boxes, "attachments": attachments, "groups": g.counts}


def fit(mesh: mk.Mesh, size, *, tolerance: float = 0.01):
    """Bottom at y = 0, centred on x and z, stretched per axis to exactly `size`. The gate is
    built in studs, so the stretch only removes rounding; more than `tolerance` fails loudly."""
    lo, hi = mesh.vertices.min(axis=0), mesh.vertices.max(axis=0)
    factor = np.asarray(size, dtype=np.float64) / (hi - lo)
    if np.abs(factor - 1).max() > tolerance:
        raise SystemExit(f"world gate design is {hi - lo}, target {size}: off by more than {tolerance:.0%}")
    centre = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])

    def mapping(points):
        return (np.asarray(points, dtype=np.float64) - centre) * factor

    vertices = mapping(mesh.vertices)
    vertices[:, 1] = np.clip(vertices[:, 1], 0.0, size[1])
    return mk.Mesh(vertices, mesh.faces, mesh.materials), mapping


def bake(mesh: mk.Mesh, gradient):
    """Light and height baked into the UVs of the gate palette."""
    return mk.bake(mesh, gradient, uv=gp.band_uv)
