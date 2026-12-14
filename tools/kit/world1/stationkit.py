"""Station palette and shape helpers of the world1 kit (issue #144).

The batch-1 palette (meshkit) has no roof colour, no gold, no metal and no bulb colours, and
changing it would change the 14 uploaded meshes of #142. So the stations get their own palette
texture, built the same way: 256 x 128, shading baked in, one texture for all station meshes.

Layout: four columns of 64 px, eight bands of 16 rows each (22 of 32 used). Inside a band:
column = baked light (0 dark .. 1 lit), row = height gradient (0 bottom .. 1 top). The four bulb
bands are different: their column is the distance to the bulb's core, so a bulb glows in the
texture and is never shaded (Look review of 2026-12-12 on issue #144). Two rows at the
top and bottom of a band and four columns at each side of a column repeat the edge, so mip levels
do not bleed into the neighbour colour.

Conventions: 1 unit = 1 stud, Y up, front +Z, origin at the bottom centre. Deterministic.
"""

from __future__ import annotations

import io
import math

import numpy as np
from PIL import Image

import meshkit as mk

TEX_W, TEX_H = 256, 128
COLUMNS = 4
COL_W = TEX_W // COLUMNS
COL_PAD = 4
BAND_ROWS = 16
BAND_PAD = 2
BANDS_PER_COLUMN = TEX_H // BAND_ROWS

(
    SNOW,
    WOOD,
    DARKWOOD,
    ROOF,
    RED,
    WHITE,
    METAL,
    STEEL,
    GOLD,
    GLOW,
    FLAKE,
    ICE,
    STRAW,
    TWIG,
    GREEN,
    BLUE,
    BULB_RED,
    BULB_GOLD,
    BULB_BLUE,
    BULB_WHITE,
    GLOWGOLD,
    DARK,
) = range(22)
MATERIAL_NAMES = [
    "snow",
    "wood",
    "darkwood",
    "roof",
    "red",
    "white",
    "metal",
    "steel",
    "gold",
    "glow",
    "flake",
    "ice",
    "straw",
    "twig",
    "green",
    "blue",
    "bulb red",
    "bulb gold",
    "bulb blue",
    "bulb warm white",
    "glowing gold",
    "dark",
]
# String of lights (Look review 2026-12-12): the bulbs alternate in this order.
BULB_ORDER = [BULB_RED, BULB_GOLD, BULB_BLUE, BULB_WHITE]
BULB_COLOURS = {
    BULB_RED: mk._hex("FF2D2D"),
    BULB_GOLD: mk._hex("FFC83D"),
    BULB_BLUE: mk._hex("2E9BFF"),
    BULB_WHITE: mk._hex("FFF3C4"),
}

# Look reference (Welt-1-Look-Referenz, Farben): wood #B8743A, roof #C8452C, Swiss red #E8322C,
# snow as in batch 1. Strong colours; grey only on the scale (Look review 2026-12-12).
BASE = {
    WOOD: mk._hex("B8743A"),
    DARKWOOD: mk._hex("8A4B22"),
    ROOF: mk._hex("C8452C"),
    RED: mk._hex("E8322C"),
    WHITE: mk._hex("F6F3EC"),
    STRAW: mk._hex("E0A83C"),
    TWIG: mk._hex("A8651F"),
    GREEN: mk._hex("1FA85A"),
    BLUE: mk._hex("2E7BE8"),
    DARK: mk._hex("3A2A4A"),
}
# Metallic grey of the kitchen scale: dark blue-grey in the shadow, a hard bright sheen in the light.
METAL_RAMP = [mk._hex("434A60"), mk._hex("6B748C"), mk._hex("939CB3"), mk._hex("BCC4D6")]
STEEL_RAMP = [mk._hex("66708A"), mk._hex("9CA6BC"), mk._hex("C4CCDC"), mk._hex("E6EBF4")]
# Shimmering gold: deep amber to a nearly white highlight.
GOLD_RAMP = [mk._hex("B56A00"), mk._hex("F2A70C"), mk._hex("FFCF2E"), mk._hex("FFF7C2")]
# Barrier: the curtain glows (stays bright in the shadow); crystals and icicles are clear ice.
GLOW_LOW, GLOW_HIGH = mk._hex("1E9BF0"), mk._hex("6FD6FF")
ICE_RAMP = [mk._hex("2F8FDD"), mk._hex("6CC4F7"), mk._hex("A9E4FF"), mk._hex("F2FCFF")]
FLAKE_LOW, FLAKE_HIGH = mk._hex("EAF8FF"), mk._hex("FFFFFF")
GLOWGOLD_LOW, GLOWGOLD_HIGH = mk._hex("FFB81E"), mk._hex("FFE884")


