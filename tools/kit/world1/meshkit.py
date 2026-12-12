"""Mesh helpers for the world1 kit: lathe shapes, palette texture, GLB writer.

Conventions: 1 unit = 1 stud, Y up, front +Z, origin at the bottom centre.
Everything here is deterministic: no clocks, no hashing of dicts, no random state of its own.
"""

from __future__ import annotations

import io
import json
import math
import struct

import numpy as np
from PIL import Image

# ---------------------------------------------------------------------------
# Palette: one 256 x 128 texture shared by every mesh of the kit.
# Eight bands of 16 rows. Inside a band: column = baked light (0 dark .. 1 lit),
# row = height gradient (0 bottom .. 1 top). Rows 0-1 and 14-15 repeat the edge rows,
# so mip levels do not bleed into the next band.
# ---------------------------------------------------------------------------

TEX_W, TEX_H = 256, 128
BAND_ROWS = 16
BAND_PAD = 2

SNOW, FIR, TRUNK, ROCK, WOOD, RED = range(6)
MATERIAL_NAMES = ["snow", "fir", "trunk", "rock", "wood", "red"]


def _hex(code: str) -> np.ndarray:
    code = code.lstrip("#")
    return np.array([int(code[i : i + 2], 16) for i in (0, 2, 4)], dtype=np.float64) / 255.0


# Colours from the look reference (Welt-1-Look-Referenz, section Farben).
SNOW_LOW, SNOW_HIGH = _hex("C9D2FF"), _hex("FFFFFF")
FIR_LOW, FIR_HIGH = _hex("16804F"), _hex("3DCB6E")
TRUNK_BASE = _hex("8A4B22")
ROCK_LOW, ROCK_HIGH = _hex("7C7FA8"), _hex("B9BCD9")
WOOD_BASE = _hex("B8743A")
RED_BASE = _hex("E8322C")

# Computed shadow: darker, cooler and more saturated rather than grey.
SHADOW_TINT = np.array([0.52, 0.58, 0.82])


def _shade(base: np.ndarray, light: float) -> np.ndarray:
    shadow = base * SHADOW_TINT
    # Push saturation up a little in the shadow: move away from the grey of the same luma.
    luma = float(shadow @ np.array([0.299, 0.587, 0.114]))
    shadow = np.clip(luma + (shadow - luma) * 1.25, 0.0, 1.0)
    return shadow + (base - shadow) * light


def _band_colour(material: int, t: float, light: float) -> np.ndarray:
    if material == SNOW:
        s = min(1.0, max(0.0, 0.7 * light + 0.3 * t))
        colour = SNOW_LOW + (SNOW_HIGH - SNOW_LOW) * s
        if light < 0.4:  # deep shadow under a lip: a cooler blue, not grey
            k = (0.4 - light) / 0.4
            colour = colour * (1 - 0.25 * k) + np.array([0.55, 0.62, 0.95]) * 0.25 * k
        return colour
    if material == FIR:
        base = FIR_LOW + (FIR_HIGH - FIR_LOW) * t
    elif material == TRUNK:
        base = TRUNK_BASE * (0.85 + 0.25 * t)
    elif material == ROCK:
        base = ROCK_LOW + (ROCK_HIGH - ROCK_LOW) * t
    elif material == WOOD:
        base = WOOD_BASE * (0.85 + 0.25 * t)
    elif material == RED:
        base = RED_BASE * (0.9 + 0.15 * t)
    else:
        base = np.array([0.5, 0.5, 0.5])
    return np.clip(_shade(np.clip(base, 0, 1), light), 0.0, 1.0)


