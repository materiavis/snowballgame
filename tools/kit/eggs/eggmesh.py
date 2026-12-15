"""Mesh helpers of the eggs kit: palette texture, egg surface, GLB writer.

Conventions: 1 unit = 1 stud, Y up, front +Z, origin at the bottom centre.
Everything here is deterministic: no clocks, no hashing, no random state of its own.
"""

from __future__ import annotations

import io
import json
import math
import struct

import numpy as np
from PIL import Image

# ---------------------------------------------------------------------------
# Palette: one 256 x 128 texture for the kit (issue #174, look reference: Technik-Budget).
# Eight bands of 16 rows. Inside a band: column = baked light (0 dark .. 1 lit),
# row = gradient (0 .. 1). Rows 0-1 and 14-15 repeat the edge rows so filtering and mip
# levels do not bleed into the next band. UVs stay at the texel centres inside a band.
# ---------------------------------------------------------------------------

TEX_W, TEX_H = 256, 128
BAND_ROWS = 16
BAND_PAD = 2
BAND_COUNT = TEX_H // BAND_ROWS

SHELL, RIDGE, DOT, SPARKLE = range(4)
MATERIAL_NAMES = ["shell", "ridge", "dot", "sparkle"]


def hex_colour(code: str) -> np.ndarray:
    code = code.lstrip("#")
    return np.array([int(code[i : i + 2], 16) for i in (0, 2, 4)], dtype=np.float64) / 255.0


# Colours from issue #174, section Spielraum (a suggestion that Gate 1 confirms or changes).
SHELL_LOW, SHELL_HIGH = hex_colour("C9D2FF"), hex_colour("FFFFFF")
RIDGE_LOW, RIDGE_HIGH = hex_colour("3DA8FF"), hex_colour("BDF0FF")
DOT_BASE = hex_colour("E8322C")
SPARKLE_BASE = hex_colour("BDF0FF")

# Shadow of the look reference: darker, cooler and more saturated rather than grey.
SHADOW_TINT = np.array([0.62, 0.68, 0.92])
LUMA = np.array([0.299, 0.587, 0.114])


def _shade(base: np.ndarray, light: float) -> np.ndarray:
    shadow = base * SHADOW_TINT
    luma = float(shadow @ LUMA)
    shadow = np.clip(luma + (shadow - luma) * 1.3, 0.0, 1.0)
    return shadow + (base - shadow) * light


def band_colour(material: int, t: float, light: float) -> np.ndarray:
    if material == RIDGE:
        base = RIDGE_LOW + (RIDGE_HIGH - RIDGE_LOW) * t
    elif material == DOT:
        base = DOT_BASE * (0.92 + 0.08 * t)
    elif material == SPARKLE:
        # A glint: nearly no shading, so it stays a light point.
        return np.clip(SPARKLE_BASE * (0.9 + 0.1 * light) + 0.06 * t, 0.0, 1.0)
    else:
        base = SHELL_LOW + (SHELL_HIGH - SHELL_LOW) * t
    return np.clip(_shade(np.clip(base, 0.0, 1.0), light), 0.0, 1.0)


def palette_image() -> Image.Image:
    pixels = np.zeros((TEX_H, TEX_W, 3), dtype=np.uint8)
    inner = BAND_ROWS - 2 * BAND_PAD - 1
    for band in range(BAND_COUNT):
        material = band if band < len(MATERIAL_NAMES) else SHELL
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


def band_uv(material: int, t: float, light: float) -> tuple[float, float]:
    inner = BAND_ROWS - 2 * BAND_PAD - 1
    u = (0.5 + (TEX_W - 1) * min(1.0, max(0.0, light))) / TEX_W
    v = (material * BAND_ROWS + BAND_PAD + inner * min(1.0, max(0.0, t)) + 0.5) / TEX_H
    return u, v


def material_of_uv(uv: np.ndarray) -> np.ndarray:
    return np.floor(uv[:, 1] * TEX_H / BAND_ROWS).astype(int)


# ---------------------------------------------------------------------------
# Egg surface: a surface of revolution, parameter phi in [0, pi] from the bottom pole to the
# top pole and theta around Y (theta = 0 at +Z, the front; theta = 90 deg at +X).
#   y(phi) = H / 2 * (1 - cos phi)
#   r(phi) = K * sin phi * (1 + k cos phi)      k > 0: wider below the middle
# ---------------------------------------------------------------------------