def _ramp(stops, s: float) -> np.ndarray:
    s = min(1.0, max(0.0, s)) * (len(stops) - 1)
    i = min(len(stops) - 2, int(s))
    return stops[i] + (stops[i + 1] - stops[i]) * (s - i)


def _band_colour(material: int, t: float, light: float) -> np.ndarray:
    if material == SNOW:
        return mk._band_colour(mk.SNOW, t, light)
    if material in BULB_COLOURS:
        # Glow only in the texture: the column is the distance to the bulb's core (0 rim, 1 core),
        # not a light. Rim = the full colour, core = nearly white. No shading at all.
        base = BULB_COLOURS[material]
        core = light**1.6
        return np.clip(base + (np.array([1.0, 1.0, 0.96]) - base) * 0.85 * core, 0.0, 1.0)
    if material == GLOW:
        return GLOW_LOW + (GLOW_HIGH - GLOW_LOW) * min(1.0, max(0.0, 0.5 * light + 0.5 * t))
    if material == FLAKE:
        return FLAKE_LOW + (FLAKE_HIGH - FLAKE_LOW) * light
    if material == GLOWGOLD:
        return GLOWGOLD_LOW + (GLOWGOLD_HIGH - GLOWGOLD_LOW) * light
    if material == METAL:
        return _ramp(METAL_RAMP, light**1.3)
    if material == STEEL:
        return _ramp(STEEL_RAMP, light**1.3)
    if material == GOLD:
        return _ramp(GOLD_RAMP, 0.8 * light**1.2 + 0.2 * t)
    if material == ICE:
        return _ramp(ICE_RAMP, 0.65 * light + 0.35 * t)
    base = BASE[material] * (0.88 + 0.2 * t)
    return np.clip(mk._shade(np.clip(base, 0, 1), light), 0.0, 1.0)


def palette_image() -> Image.Image:
    pixels = np.zeros((TEX_H, TEX_W, 3), dtype=np.uint8)
    inner_rows = BAND_ROWS - 2 * BAND_PAD - 1
    inner_cols = COL_W - 2 * COL_PAD - 1
    for material in range(len(MATERIAL_NAMES)):
        column, band = divmod(material, BANDS_PER_COLUMN)
        for row in range(BAND_ROWS):
            t = min(1.0, max(0.0, (row - BAND_PAD) / inner_rows))
            for col in range(COL_W):
                light = min(1.0, max(0.0, (col - COL_PAD) / inner_cols))
                colour = _band_colour(material, t, light)
                pixels[band * BAND_ROWS + row, column * COL_W + col] = np.round(colour * 255).astype(np.uint8)
    return Image.fromarray(pixels, "RGB")


def palette_png_bytes() -> bytes:
    buffer = io.BytesIO()
    palette_image().save(buffer, format="PNG", optimize=False, compress_level=9)
    return buffer.getvalue()