def palette_image() -> Image.Image:
    pixels = np.zeros((TEX_H, TEX_W, 3), dtype=np.uint8)
    inner = BAND_ROWS - 2 * BAND_PAD - 1
    for band in range(TEX_H // BAND_ROWS):
        material = band if band < len(MATERIAL_NAMES) else SNOW
        for row in range(BAND_ROWS):
            t = min(1.0, max(0.0, (row - BAND_PAD) / inner))
            for col in range(TEX_W):
                colour = _band_colour(material, t, col / (TEX_W - 1))
                pixels[band * BAND_ROWS + row, col] = np.round(colour * 255).astype(np.uint8)
    return Image.fromarray(pixels, "RGB")


def palette_png_bytes() -> bytes:
    buffer = io.BytesIO()
    palette_image().save(buffer, format="PNG", optimize=False, compress_level=9)
    return buffer.getvalue()


def band_uv(material: np.ndarray, t: np.ndarray, light: np.ndarray) -> np.ndarray:
    inner = BAND_ROWS - 2 * BAND_PAD - 1
    u = (0.5 + (TEX_W - 1) * np.clip(light, 0, 1)) / TEX_W
    v = (material * BAND_ROWS + BAND_PAD + inner * np.clip(t, 0, 1) + 0.5) / TEX_H
    return np.stack([u, v], axis=1)


def band_of_uv(uv: np.ndarray) -> np.ndarray:
    return np.floor(uv[:, 1] * TEX_H / BAND_ROWS).astype(int)


# ---------------------------------------------------------------------------
# Geometry
# ---------------------------------------------------------------------------


class Mesh:
    """Indexed triangles with one material per face. Shells never share vertices."""

    def __init__(self, vertices=None, faces=None, materials=None):
        self.vertices = np.zeros((0, 3)) if vertices is None else np.asarray(vertices, dtype=np.float64)
        self.faces = np.zeros((0, 3), dtype=np.int64) if faces is None else np.asarray(faces, dtype=np.int64)
        self.materials = np.zeros(0, dtype=np.int64) if materials is None else np.asarray(materials, dtype=np.int64)

    def add(self, other: "Mesh") -> "Mesh":
        offset = len(self.vertices)
        return Mesh(
            np.vstack([self.vertices, other.vertices]),
            np.vstack([self.faces, other.faces + offset]),
            np.concatenate([self.materials, other.materials]),
        )

    def transformed(self, matrix=None, offset=(0.0, 0.0, 0.0)) -> "Mesh":
        vertices = self.vertices if matrix is None else self.vertices @ np.asarray(matrix).T
        mesh = Mesh(vertices + np.asarray(offset), self.faces.copy(), self.materials.copy())
        if matrix is not None and np.linalg.det(matrix) < 0:
            mesh.faces = mesh.faces[:, ::-1]
        return mesh

    @property
    def triangle_count(self) -> int:
        return len(self.faces)


def rot_x(deg: float) -> np.ndarray:
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_y(deg: float) -> np.ndarray:
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_z(deg: float) -> np.ndarray:
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def _signed_power(value: np.ndarray, exponent: float) -> np.ndarray:
    return np.sign(value) * np.abs(value) ** exponent


def lathe(
    profile,
    band_materials,
    segments: int,
    *,
    phase: float = 0.0,
    sx: float = 1.0,
    sz: float = 1.0,
    exponent: float = 1.0,
    waves=None,
    radial=None,
) -> Mesh:
    """Revolve a profile [(r, y), ...] (bottom to top) around the Y axis.

    A point with r == 0 at either end is a pole (one vertex). `band_materials[i]` colours the band
    between profile points i and i + 1. `exponent` < 1 turns the circle into a rounded rectangle
    (superellipse), `sx`/`sz` stretch it. `waves[i] = (amplitude, count, phase)` moves ring i up
    and down around the axis (a wavy snow edge). `radial(theta, y)` multiplies the radius.
    """
    assert len(band_materials) == len(profile) - 1
    theta = phase + 2 * math.pi * np.arange(segments) / segments
    cos_t = _signed_power(np.cos(theta), exponent) * sx
    sin_t = _signed_power(np.sin(theta), exponent) * sz
    vertices = []
    rings = []  # per profile point: list of vertex indices (one for a pole)
    for i, (r, y) in enumerate(profile):
        pole = r == 0 and (i == 0 or i == len(profile) - 1)
        if pole:
            rings.append([len(vertices)])
            vertices.append((0.0, y, 0.0))
            continue
        ys = np.full(segments, float(y))
        if waves and waves.get(i):
            amplitude, count, wave_phase = waves[i]
            ys = ys + amplitude * np.sin(count * theta + wave_phase)
        scale = np.ones(segments) if radial is None else radial(theta, ys)
        ring = []
        for j in range(segments):
            ring.append(len(vertices))
            vertices.append((r * cos_t[j] * scale[j], ys[j], r * sin_t[j] * scale[j]))
        rings.append(ring)
    faces, materials = [], []
    for i in range(len(profile) - 1):
        lower, upper, material = rings[i], rings[i + 1], band_materials[i]
        for j in range(segments):
            k = (j + 1) % segments
            if len(lower) == 1:
                faces.append((lower[0], upper[k], upper[j]))
                materials.append(material)
            elif len(upper) == 1:
                faces.append((lower[j], lower[k], upper[0]))
                materials.append(material)
            else:
                faces.append((lower[j], lower[k], upper[k]))
                faces.append((lower[j], upper[k], upper[j]))
                materials.extend([material, material])
    mesh = Mesh(np.array(vertices), np.array(faces), np.array(materials))
    return orient_outward(mesh)


def orient_outward(mesh: Mesh) -> Mesh:
    """Flip a closed shell whose signed volume is negative, so front faces point outward."""
    v = mesh.vertices[mesh.faces]
    volume = np.einsum("ij,ij->i", v[:, 0], np.cross(v[:, 1], v[:, 2])).sum()
    if volume < 0:
        mesh.faces = mesh.faces[:, ::-1].copy()
    return mesh


def vertex_normals(vertices: np.ndarray, faces: np.ndarray) -> np.ndarray:
    v = vertices[faces]
    face_n = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])  # area weighted
    normals = np.zeros_like(vertices)
    for corner in range(3):
        np.add.at(normals, faces[:, corner], face_n)
    length = np.linalg.norm(normals, axis=1, keepdims=True)
    length[length == 0] = 1
    return normals / length


