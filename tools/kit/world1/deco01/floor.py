"""The round floor of the village square, SquareFloor_1 (issue #193): one mesh of set deco01.

A flat disc of packed snow, 80 studs across and 0.2 high, with a soft rim of low rounded paving
stones in the rock colours. The stones are never higher than the top of the disc (no step). No
lights (look reference, Weihnachts-Look: lights only on large firs and stations).

Built directly in studs: 1 unit = 1 stud, Y up, front +Z, origin at the bottom centre. The first
stone sits exactly on the +Z axis and every other stone is turned away from it, so the mesh has
a front the check can find. Everything is drawn from one seed in a fixed order: the same seed
gives the same mesh. generate.py writes it, check.py rebuilds it to compare with the .glb.
"""

from __future__ import annotations

import math

import numpy as np

import meshkit as mk
from meshkit import ROCK, SNOW

SEED = 19301
DIAMETER = 80.0
HEIGHT = 0.2
BUDGET = 1200

# Snow disc: a lathe with SNOW_SEGMENTS around (a multiple of 4, so ring vertices lie on the
# x and z axes and the bounding box is exactly 80 x 80). Profile from the outer edge inwards:
# the edge at ground level, the low bed the stones lie in, the soft lip up to the top, the top.
SNOW_SEGMENTS = 32
EDGE_R = DIAMETER / 2
BED = (36.9, 0.07)  # (radius, height) where the bed meets the inner side of the stones
LIP = (36.3, HEIGHT)  # top of the soft lip; from here inwards the disc is flat at 0.2
INNER_R = 20.0  # one more ring on the top, so the packed snow can vary in shade
LIP_WOBBLE = 0.12  # studs: the lip is not a perfect circle

# Paving stones: rounded slabs on the rim, one ring of them.
STONES = 39  # odd, so no stone sits opposite the front stone
STONE_SEGMENTS = 8  # with the superellipse: a rounded rectangle with flat ends
STONE_EXPONENT = 0.5
STONE_RING_R = 38.3  # centre line of the stones
STONE_GAP = 0.8  # studs between two stones along the ring
STONE_HALF_DEPTH = 1.2  # radial half size
# The underside of a stone lies inside the snow bed and is never seen, so a stone has none:
# 8 triangles less per stone, room for more and rounder stones.
STONE_BASE_Y = 0.004  # just above the disc's underside, below the snow bed everywhere
STONE_TOP = (0.155, 0.19)  # top of a stone, drawn per stone; never above HEIGHT

# Baked shade (palette column, 0 dark .. 1 lit) and height gradient (palette row) per ring.
SNOW_T = 0.5
SNOW_LIGHT = {"edge": 0.55, "bed": 0.30, "lip": 0.62, "inner": 0.74, "centre": 0.78}
SNOW_LIGHT_NOISE = 0.06
STONE_LIGHT = {"base": 0.42, "shoulder": 0.80, "top": 0.97}
STONE_T = {"base": 0.15, "top": (0.55, 0.95)}


def snow_disc(rng):
    """The packed-snow disc as one closed lathe shell, and the shade of each of its vertices."""
    wobble = mk.Noise(rng, 4, 0.18, LIP_WOBBLE)
    phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        # Only the rings above the ground wobble: the outer edge stays a true circle of 40.
        points = np.stack([np.cos(theta + phase), np.zeros_like(theta), np.sin(theta + phase)], axis=1) * 30.0
        wob = 1.0 + wobble(points) / BED[0]
        return np.where(ys > 1e-9, wob, 1.0)

    profile = [(0.0, 0.0), (EDGE_R, 0.0), BED, LIP, (INNER_R, HEIGHT), (0.0, HEIGHT)]
    mesh = mk.lathe(profile, [SNOW] * (len(profile) - 1), SNOW_SEGMENTS, radial=radial)
    # Vertex order of the lathe: bottom pole, then SNOW_SEGMENTS per ring, then the top pole.
    rings = ["centre", "edge", "bed", "lip", "inner", "centre"]
    light = [SNOW_LIGHT[rings[0]]]
    for ring in rings[1:-1]:
        light += [SNOW_LIGHT[ring]] * SNOW_SEGMENTS
    light.append(SNOW_LIGHT[rings[-1]])
    light = np.array(light) + SNOW_LIGHT_NOISE * (rng.random(len(mesh.vertices)) - 0.5) * 2
    return mesh, np.clip(light, 0, 1), np.full(len(mesh.vertices), SNOW_T)