def band_uv(material: np.ndarray, t: np.ndarray, light: np.ndarray) -> np.ndarray:
    column, band = np.divmod(np.asarray(material), BANDS_PER_COLUMN)
    inner_rows = BAND_ROWS - 2 * BAND_PAD - 1
    inner_cols = COL_W - 2 * COL_PAD - 1
    u = (column * COL_W + COL_PAD + inner_cols * np.clip(light, 0, 1) + 0.5) / TEX_W
    v = (band * BAND_ROWS + BAND_PAD + inner_rows * np.clip(t, 0, 1) + 0.5) / TEX_H
    return np.stack([u, v], axis=1)


def band_of_uv(uv: np.ndarray) -> np.ndarray:
    column = np.floor(uv[:, 0] * COLUMNS).astype(int)
    band = np.floor(uv[:, 1] * TEX_H / BAND_ROWS).astype(int)
    return column * BANDS_PER_COLUMN + band


# ---------------------------------------------------------------------------
# Shapes (in studs)
# ---------------------------------------------------------------------------


def block(
    centre,
    size,
    materials,
    *,
    bevel: float = 0.12,
    segments: int = 8,
    exponent: float = 0.3,
) -> mk.Mesh:
    """A soft-edged block (rounded-rectangle prism) standing on its underside.

    `centre` = (x, y0, z) with y0 the underside; `size` = (w, h, d); `materials` =
    (bottom, side, top) or one material. The outline is a superellipse, scaled so the block
    reaches exactly w and d.
    """
    if isinstance(materials, int):
        materials = (materials, materials, materials)
    bottom, side, top = materials
    w, h, d = size
    phase = math.pi / segments
    theta = phase + 2 * math.pi * np.arange(segments) / segments
    reach_x = np.max(np.abs(np.cos(theta)) ** exponent)
    reach_z = np.max(np.abs(np.sin(theta)) ** exponent)
    sx, sz = w / 2 / reach_x, d / 2 / reach_z
    bevel = min(bevel, h / 3, min(w, d) / 4)
    rb = bevel / max(1e-6, min(w, d) / 2)
    y0, y1 = 0.0, h
    if bevel > 0:
        profile = [(0.0, y0), (1 - rb, y0), (1.0, y0 + bevel), (1.0, y1 - bevel), (1 - rb, y1), (0.0, y1)]
        bands = [bottom, side, side, top, top]
    else:
        profile = [(0.0, y0), (1.0, y0), (1.0, y1), (0.0, y1)]
        bands = [bottom, side, top]
    mesh = mk.lathe(profile, bands, segments, phase=phase, sx=sx, sz=sz, exponent=exponent)
    return mesh.transformed(offset=(centre[0], centre[1], centre[2]))


def box(lo, hi, material: int) -> mk.Mesh:
    """A plain box with hard edges (each face its own vertices): 12 triangles, for thin trim."""
    lo, hi = np.asarray(lo, dtype=np.float64), np.asarray(hi, dtype=np.float64)
    corners = np.array([[(hi if (i >> k) & 1 else lo)[k] for k in range(3)] for i in range(8)])
    quads = [(0, 2, 6, 4), (1, 5, 7, 3), (0, 4, 5, 1), (2, 3, 7, 6), (0, 1, 3, 2), (4, 6, 7, 5)]
    vertices, faces = [], []
    for quad in quads:
        base = len(vertices)
        vertices.extend(corners[list(quad)])
        faces.extend([(base, base + 1, base + 2), (base, base + 2, base + 3)])
    mesh = mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), material))
    return _outward_box(mesh, lo, hi)


def _outward_box(mesh: mk.Mesh, lo, hi) -> mk.Mesh:
    centre = (lo + hi) / 2
    v = mesh.vertices[mesh.faces]
    normal = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    outward = np.einsum("ij,ij->i", normal, v.mean(axis=1) - centre) > 0
    mesh.faces = np.where(outward[:, None], mesh.faces, mesh.faces[:, ::-1])
    return mesh