class Noise:
    """Smooth seeded 3D noise: a sum of a few cosine waves in random directions."""

    def __init__(self, rng: np.random.Generator, terms: int, frequency: float, amplitude: float):
        self.dirs = rng.normal(size=(terms, 3))
        self.dirs /= np.linalg.norm(self.dirs, axis=1, keepdims=True)
        self.freqs = frequency * (0.6 + 0.8 * rng.random(terms))
        self.phases = rng.random(terms) * 2 * math.pi
        self.amps = amplitude * (0.5 + rng.random(terms)) / math.sqrt(terms)

    def __call__(self, points: np.ndarray) -> np.ndarray:
        arg = points @ (self.dirs * self.freqs[:, None]).T + self.phases
        return (np.cos(arg) * self.amps).sum(axis=1)


# ---------------------------------------------------------------------------
# Finishing: normalise, bake light into UVs, split vertices per material
# ---------------------------------------------------------------------------


def normalise(mesh: Mesh, height: float):
    """Uniform scale to `height`, bottom at y = 0, bounding box centred on x and z.

    Returns the mesh and a function that maps other points (boxes, signs) the same way.
    """
    lo, hi = mesh.vertices.min(axis=0), mesh.vertices.max(axis=0)
    scale = height / (hi[1] - lo[1])
    scaled = (mesh.vertices - np.array([0.0, lo[1], 0.0])) * scale
    slo, shi = scaled.min(axis=0), scaled.max(axis=0)
    centre = (slo + shi) / 2
    shift = np.array([centre[0], 0.0, centre[2]])

    def mapping(points):
        return (np.asarray(points, dtype=np.float64) - np.array([0.0, lo[1], 0.0])) * scale - shift

    vertices = scaled - shift
    vertices[:, 1] = np.clip(vertices[:, 1], 0.0, height)
    return Mesh(vertices, mesh.faces, mesh.materials), mapping


def bake(mesh: Mesh, gradient=(0.0, 1.0), uv=None):
    """Return (positions, normals, uvs, indices) with light and height gradient baked into UVs.

    `uv(material, t, light)` maps to texture coordinates; the default is this palette's band_uv
    (the station palette of #144 passes its own).

    The light is mostly from above (the template is turned around Y by the world-builder, so a
    side light would point the wrong way) times a height ambient occlusion.
    """
    uv = band_uv if uv is None else uv
    normals = vertex_normals(mesh.vertices, mesh.faces)
    height = mesh.vertices[:, 1].max()
    t_raw = mesh.vertices[:, 1] / height
    t = gradient[0] + (gradient[1] - gradient[0]) * t_raw
    sky = 0.5 + 0.5 * normals[:, 1]
    side = 0.15 * np.clip(normals[:, 2] * 0.5 + normals[:, 0] * 0.3, -1, 1)
    occlusion = 0.72 + 0.28 * np.clip(t_raw / 0.3, 0, 1)
    light = np.clip((0.22 + 0.78 * sky + side) * occlusion, 0, 1)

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
                uvs.append(uv(np.array([material]), t[vertex : vertex + 1], light[vertex : vertex + 1])[0])
            tri.append(index)
        indices.append(tri)
    return (
        np.array(positions, dtype=np.float32),
        np.array(out_normals, dtype=np.float32),
        np.array(uvs, dtype=np.float32),
        np.array(indices, dtype=np.uint16),
    )


