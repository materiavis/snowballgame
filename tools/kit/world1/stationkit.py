"""Station palette and shape helpers of the world1 kit (issue #144).

The batch-1 palette (meshkit) has no roof colour, no gold and no rarity colours, and changing it
would change the 14 uploaded meshes of #142. So the stations get their own palette texture, built
the same way: 256 x 128, shading baked in, one texture for all station meshes.

Layout: two columns of 128 px, eight bands of 16 rows each (16 colours). Inside a band:
column = baked light (0 dark .. 1 lit), row = height gradient (0 bottom .. 1 top). Two rows at the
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
COLUMNS = 2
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
    ROCK,
    METAL,
    GOLD,
    GLOW,
    COMMON,
    UNCOMMON,
    RARE,
    EPIC,
    STRAW,
    FIR,
) = range(16)
MATERIAL_NAMES = [
    "snow",
    "wood",
    "darkwood",
    "roof",
    "red",
    "white",
    "rock",
    "metal",
    "gold",
    "glow",
    "common",
    "uncommon",
    "rare",
    "epic",
    "straw",
    "fir",
]
# Rarity colours (src/shared/Config/Rarity.luau): the look reference allows them on stations only.
RARITY_BANDS = {COMMON: "Common", UNCOMMON: "Uncommon", RARE: "Rare", EPIC: "Epic", GOLD: "Legendary"}


def _rgb(r, g, b) -> np.ndarray:
    return np.array([r, g, b], dtype=np.float64) / 255.0


# Look reference (Welt-1-Look-Referenz, Farben): wood #B8743A, roof #C8452C, Swiss red #E8322C,
# snow, rock and fir as in batch 1. Rarity colours from Config/Rarity.
BASE = {
    WOOD: mk._hex("B8743A"),
    DARKWOOD: mk._hex("8A4B22"),
    ROOF: mk._hex("C8452C"),
    RED: mk._hex("E8322C"),
    WHITE: mk._hex("F6F3EC"),
    METAL: mk._hex("A9B2CC"),
    GOLD: _rgb(255, 193, 7),
    COMMON: _rgb(158, 158, 158),
    UNCOMMON: _rgb(76, 175, 80),
    RARE: _rgb(33, 150, 243),
    EPIC: _rgb(156, 39, 176),
    STRAW: mk._hex("D9A84E"),
}
# Barrier glow: a light ice blue that stays bright in the shadow, so the gate reads as lit.
GLOW_LOW, GLOW_HIGH = mk._hex("5FD0FF"), mk._hex("E4FAFF")


def _band_colour(material: int, t: float, light: float) -> np.ndarray:
    if material == SNOW:
        return mk._band_colour(mk.SNOW, t, light)
    if material == ROCK:
        return mk._band_colour(mk.ROCK, t, light)
    if material == FIR:
        return mk._band_colour(mk.FIR, t, light)
    if material == GLOW:
        s = min(1.0, max(0.0, 0.55 * light + 0.45 * t))
        return np.clip(GLOW_LOW + (GLOW_HIGH - GLOW_LOW) * s, 0.0, 1.0)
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


def egg(x, z, y0, height, width, bands, segments: int = 12, rings: int = 10) -> mk.Mesh:
    """An egg standing on its round end. `bands` = list of (share of height, material) from the
    bottom, the last entry runs to the top."""
    profile = []
    for i in range(rings + 1):
        a = math.pi * i / rings
        y = height * (1 - math.cos(a)) / 2
        r = width / 2 * math.sin(a) * (1 + 0.13 * math.cos(a)) / 1.02
        profile.append((0.0 if i in (0, rings) else r, y))
    materials = []
    for i in range(rings):
        mid = (profile[i][1] + profile[i + 1][1]) / 2 / height
        material = bands[-1][1]
        for share, m in bands:
            if mid < share:
                material = m
                break
        materials.append(material)
    return mk.lathe(profile, materials, segments).transformed(offset=(x, y0, z))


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