def cylinder(x, z, y0, y1, radius, materials, segments: int = 8, rings=None) -> mk.Mesh:
    """Upright cylinder. `rings` = list of (y, material above it) splits the side into bands."""
    if isinstance(materials, int):
        materials = (materials, materials, materials)
    bottom, side, top = materials
    profile = [(0.0, y0), (radius, y0)]
    bands = [bottom]
    current = side
    for y, material in rings or []:
        profile.append((radius, y))
        bands.append(current)
        current = material
    profile += [(radius, y1), (0.0, y1)]
    bands += [current, top]
    return mk.lathe(profile, bands, segments, phase=math.pi / segments).transformed(offset=(x, 0.0, z))


def tube(points, radius: float, materials, segments: int = 8) -> mk.Mesh:
    """A round tube along a polyline, closed with a pole at each end. `materials` per segment."""
    points = np.asarray(points, dtype=np.float64)
    if isinstance(materials, int):
        materials = [materials] * (len(points) - 1)
    up = np.array([0.0, 1.0, 0.0])
    depth = np.array([0.0, 0.0, 1.0])
    vertices, faces, mats, rings = [], [], [], []
    for i, p in enumerate(points):
        a = points[max(0, i - 1)]
        b = points[min(len(points) - 1, i + 1)]
        tangent = (b - a) / np.linalg.norm(b - a)
        # Z first: paths in the XY plane (the arch) keep one frame all along, so no ring twists.
        helper = depth if abs(tangent @ depth) < 0.9 else up
        n = np.cross(tangent, helper)
        n /= np.linalg.norm(n)
        bn = np.cross(tangent, n)
        ring = []
        for j in range(segments):
            angle = 2 * math.pi * j / segments
            ring.append(len(vertices))
            vertices.append(p + radius * (math.cos(angle) * n + math.sin(angle) * bn))
        rings.append(ring)
    for i in range(len(points) - 1):
        for j in range(segments):
            k = (j + 1) % segments
            faces += [(rings[i][j], rings[i][k], rings[i + 1][k]), (rings[i][j], rings[i + 1][k], rings[i + 1][j])]
            mats += [materials[i], materials[i]]
    for end, ring, flip in ((points[0], rings[0], True), (points[-1], rings[-1], False)):
        pole = len(vertices)
        vertices.append(end)
        for j in range(segments):
            k = (j + 1) % segments
            faces.append((ring[k], ring[j], pole) if flip else (ring[j], ring[k], pole))
            mats.append(materials[0] if flip else materials[-1])
    mesh = mk.Mesh(np.array(vertices), np.array(faces), np.array(mats))
    return mk.orient_outward(mesh)


def snow_cap(centre, size, rng, *, wave=0.06, segments: int = 12) -> mk.Mesh:
    """A soft snow cushion with a wavy lip, lying on a surface at centre = (x, y0, z)."""
    w, h, d = size
    profile = [(0.0, 0.0), (0.92, 0.0), (1.0, 0.35 * h), (0.82, 0.85 * h), (0.0, h)]
    waves = {2: (wave * h * 4, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)}
    mesh = mk.lathe(profile, [SNOW] * 4, segments, phase=math.pi / segments, sx=w / 2, sz=d / 2, exponent=0.45, waves=waves)
    lo = mesh.vertices[:, 1].min()
    return mesh.transformed(offset=(centre[0], centre[1] - lo, centre[2]))


def gable_roof(centre, width, depth, rise, thickness, material, rng, *, snow=True) -> mk.Mesh:
    """Two roof slabs meeting at a ridge along X. `centre` = (x, eave height, z); the roof covers
    `width` x `depth` and the ridge is `rise` above the eaves."""
    half = depth / 2
    pitch = math.degrees(math.atan2(rise, half))
    length = math.hypot(half, rise) + thickness * 0.5
    mesh = mk.Mesh()
    for sign in (1, -1):
        slab = block((0.0, -thickness / 2, 0.0), (width, thickness, length), (material, material, material), bevel=0.08)
        slab = slab.transformed(mk.rot_x(sign * pitch), offset=(0.0, 0.0, 0.0))
        slab = slab.transformed(offset=(centre[0], centre[1] + rise / 2, centre[2] + sign * half / 2))
        mesh = mesh.add(slab)
        if snow:
            cap = snow_cap((0.0, thickness / 2 - 0.02, 0.0), (width * 0.96, thickness * 0.9, length * 0.82), rng)
            cap = cap.transformed(mk.rot_x(sign * pitch))
            cap = cap.transformed(offset=(centre[0], centre[1] + rise / 2, centre[2] + sign * half / 2))
            mesh = mesh.add(cap)
    return mesh