# ---------------------------------------------------------------------------
# GLB writer (own, so the bytes are stable: no generator string with a version or date)
# ---------------------------------------------------------------------------


def _pad(data: bytes, filler: bytes) -> bytes:
    return data + filler * ((4 - len(data) % 4) % 4)


def write_glb(path, name: str, positions, normals, uvs, indices, png: bytes, texture_name: str = "world1_palette") -> bytes:
    chunks = [
        positions.astype("<f4").tobytes(),
        normals.astype("<f4").tobytes(),
        uvs.astype("<f4").tobytes(),
        indices.astype("<u2").tobytes(),
        png,
    ]
    views, offset, blob = [], 0, b""
    targets = [34962, 34962, 34962, 34963, None]
    for data, target in zip(chunks, targets):
        padded = _pad(data, b"\x00")
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target:
            view["target"] = target
        views.append(view)
        blob += padded
        offset += len(padded)
    lo = [float(x) for x in positions.min(axis=0)]
    hi = [float(x) for x in positions.max(axis=0)]
    document = {
        "asset": {"version": "2.0", "generator": "materiavis world1 kit generator"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": name, "mesh": 0}],
        "meshes": [
            {
                "name": name,
                "primitives": [
                    {
                        "attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2},
                        "indices": 3,
                        "material": 0,
                    }
                ],
            }
        ],
        "materials": [
            {
                "name": texture_name,
                "pbrMetallicRoughness": {
                    "baseColorTexture": {"index": 0},
                    "metallicFactor": 0.0,
                    "roughnessFactor": 1.0,
                },
            }
        ],
        "textures": [{"source": 0, "sampler": 0}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
        "images": [{"name": texture_name, "mimeType": "image/png", "bufferView": 4}],
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(positions), "type": "VEC3", "min": lo, "max": hi},
            {"bufferView": 1, "componentType": 5126, "count": len(normals), "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": len(uvs), "type": "VEC2"},
            {"bufferView": 3, "componentType": 5123, "count": int(indices.size), "type": "SCALAR"},
        ],
        "bufferViews": views,
        "buffers": [{"byteLength": len(blob)}],
    }
    json_bytes = _pad(json.dumps(document, separators=(",", ":"), sort_keys=True).encode("utf-8"), b" ")
    total = 12 + 8 + len(json_bytes) + 8 + len(blob)
    data = (
        struct.pack("<III", 0x46546C67, 2, total)
        + struct.pack("<II", len(json_bytes), 0x4E4F534A)
        + json_bytes
        + struct.pack("<II", len(blob), 0x004E4942)
        + blob
    )
    with open(path, "wb") as handle:
        handle.write(data)
    return data


def read_glb(path):
    """Read a GLB written by write_glb (or any single-primitive GLB). Returns a dict."""
    with open(path, "rb") as handle:
        data = handle.read()
    magic, version, total = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67 and version == 2 and total == len(data), "not a glTF 2.0 binary"
    json_len, json_type = struct.unpack_from("<II", data, 12)
    assert json_type == 0x4E4F534A
    document = json.loads(data[20 : 20 + json_len])
    bin_start = 20 + json_len + 8
    blob = data[bin_start:]

    def view_bytes(index):
        view = document["bufferViews"][index]
        return blob[view.get("byteOffset", 0) : view.get("byteOffset", 0) + view["byteLength"]]

    def accessor(index, dtype, width):
        acc = document["accessors"][index]
        raw = np.frombuffer(view_bytes(acc["bufferView"]), dtype=dtype)
        return raw.reshape(-1, width) if width > 1 else raw

    primitive = document["meshes"][0]["primitives"][0]
    attributes = primitive["attributes"]
    image_view = document["images"][0]["bufferView"] if document.get("images") else None
    return {
        "document": document,
        "positions": accessor(attributes["POSITION"], "<f4", 3).astype(np.float64),
        "normals": accessor(attributes["NORMAL"], "<f4", 3).astype(np.float64),
        "uvs": accessor(attributes["TEXCOORD_0"], "<f4", 2).astype(np.float64),
        "indices": accessor(primitive["indices"], "<u2", 1).astype(np.int64).reshape(-1, 3),
        "png": view_bytes(image_view) if image_view is not None else None,
    }
