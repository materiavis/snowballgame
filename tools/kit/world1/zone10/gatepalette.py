"""Palette of the WorldGate of set zone10 (issue #155).

The obstacle palette of the kit (../shared/meshkit.py) has no glowing colour, no clear ice and no
gold, and the world gate is "half transparent, glowing" like the barrier (plan 4.3, concept 7.6).
The shared palette may not change for a zone (it would change every uploaded mesh), and the
station palette lives in the stations set, which a zone set does not import. So the gate gets a
small palette of its own in this set, built exactly like the shared one: 256 x 128, eight bands
of 16 rows, column = baked light, row = height gradient, shading in the texture.

Colours: snow and rock are the ones of the shared palette; ice, glow, flake and gold use the
colour values of the barrier (stations set, look review of 2026-12-12 on #144), so gate and
barrier read as one family. No new colour is introduced here.

Deterministic: no clocks, no random state.
"""

from __future__ import annotations

import io

import numpy as np
from PIL import Image

import meshkit as mk

TEX_W, TEX_H = 256, 128
BAND_ROWS = 16
BAND_PAD = 2

SNOW, ROCK, ICE, GLOW, FLAKE, GOLD, GLOWGOLD = range(7)
MATERIAL_NAMES = ["snow", "rock", "ice", "glow", "flake", "gold", "glowing gold"]

# The values of the barrier (tools/kit/world1/stations/stationkit.py), read there, not imported.
ICE_RAMP = [mk._hex("2F8FDD"), mk._hex("6CC4F7"), mk._hex("A9E4FF"), mk._hex("F2FCFF")]
GLOW_LOW, GLOW_HIGH = mk._hex("1E9BF0"), mk._hex("6FD6FF")
FLAKE_LOW, FLAKE_HIGH = mk._hex("EAF8FF"), mk._hex("FFFFFF")
GOLD_RAMP = [mk._hex("B56A00"), mk._hex("F2A70C"), mk._hex("FFCF2E"), mk._hex("FFF7C2")]
GLOWGOLD_LOW, GLOWGOLD_HIGH = mk._hex("FFB81E"), mk._hex("FFE884")


def _ramp(stops, s: float) -> np.ndarray:
    s = min(1.0, max(0.0, s)) * (len(stops) - 1)
    i = min(len(stops) - 2, int(s))
    return stops[i] + (stops[i + 1] - stops[i]) * (s - i)


def _band_colour(material: int, t: float, light: float) -> np.ndarray:
    if material == ROCK:
        return mk._band_colour(mk.ROCK, t, light)
    if material == ICE:
        return _ramp(ICE_RAMP, 0.65 * light + 0.35 * t)
    if material == GLOW:
        # A glow stays bright in the shadow: light and height only lift it.
        return GLOW_LOW + (GLOW_HIGH - GLOW_LOW) * min(1.0, max(0.0, 0.5 * light + 0.5 * t))
    if material == FLAKE:
        return FLAKE_LOW + (FLAKE_HIGH - FLAKE_LOW) * light
    if material == GOLD:
        return _ramp(GOLD_RAMP, 0.8 * light**1.2 + 0.2 * t)
    if material == GLOWGOLD:
        return GLOWGOLD_LOW + (GLOWGOLD_HIGH - GLOWGOLD_LOW) * light
    return mk._band_colour(mk.SNOW, t, light)


def palette_image() -> Image.Image:
    pixels = np.zeros((TEX_H, TEX_W, 3), dtype=np.uint8)
    inner = BAND_ROWS - 2 * BAND_PAD - 1
    for band in range(TEX_H // BAND_ROWS):
        material = band if band < len(MATERIAL_NAMES) else SNOW
        for row in range(BAND_ROWS):
            t = min(1.0, max(0.0, (row - BAND_PAD) / inner))
            for col in range(TEX_W):
                colour = np.clip(_band_colour(material, t, col / (TEX_W - 1)), 0.0, 1.0)
                pixels[band * BAND_ROWS + row, col] = np.round(colour * 255).astype(np.uint8)
    return Image.fromarray(pixels, "RGB")


def palette_png_bytes() -> bytes:
    buffer = io.BytesIO()
    palette_image().save(buffer, format="PNG", optimize=False, compress_level=9)
    return buffer.getvalue()


def band_uv(material: np.ndarray, t: np.ndarray, light: np.ndarray) -> np.ndarray:
    inner = BAND_ROWS - 2 * BAND_PAD - 1
    u = (0.5 + (TEX_W - 1) * np.clip(light, 0, 1)) / TEX_W
    v = (np.asarray(material) * BAND_ROWS + BAND_PAD + inner * np.clip(t, 0, 1) + 0.5) / TEX_H
    return np.stack([u, v], axis=1)


def band_of_uv(uv: np.ndarray) -> np.ndarray:
    return np.floor(uv[:, 1] * TEX_H / BAND_ROWS).astype(int)