def combine(*meshes: mk.Mesh) -> mk.Mesh:
    out = mk.Mesh()
    for mesh in meshes:
        out = out.add(mesh)
    return out


def fit(mesh: mk.Mesh, size, *, tolerance: float = 0.01):
    """Bottom at y = 0, bounding box centred on x and z, stretched per axis to exactly `size`
    (w, h, d). Stations are built in studs, so the stretch only removes rounding; more than
    `tolerance` means the design is off and fails loudly. Returns (mesh, mapping)."""
    lo, hi = mesh.vertices.min(axis=0), mesh.vertices.max(axis=0)
    factor = np.asarray(size, dtype=np.float64) / (hi - lo)
    if np.abs(factor - 1).max() > tolerance:
        raise SystemExit(f"station design is {hi - lo}, target {size}: off by more than {tolerance:.0%}")
    centre = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])

    def mapping(points):
        return (np.asarray(points, dtype=np.float64) - centre) * factor

    vertices = mapping(mesh.vertices)
    vertices[:, 1] = np.clip(vertices[:, 1], 0.0, size[1])
    return mk.Mesh(vertices, mesh.faces, mesh.materials), mapping


# ---------------------------------------------------------------------------
# Christmas look (Look review 2026-12-12): bulbs, icicles, striped canes
# ---------------------------------------------------------------------------


def outward_from(mesh: mk.Mesh, point) -> mk.Mesh:
    """Turn every face so it points away from `point` (for open, roughly convex shells, where the
    signed volume says nothing)."""
    v = mesh.vertices[mesh.faces]
    normal = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    outward = np.einsum("ij,ij->i", normal, v.mean(axis=1) - np.asarray(point, dtype=np.float64)) >= 0
    mesh.faces = np.where(outward[:, None], mesh.faces, mesh.faces[:, ::-1])
    return mesh


class Lights:
    """A string of lights: round bulbs in a row, no cable. Each bulb is a dome that sticks out of
    the surface it sits on. `core` holds, per vertex, the distance to the bright core (1 at the
    pole that points away from the surface, 0 at the rim); bake() turns it into the texture
    column of the bulb band, so the glow is in the texture and the bulb is never shaded.
    The colours alternate in BULB_ORDER along the string."""

    POLAR = (50.0, 110.0)  # the two rings of the dome, degrees from the pole
    CORE = (0.42, 0.0)
    SINK = 0.1  # the bulb's centre sits this share of its radius above the surface

    def __init__(self):
        self.vertices, self.faces, self.materials, self.core = [], [], [], []
        self.count = 0

    def bulb(self, point, normal, radius: float, segments: int = 6):
        material = BULB_ORDER[self.count % len(BULB_ORDER)]
        self.count += 1
        n = np.asarray(normal, dtype=np.float64)
        n = n / np.linalg.norm(n)
        centre = np.asarray(point, dtype=np.float64) + self.SINK * radius * n
        helper = np.array([0.0, 1.0, 0.0]) if abs(n[1]) < 0.9 else np.array([1.0, 0.0, 0.0])
        a = np.cross(n, helper)
        a /= np.linalg.norm(a)
        b = np.cross(n, a)
        base = len(self.vertices)
        self.vertices.append(centre + radius * n)
        self.core.append(1.0)
        for polar, core in zip(self.POLAR, self.CORE):
            p = math.radians(polar)
            for j in range(segments):
                angle = 2 * math.pi * j / segments
                self.vertices.append(centre + radius * (math.cos(p) * n + math.sin(p) * (math.cos(angle) * a + math.sin(angle) * b)))
                self.core.append(core)
        first, second = base + 1, base + 1 + segments
        for j in range(segments):
            k = (j + 1) % segments
            self.faces.append((base, first + j, first + k))
            self.faces.append((first + j, second + j, second + k))
            self.faces.append((first + j, second + k, first + k))
            self.materials += [material] * 3
        # Wind this bulb's faces outward (away from its centre).
        mine = slice(len(self.faces) - 3 * segments, len(self.faces))
        vertices = np.array(self.vertices)
        for index in range(mine.start, mine.stop):
            f = self.faces[index]
            v = vertices[list(f)]
            if np.cross(v[1] - v[0], v[2] - v[0]) @ (v.mean(axis=0) - centre) < 0:
                self.faces[index] = (f[0], f[2], f[1])

    def mesh(self):
        """(mesh, core per vertex)."""
        if not self.vertices:
            return mk.Mesh(), np.zeros(0)
        return mk.Mesh(np.array(self.vertices), np.array(self.faces), np.array(self.materials)), np.array(self.core)

    @property
    def triangle_count(self) -> int:
        return len(self.faces)