def stone(rng, angle_deg):
    """One paving stone centred on the ring at `angle_deg` (90 = front, +Z), long side along it."""
    pitch = 2 * math.pi * STONE_RING_R / STONES
    half_len = (pitch - STONE_GAP) / 2 * (0.9 + 0.1 * rng.random())
    half_depth = STONE_HALF_DEPTH * (0.93 + 0.07 * rng.random())
    top = STONE_TOP[0] + (STONE_TOP[1] - STONE_TOP[0]) * rng.random()
    shoulder = STONE_BASE_Y + 0.8 * (top - STONE_BASE_Y)
    yaw = (rng.random() - 0.5) * 6.0
    ring_r = STONE_RING_R + (rng.random() - 0.5) * 0.16
    t_top = STONE_T["top"][0] + (STONE_T["top"][1] - STONE_T["top"][0]) * rng.random()
    profile = [(1.0, STONE_BASE_Y), (0.8, shoulder), (0.0, top)]
    slab = mk.lathe(
        profile,
        [ROCK] * 2,
        STONE_SEGMENTS,
        phase=math.pi / STONE_SEGMENTS,
        sx=half_len,
        sz=half_depth,
        exponent=STONE_EXPONENT,
    )
    # Local X runs along the ring, local Z points outwards: turn local Z onto the radius.
    phi = math.radians(angle_deg)
    slab = slab.transformed(mk.rot_y(90.0 - angle_deg + yaw), offset=(ring_r * math.cos(phi), 0.0, ring_r * math.sin(phi)))
    n = STONE_SEGMENTS
    light = np.array([STONE_LIGHT["base"]] * n + [STONE_LIGHT["shoulder"]] * n + [STONE_LIGHT["top"]])
    t = np.array([STONE_T["base"]] * n + [t_top] * (n + 1))
    return slab, light, t


def build(seed: int = SEED):
    """The floor: (mesh, light per vertex, gradient per vertex, number of stones)."""
    rng = np.random.default_rng(seed)
    mesh, light, t = snow_disc(rng)
    step = 360.0 / STONES
    for k in range(STONES):
        # The front stone keeps its angle exactly; the others move a little along the ring.
        jitter = 0.0 if k == 0 else (rng.random() - 0.5) * 0.12 * step
        slab, s_light, s_t = stone(rng, 90.0 + k * step + jitter)
        mesh = mesh.add(slab)
        light = np.concatenate([light, s_light])
        t = np.concatenate([t, s_t])
    return mesh, light, t, STONES


def bake(mesh: mk.Mesh, light: np.ndarray, t: np.ndarray):
    """Positions, normals, UVs and indices for the .glb. Every shell has one material, so no
    vertex is split; the shade is set per vertex here instead of meshkit's light from above (a
    0.2 stud disc is lit the same everywhere, its shadows are drawn in)."""
    normals = mk.vertex_normals(mesh.vertices, mesh.faces)
    material = np.zeros(len(mesh.vertices), dtype=np.int64)
    for corner in range(3):
        material[mesh.faces[:, corner]] = mesh.materials
    uvs = mk.band_uv(material, t, light)
    return (
        mesh.vertices.astype(np.float32),
        normals.astype(np.float32),
        uvs.astype(np.float32),
        mesh.faces.astype(np.uint16),
    )
