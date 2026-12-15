"""Mesh helpers of the finds kit (issue #179): lofted shapes, palette texture, GLB writer.

Conventions: 1 unit = 1 stud, Y up, front +Z, origin at the bottom centre.
Everything here is deterministic: no clock, no hash order, no random state of its own.
"""

from __future__ import annotations

import io
import json
import math
import struct

import numpy as np
from PIL import Image

# ---------------------------------------------------------------------------
# Palette: one 256 x 128 texture for the whole kit, eight bands of 16 rows.
# Inside a band the column is the baked light (0 dark .. 1 lit) and the row is a tone
# gradient (0 .. 1). The two outer rows on each side repeat the edge rows, so mip levels
# do not bleed into the neighbouring band.
# ---------------------------------------------------------------------------

TEX_W, TEX_H = 256, 128
BAND_ROWS = 16
BAND_PAD = 2
PALETTE_FILE = "finds_palette.png"

SNOW, CHOCOLATE, RED, WHITE, GOLD, ICE, ROCK = range(7)
MATERIAL_NAMES = ["snow", "chocolate", "red", "white", "gold", "ice", "rock"]


def _hex(code: str) -> np.ndarray:
    code = code.lstrip("#")
    return np.array([int(code[i : i + 2], 16) for i in (0, 2, 4)], dtype=np.float64) / 255.0


# Colours named in issue #179 (per-part looks). Chocolate brown has no hex in the issue;
# the two tones are a choice inside "chocolate brown" (Spielraum: exact tones).
SNOW_LOW, SNOW_HIGH = _hex("C9D2FF"), _hex("FFFFFF")
CHOCOLATE_LOW, CHOCOLATE_HIGH = _hex("5E2F17"), _hex("7E4525")
RED_BASE = _hex("E8322C")
GOLD_BASE = _hex("FFC83D")
GOLD_SHADOW = _hex("C96A12")  # darker and more saturated, not grey
GOLD_SHINE = _hex("FFF0B0")
ICE_LOW, ICE_HIGH = _hex("3DA8FF"), _hex("BDF0FF")
ROCK_BASE = _hex("7C7FA8")
LUMA = np.array([0.299, 0.587, 0.114])
# Computed shadow: darker, cooler and more saturated instead of grey.
SHADOW_TINT = np.array([0.55, 0.58, 0.80])


def _shade(base: np.ndarray, light: float, tint: np.ndarray = SHADOW_TINT) -> np.ndarray:
    shadow = base * tint
    luma = float(shadow @ LUMA)
    shadow = np.clip(luma + (shadow - luma) * 1.25, 0.0, 1.0)
    return shadow + (base - shadow) * light


def band_colour(material: int, t: float, light: float) -> np.ndarray:
    if material in (SNOW, WHITE):
        # Snow gradient #C9D2FF -> #FFFFFF: the light and (for snow) the tone both move along it.
        s = light if material == WHITE else 0.6 * light + 0.4 * t
        return SNOW_LOW + (SNOW_HIGH - SNOW_LOW) * min(1.0, max(0.0, s))
    if material == CHOCOLATE:
        base = CHOCOLATE_LOW + (CHOCOLATE_HIGH - CHOCOLATE_LOW) * t
        return np.clip(_shade(base, light, np.array([0.62, 0.55, 0.62])), 0, 1)
    if material == RED:
        return np.clip(_shade(RED_BASE * (0.92 + 0.08 * t), light, np.array([0.62, 0.45, 0.62])), 0, 1)
    if material == GOLD:
        k = min(1.0, light / 0.75)
        colour = GOLD_SHADOW + (GOLD_BASE - GOLD_SHADOW) * k
        if light > 0.85:  # painted shine
            colour = colour + (GOLD_SHINE - colour) * (light - 0.85) / 0.15
        return np.clip(colour, 0, 1)
    if material == ICE:
        base = ICE_LOW + (ICE_HIGH - ICE_LOW) * t
        colour = _shade(base, min(1.0, light / 0.7), np.array([0.70, 0.80, 0.98]))
        if light > 0.8:  # painted white highlight
            colour = colour + (1.0 - colour) * (light - 0.8) / 0.2
        return np.clip(colour, 0, 1)
    if material == ROCK:
        return np.clip(_shade(ROCK_BASE * (0.92 + 0.2 * t), light), 0, 1)
    return np.array([0.5, 0.5, 0.5])