def bake(mesh: mk.Mesh, core: np.ndarray, gradient=(0.0, 1.0)):
    """meshkit.bake for the station palette, plus the bulbs: a vertex with a `core` value (not
    NaN) takes it as its texture column instead of the baked light."""
    normals = mk.vertex_normals(mesh.vertices, mesh.faces)
    height = mesh.vertices[:, 1].max()
    t_raw = mesh.vertices[:, 1] / height
    t = gradient[0] + (gradient[1] - gradient[0]) * t_raw
    sky = 0.5 + 0.5 * normals[:, 1]
    side = 0.15 * np.clip(normals[:, 2] * 0.5 + normals[:, 0] * 0.3, -1, 1)
    occlusion = 0.72 + 0.28 * np.clip(t_raw / 0.3, 0, 1)
    light = np.clip((0.22 + 0.78 * sky + side) * occlusion, 0, 1)
    glowing = ~np.isnan(core)
    light = np.where(glowing, np.nan_to_num(core), light)
    t = np.where(glowing, 0.5, t)

    keys = {}
    positions, out_normals, uvs, indices = [], [], [], []
    for face, material in zip(mesh.faces, mesh.materials):
        tri = []
        for vertex in face:
            key = (int(vertex), int(material))
            index = keys.get(key)
            if index is None:
                index = len(positions)
                keys[key] = index
                positions.append(mesh.vertices[vertex])
                out_normals.append(normals[vertex])
                uvs.append(band_uv(np.array([material]), t[vertex : vertex + 1], light[vertex : vertex + 1])[0])
            tri.append(index)
        indices.append(tri)
    return (
        np.array(positions, dtype=np.float32),
        np.array(out_normals, dtype=np.float32),
        np.array(uvs, dtype=np.float32),
        np.array(indices, dtype=np.uint16),
    )