class Egg:
    def __init__(self, width: float, height: float, bulge: float):
        self.height = height
        self.bulge = bulge
        # Widest point of sin(phi) * (1 + k cos(phi)): golden-section search, deterministic.
        lo, hi = 0.0, math.pi
        g = (math.sqrt(5.0) - 1.0) / 2.0
        for _ in range(200):
            a = hi - g * (hi - lo)
            b = lo + g * (hi - lo)
            if self._shape(a) > self._shape(b):
                hi = b
            else:
                lo = a
        self.phi_widest = (lo + hi) / 2.0
        self.scale = (width / 2.0) / self._shape(self.phi_widest)

    def _shape(self, phi: float) -> float:
        return math.sin(phi) * (1.0 + self.bulge * math.cos(phi))

    def radius(self, phi: float) -> float:
        return self.scale * self._shape(phi)

    def y(self, phi: float) -> float:
        return self.height / 2.0 * (1.0 - math.cos(phi))

    def phi_at(self, y: float) -> float:
        return math.acos(min(1.0, max(-1.0, 1.0 - 2.0 * y / self.height)))

    def d_profile(self, phi: float) -> tuple[float, float]:
        """(dr/dphi, dy/dphi)."""
        k = self.bulge
        dr = self.scale * (math.cos(phi) * (1.0 + k * math.cos(phi)) - k * math.sin(phi) ** 2)
        dy = self.height / 2.0 * math.sin(phi)
        return dr, dy

    def point(self, theta: float, phi: float) -> np.ndarray:
        r = self.radius(phi)
        return np.array([r * math.sin(theta), self.y(phi), r * math.cos(theta)])

    def normal(self, theta: float, phi: float) -> np.ndarray:
        dr, dy = self.d_profile(phi)
        length = math.hypot(dr, dy)
        if length < 1e-12:
            return np.array([0.0, -1.0 if phi < math.pi / 2 else 1.0, 0.0])
        n_radial, n_y = dy / length, -dr / length
        return np.array([n_radial * math.sin(theta), n_y, n_radial * math.cos(theta)])

    def frame(self, theta: float, phi: float):
        """Unit tangents (around, up the profile) and the arc length per radian of each."""
        dr, dy = self.d_profile(phi)
        along = math.hypot(dr, dy)
        e_theta = np.array([math.cos(theta), 0.0, -math.sin(theta)])
        e_phi = np.array([dr * math.sin(theta), dy, dr * math.cos(theta)]) / along
        return e_theta, e_phi, max(self.radius(phi), 1e-6), along


# ---------------------------------------------------------------------------
# GLB writer (own, so the bytes are stable: no generator string with a version or a date)
# ---------------------------------------------------------------------------


def _pad(data: bytes, filler: bytes) -> bytes:
    return data + filler * ((4 - len(data) % 4) % 4)


def write_glb(path, name: str, positions, normals, uvs, indices, png: bytes) -> bytes:
    chunks = [
        positions.astype("<f4").tobytes(),
        normals.astype("<f4").tobytes(),
        uvs.astype("<f4").tobytes(),
        indices.astype("<u2").tobytes(),
        png,
    ]
    targets = [34962, 34962, 34962, 34963, None]
    views, offset, blob = [], 0, b""
    for data, target in zip(chunks, targets):
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target:
            view["target"] = target
        views.append(view)
        padded = _pad(data, b"\x00")
        blob += padded
        offset += len(padded)
    lo = [float(x) for x in positions.astype("<f4").min(axis=0)]
    hi = [float(x) for x in positions.astype("<f4").max(axis=0)]
    document = {
        "asset": {"version": "2.0", "generator": "materiavis eggs kit generator"},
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
                "name": "eggs_palette",
                "pbrMetallicRoughness": {
                    "baseColorTexture": {"index": 0},
                    "metallicFactor": 0.0,
                    "roughnessFactor": 1.0,
                },
            }
        ],
        "textures": [{"source": 0, "sampler": 0}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
        "images": [{"name": "eggs_palette", "mimeType": "image/png", "bufferView": 4}],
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