def palette_image() -> Image.Image:
    pixels = np.zeros((TEX_H, TEX_W, 3), dtype=np.uint8)
    inner = BAND_ROWS - 2 * BAND_PAD - 1
    for band in range(TEX_H // BAND_ROWS):
        material = band if band < len(MATERIAL_NAMES) else SNOW  # the spare band repeats snow
        for row in range(BAND_ROWS):
            t = min(1.0, max(0.0, (row - BAND_PAD) / inner))
            for col in range(TEX_W):
                colour = band_colour(material, t, col / (TEX_W - 1))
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
    """Indexed triangles with one material per face.

    `tone` and `light` are optional values per vertex (NaN = worked out when baking): the tone is
    the position in the band's gradient, the light the baked brightness. Shells that do not share
    vertex indices get no smoothing between them, so a shell made with `faceted()` stays flat.
    """

    def __init__(self, vertices=None, faces=None, materials=None, tone=None, light=None):
        self.vertices = np.zeros((0, 3)) if vertices is None else np.asarray(vertices, dtype=np.float64)
        self.faces = np.zeros((0, 3), dtype=np.int64) if faces is None else np.asarray(faces, dtype=np.int64)
        self.materials = np.zeros(0, dtype=np.int64) if materials is None else np.asarray(materials, dtype=np.int64)
        count = len(self.vertices)
        self.tone = np.full(count, np.nan) if tone is None else np.asarray(tone, dtype=np.float64)
        self.light = np.full(count, np.nan) if light is None else np.asarray(light, dtype=np.float64)

    def add(self, other: "Mesh") -> "Mesh":
        return Mesh(
            np.vstack([self.vertices, other.vertices]),
            np.vstack([self.faces, other.faces + len(self.vertices)]),
            np.concatenate([self.materials, other.materials]),
            np.concatenate([self.tone, other.tone]),
            np.concatenate([self.light, other.light]),
        )

    def transformed(self, matrix=None, offset=(0.0, 0.0, 0.0)) -> "Mesh":
        vertices = self.vertices if matrix is None else self.vertices @ np.asarray(matrix).T
        faces = self.faces.copy()
        if matrix is not None and np.linalg.det(matrix) < 0:
            faces = faces[:, ::-1]
        return Mesh(vertices + np.asarray(offset), faces, self.materials.copy(), self.tone.copy(), self.light.copy())

    def faceted(self) -> "Mesh":
        """Give every face its own three vertices: flat shading (crystal facets)."""
        index = self.faces.reshape(-1)
        faces = np.arange(len(index)).reshape(-1, 3)
        return Mesh(self.vertices[index], faces, self.materials.copy(), self.tone[index], self.light[index])

    def with_tone(self, values) -> "Mesh":
        self.tone = np.broadcast_to(np.asarray(values, dtype=np.float64), (len(self.vertices),)).copy()
        return self

    def with_light(self, values) -> "Mesh":
        self.light = np.broadcast_to(np.asarray(values, dtype=np.float64), (len(self.vertices),)).copy()
        return self

    @property
    def triangle_count(self) -> int:
        return len(self.faces)


def merge(meshes) -> Mesh:
    result = Mesh()
    for mesh in meshes:
        result = result.add(mesh)
    return result


def rot_x(deg: float) -> np.ndarray:
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_y(deg: float) -> np.ndarray:
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_z(deg: float) -> np.ndarray:
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def ring(n: int, rx: float, rz: float, y: float, *, exponent: float = 1.0, phase: float = 0.0, radial=None):
    """n points of an ellipse (exponent 1) or a rounded rectangle (exponent < 1) at height y."""
    theta = phase + 2 * math.pi * np.arange(n) / n
    c, s = np.cos(theta), np.sin(theta)
    x = np.sign(c) * np.abs(c) ** exponent * rx
    z = np.sign(s) * np.abs(s) ** exponent * rz
    if radial is not None:
        x, z = x * radial, z * radial
    return np.stack([x, np.full(n, float(y)), z], axis=1)


def loft(sections, materials, *, start_cap=None, end_cap=None, start_pole=None, end_pole=None) -> Mesh:
    """Join rings of the same point count to a tube. `materials[i]` colours the band between
    sections i and i + 1. A cap closes an end with a fan to `*_pole` (default: the ring's
    middle); `start_cap` / `end_cap` is the fan's material."""
    sections = [np.asarray(s, dtype=np.float64) for s in sections]
    n = len(sections[0])
    assert all(len(s) == n for s in sections) and len(materials) == len(sections) - 1
    vertices = np.vstack(sections)
    faces, face_materials = [], []
    for i, material in enumerate(materials):
        a, b = i * n, (i + 1) * n
        for j in range(n):
            k = (j + 1) % n
            faces.append((a + j, a + k, b + k))
            faces.append((a + j, b + k, b + j))
            face_materials.extend([material, material])
    extra = []
    for cap, pole, base, flip in (
        (start_cap, start_pole, 0, True),
        (end_cap, end_pole, (len(sections) - 1) * n, False),
    ):
        if cap is None:
            continue
        section = sections[base // n]
        centre = len(vertices) + len(extra)
        extra.append(section.mean(axis=0) if pole is None else np.asarray(pole, dtype=np.float64))
        for j in range(n):
            k = (j + 1) % n
            faces.append((base + k, base + j, centre) if flip else (base + j, base + k, centre))
            face_materials.append(cap)
    if extra:
        vertices = np.vstack([vertices, np.array(extra)])
    return orient_outward(Mesh(vertices, np.array(faces), np.array(face_materials)))


def orient_outward(mesh: Mesh) -> Mesh:
    """Flip a shell whose signed volume is negative, so its front faces point outward."""
    v = mesh.vertices[mesh.faces]
    centre = mesh.vertices.mean(axis=0)
    v = v - centre
    if np.einsum("ij,ij->i", v[:, 0], np.cross(v[:, 1], v[:, 2])).sum() < 0:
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


# ---------------------------------------------------------------------------
# Finishing: fit to the size from the issue, bake light into UVs
# ---------------------------------------------------------------------------


def fit(mesh: Mesh, size) -> Mesh:
    """Scale the bounding box to exactly `size` (w, h, d), bottom at y = 0, centred on x and z."""
    lo, hi = mesh.vertices.min(axis=0), mesh.vertices.max(axis=0)
    scale = np.asarray(size, dtype=np.float64) / (hi - lo)
    vertices = (mesh.vertices - (lo + hi) / 2) * scale
    vertices[:, 1] += size[1] / 2
    half = np.asarray(size) / 2
    vertices[:, 0] = np.clip(vertices[:, 0], -half[0], half[0])
    vertices[:, 1] = np.clip(vertices[:, 1], 0.0, size[1])
    vertices[:, 2] = np.clip(vertices[:, 2], -half[2], half[2])
    return Mesh(vertices, mesh.faces, mesh.materials, mesh.tone, mesh.light)


# Key light from the upper front left. The client turns a find (also when it sticks in the ball),
# so most of the light is soft and from above; the key only separates facets.
KEY_LIGHT = np.array([-0.45, 0.60, 0.66])
KEY_LIGHT = KEY_LIGHT / np.linalg.norm(KEY_LIGHT)


def bake(mesh: Mesh):
    """Return (positions, normals, uvs, indices): light and tone go into the UVs."""
    normals = vertex_normals(mesh.vertices, mesh.faces)
    height = mesh.vertices[:, 1].max()
    auto_tone = mesh.vertices[:, 1] / height
    tone = np.where(np.isnan(mesh.tone), auto_tone, mesh.tone)
    sky = 0.5 + 0.5 * normals[:, 1]
    key = np.clip(normals @ KEY_LIGHT, 0, 1)
    auto_light = np.clip(0.30 + 0.42 * sky + 0.36 * key, 0, 1)
    light = np.where(np.isnan(mesh.light), auto_light, mesh.light)

    keys = {}
    positions, out_normals, uvs, indices = [], [], [], []
    for face, material in zip(mesh.faces, mesh.materials):
        tri = []
        for vertex in face:
            key_ = (int(vertex), int(material))
            index = keys.get(key_)
            if index is None:
                index = len(positions)
                keys[key_] = index
                positions.append(mesh.vertices[vertex])
                out_normals.append(normals[vertex])
                uvs.append(band_uv(np.array([material]), tone[vertex : vertex + 1], light[vertex : vertex + 1])[0])
            tri.append(index)
        indices.append(tri)
    return (
        np.array(positions, dtype=np.float32),
        np.array(out_normals, dtype=np.float32),
        np.array(uvs, dtype=np.float32),
        np.array(indices, dtype=np.uint16),
    )


# ---------------------------------------------------------------------------
# GLB writer and reader (own, so the bytes are stable: no version or date inside)
# ---------------------------------------------------------------------------


def _pad(data: bytes, filler: bytes) -> bytes:
    return data + filler * ((4 - len(data) % 4) % 4)


def write_glb(path, name: str, positions, normals, uvs, indices, png: bytes) -> bytes:
    chunks = [
        (positions.astype("<f4").tobytes(), 34962),
        (normals.astype("<f4").tobytes(), 34962),
        (uvs.astype("<f4").tobytes(), 34962),
        (indices.astype("<u2").tobytes(), 34963),
        (png, None),
    ]
    views, blob = [], b""
    for data, target in chunks:
        view = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)}
        if target:
            view["target"] = target
        views.append(view)
        blob += _pad(data, b"\x00")
    document = {
        "asset": {"version": "2.0", "generator": "materiavis finds kit generator"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": name, "mesh": 0}],
        "meshes": [
            {
                "name": name,
                "primitives": [
                    {"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}
                ],
            }
        ],
        "materials": [
            {
                "name": "finds_palette",
                "pbrMetallicRoughness": {
                    "baseColorTexture": {"index": 0},
                    "metallicFactor": 0.0,
                    "roughnessFactor": 1.0,
                },
            }
        ],
        "textures": [{"source": 0, "sampler": 0}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
        "images": [{"name": "finds_palette", "mimeType": "image/png", "bufferView": 4}],
        "accessors": [
            {
                "bufferView": 0,
                "componentType": 5126,
                "count": len(positions),
                "type": "VEC3",
                "min": [float(x) for x in positions.min(axis=0)],
                "max": [float(x) for x in positions.max(axis=0)],
            },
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


def read_glb(path) -> dict:
    """Read a single-primitive GLB as write_glb makes it."""
    with open(path, "rb") as handle:
        data = handle.read()
    magic, version, total = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67 and version == 2 and total == len(data), "not a glTF 2.0 binary"
    json_len, json_type = struct.unpack_from("<II", data, 12)
    assert json_type == 0x4E4F534A
    document = json.loads(data[20 : 20 + json_len])
    blob = data[20 + json_len + 8 :]

    def view_bytes(index):
        view = document["bufferViews"][index]
        start = view.get("byteOffset", 0)
        return blob[start : start + view["byteLength"]]

    def accessor(index, dtype, width):
        raw = np.frombuffer(view_bytes(document["accessors"][index]["bufferView"]), dtype=dtype)
        return raw.reshape(-1, width) if width > 1 else raw

    primitive = document["meshes"][0]["primitives"][0]
    attributes = primitive["attributes"]
    images = document.get("images") or []
    return {
        "document": document,
        "positions": accessor(attributes["POSITION"], "<f4", 3).astype(np.float64),
        "normals": accessor(attributes["NORMAL"], "<f4", 3).astype(np.float64),
        "uvs": accessor(attributes["TEXCOORD_0"], "<f4", 2).astype(np.float64),
        "indices": accessor(primitive["indices"], "<u2", 1).astype(np.int64).reshape(-1, 3),
        "png": view_bytes(images[0]["bufferView"]) if images else None,
    }