def striped_tube(points, radius: float, material_at, segments: int = 8, *, phase: float = 0.0, cap_start=True, cap_end=True) -> mk.Mesh:
    """A round tube along a polyline in which every triangle gets its own colour:
    `material_at(i, j, half)` for path segment i, side j and the two triangles of that quad
    (half 0 lies toward side j + 1, half 1 toward segment i + 1; the cut runs from (i, j) to
    (i + 1, j + 1)). Colouring by j - i gives the diagonal stripes of a candy cane with smooth
    edges and no extra triangles. Ends are closed with a pole unless switched
    off (an end that is hidden inside another shape)."""
    points = np.asarray(points, dtype=np.float64)
    up = np.array([0.0, 1.0, 0.0])
    depth = np.array([0.0, 0.0, 1.0])
    vertices, faces, mats, rings = [], [], [], []
    for i, p in enumerate(points):
        a = points[max(0, i - 1)]
        b = points[min(len(points) - 1, i + 1)]
        tangent = (b - a) / np.linalg.norm(b - a)
        helper = depth if abs(tangent @ depth) < 0.9 else up
        n = np.cross(tangent, helper)
        n /= np.linalg.norm(n)
        bn = np.cross(tangent, n)
        ring = []
        for j in range(segments):
            angle = phase + 2 * math.pi * j / segments
            ring.append(len(vertices))
            vertices.append(p + radius * (math.cos(angle) * n + math.sin(angle) * bn))
        rings.append(ring)
    for i in range(len(points) - 1):
        for j in range(segments):
            k = (j + 1) % segments
            faces += [(rings[i][j], rings[i][k], rings[i + 1][k]), (rings[i][j], rings[i + 1][k], rings[i + 1][j])]
            mats += [material_at(i, j, 0), material_at(i, j, 1)]
    caps = []
    for end, ring, flip, keep, i in ((points[0], rings[0], True, cap_start, 0), (points[-1], rings[-1], False, cap_end, len(points) - 2)):
        pole = len(vertices)
        vertices.append(end)
        for j in range(segments):
            k = (j + 1) % segments
            caps.append(keep)
            faces.append((ring[k], ring[j], pole) if flip else (ring[j], ring[k], pole))
            mats.append(material_at(i, j, 0))
    # Orient as a closed shell first, then drop the caps that are not wanted.
    mesh = mk.orient_outward(mk.Mesh(np.array(vertices), np.array(faces), np.array(mats)))
    keep = np.array([True] * (len(faces) - len(caps)) + caps)
    return mk.Mesh(mesh.vertices, mesh.faces[keep], mesh.materials[keep])


def icicle(x, y, z, length: float, radius: float, segments: int = 5, material: int = ICE) -> mk.Mesh:
    """A thick icicle hanging down from (x, y, z): a soft two-step taper with a blunt tip, so it
    does not flicker at a distance. Open at the top (hidden in what it hangs from)."""
    profile = [(0.0, -length), (0.55 * radius, -0.5 * length), (radius, 0.0)]
    # The open ring lies in the plane y = 0 of the lathe, so the signed volume orients it right.
    return mk.lathe(profile, [material, material], segments, phase=math.pi / segments).transformed(offset=(x, y, z))


def crystal(height: float, radius: float, segments: int, *, tip: float, shoulder: float = 0.0, phase: float = 0.0, material: int = ICE) -> mk.Mesh:
    """An upright ice crystal with a faceted tip, standing at the origin, open at the bottom.
    `tip` = length of the pointed end; `shoulder` > 0 adds a second ring of facets below it."""
    profile = [(radius, 0.0), (radius, height - tip)]
    if shoulder > 0:
        profile.append((radius * 0.6, height - tip * shoulder))
    profile.append((0.0, height))
    return mk.lathe(profile, [material] * (len(profile) - 1), segments, phase=phase)


def blob(profile, material, segments: int = 6, *, sx: float = 1.0, sz: float = 1.0) -> mk.Mesh:
    """A small soft solid of revolution (mitten, thumb, knob)."""
    materials = material if isinstance(material, list) else [material] * (len(profile) - 1)
    return mk.lathe(profile, materials, segments, phase=math.pi / segments, sx=sx, sz=sz)


class Groups:
    """Collects the shapes of one station by detail group, so parts.json can list how many
    triangles each group costs (body, bulbs, icicles, props, ...)."""

    def __init__(self):
        self.meshes = []
        self.counts = {}

    def add(self, group: str, *meshes: mk.Mesh):
        for mesh in meshes:
            self.meshes.append(mesh)
            self.counts[group] = self.counts.get(group, 0) + mesh.triangle_count

    def mesh(self) -> mk.Mesh:
        return combine(*self.meshes)
