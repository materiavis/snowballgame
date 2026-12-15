"""Generator of the finds kit (issue #179): five find models, one mesh each.

    python tools/kit/finds/generate.py --out <folder>

Writes <folder>/glb/<Template>.glb, <folder>/finds_palette.png and tools/kit/finds/parts.json.
Every template comes from the fixed seed in TEMPLATES; the same seed gives the same bytes.
Sizes, budget and names come from issue #179. PineCone is "Not ready" there and is not built.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

import numpy as np

import meshkit as mk

HERE = Path(__file__).resolve().parent
ISSUE = 179
BUDGET = 400  # triangles per mesh, issue #179
LARGEST = 2.5  # largest dimension in studs at scale 1, issue #179

# part -> (seed, size (w, h, d) from the issue, role text)
TEMPLATES = {
    "ChocolateBar": (17901, (1.7, 2.5, 0.6), "prop (find): upright chocolate bar, lower half in a red wrapper"),
    "Edelweiss": (17902, (2.5, 2.5, 0.8), "prop (find): edelweiss blossom facing +Z, no stem"),
    "RockCrystal": (17903, (1.8, 2.5, 1.8), "prop (find): three blunt crystals on a small rock base"),
    "GoldenCowbell": (17904, (2.0, 2.5, 1.5), "prop (find): bulging golden cowbell with a red strap loop"),
    "YetiFootprint": (17905, (2.0, 2.5, 0.6), "prop (find): upright snow slab in the outline of a foot"),
}
NOT_BUILT = [
    {
        "part": "PineCone",
        "status": "Not ready",
        "reason": "waits for the owner decision on open question 1 of issue #179; no mesh, no seed, no upload",
    }
]


# ---------------------------------------------------------------------------
# ChocolateBar: a 2 x 3 bar; the lower row sits inside the wrapper.
# ---------------------------------------------------------------------------


def chocolate_bar(rng: np.random.Generator) -> mk.Mesh:
    n, e, phase = 16, 0.42, math.pi / 16

    def rect(rx, rz, y):
        return mk.ring(n, rx, rz, y, exponent=e, phase=phase)

    band_low = 0.40 + 0.02 * rng.random()
    band_high = band_low + 0.36
    top = 1.14
    wrapper = mk.loft(
        [
            rect(0.77, 0.24, 0.0),
            rect(0.85, 0.30, 0.09),
            rect(0.85, 0.30, band_low),
            rect(0.85, 0.30, band_high),
            rect(0.85, 0.30, top),
            rect(0.72, 0.20, top + 0.05),
        ],
        [mk.RED, mk.RED, mk.WHITE, mk.RED, mk.RED],
        start_cap=mk.RED,
    )
    wrapper.with_tone(np.clip(wrapper.vertices[:, 1] / top, 0, 1))
    body = mk.loft(
        [rect(0.74, 0.215, top - 0.08), rect(0.74, 0.215, 2.42), rect(0.66, 0.15, 2.5)],
        [mk.CHOCOLATE, mk.CHOCOLATE],
        end_cap=mk.CHOCOLATE,
    ).with_tone(0.25)
    pieces = [wrapper, body]
    # Squares: two columns, two visible rows, on the front and the back.
    half_w, half_h, rise, inset = 0.30, 0.26, 0.075, 0.09
    for side in (1.0, -1.0):
        for cx in (-0.355, 0.355):
            for cy in (1.52, 2.10):
                z0 = side * 0.20
                z1 = side * (0.215 + rise)
                corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
                base = [(cx + sx * half_w, cy + sy * half_h, z0) for sx, sy in corners]
                crown = [(cx + sx * (half_w - inset), cy + sy * (half_h - inset), z1) for sx, sy in corners]
                square = mk.loft(
                    [base, crown], [mk.CHOCOLATE], end_cap=mk.CHOCOLATE, end_pole=(cx, cy, z1 + side * 0.01)
                )
                square.with_tone(np.where(np.abs(square.vertices[:, 2]) > 0.25, 0.95, 0.35))
                pieces.append(square)
    return mk.merge(pieces)


# ---------------------------------------------------------------------------
# Edelweiss: eight thick petals (four long, four short) around a few round buds.
# ---------------------------------------------------------------------------


def _petal(length: float, width: float, thick: float, cup: float) -> mk.Mesh:
    """Built along +Y (y = distance from the middle), width along X, thickness along Z."""
    n = 6
    stations = [(0.14, 0.62, 0.80), (0.50, 1.00, 1.00), (0.87, 0.80, 0.82)]  # (share of length, width, thick)
    sections = []
    for share, w, th in stations:
        section = mk.ring(n, width * w, thick * th, share * length)
        section[:, 2] += cup * share * share
        sections.append(section)
    petal = mk.loft(sections, [mk.SNOW, mk.SNOW], end_cap=mk.SNOW, end_pole=(0.0, length, cup))
    return petal.with_tone(np.clip(0.15 + 0.85 * petal.vertices[:, 1] / length, 0, 1))


def edelweiss(rng: np.random.Generator) -> mk.Mesh:
    pieces = []
    for i in range(8):
        long = i % 2 == 0
        angle = 90.0 + i * 45.0 + (0.0 if long else float(rng.uniform(-5, 5)))
        length = 1.25 if long else float(rng.uniform(0.98, 1.06))
        width = 0.36 if long else 0.33
        petal = _petal(length, width, 0.21, 0.10 if long else 0.16)
        a = math.radians(angle)
        radial, tangent = (math.cos(a), math.sin(a), 0.0), (-math.sin(a), math.cos(a), 0.0)
        matrix = np.array([tangent, radial, (0.0, 0.0, 1.0)]).T
        pieces.append(petal.transformed(matrix, (0.0, 0.0, 0.0 if long else 0.05)))
    # Hub: closes the back and carries the buds.
    hub_rings = [(0.40, -0.16), (0.44, 0.02), (0.38, 0.20)]
    hub = mk.loft([mk.ring(8, r, r, z) for r, z in hub_rings], [mk.SNOW, mk.SNOW], start_cap=mk.SNOW,
                  start_pole=(0.0, -0.30, 0.0))
    hub = hub.transformed(mk.rot_x(90.0)).with_tone(0.1)
    pieces.append(hub)
    # Buds: one in the middle, five around it.
    buds = [(0.0, 0.0, 0.215)] + [
        (0.265 * math.cos(math.radians(90 + 72 * k)), 0.265 * math.sin(math.radians(90 + 72 * k)), 0.165)
        for k in range(5)
    ]
    for k, (x, y, r) in enumerate(buds):
        base = 0.20 if k == 0 else 0.15
        dome = mk.loft(
            [mk.ring(6, r, r, 0.0, phase=0.4 * k), mk.ring(6, r * 0.78, r * 0.78, r * 0.62, phase=0.4 * k)],
            [mk.GOLD],
            end_cap=mk.GOLD,
            end_pole=(0.0, r * 1.05, 0.0),
        )
        dome = dome.transformed(mk.rot_x(90.0), (x, y, base))
        pieces.append(dome)
    return mk.merge(pieces)


# ---------------------------------------------------------------------------
# RockCrystal: one tall and two short crystals with blunt tips on a small rock.
# ---------------------------------------------------------------------------


def _crystal(radius: float, length: float, bevel: float, phase: float) -> mk.Mesh:
    sections = [
        mk.ring(6, radius * 0.86, radius * 0.86, 0.0, phase=phase),
        mk.ring(6, radius, radius, length - bevel, phase=phase),
        mk.ring(6, radius * 0.50, radius * 0.50, length, phase=phase),
    ]
    crystal = mk.loft(sections, [mk.ICE, mk.ICE], end_cap=mk.ICE)
    crystal.with_tone(np.clip(crystal.vertices[:, 1] / length, 0, 1) ** 1.3)
    return crystal.faceted()


def rock_crystal(rng: np.random.Generator) -> mk.Mesh:
    n = 10
    lumps = [1.0 + rng.uniform(-0.07, 0.07, n) for _ in range(3)]
    rock = mk.loft(
        [
            mk.ring(n, 0.80, 0.80, 0.0, radial=lumps[0]),
            mk.ring(n, 0.90, 0.90, 0.24, radial=lumps[1]),
            mk.ring(n, 0.60, 0.60, 0.52, radial=lumps[2]),
        ],
        [mk.ROCK, mk.ROCK],
        start_cap=mk.ROCK,
        end_cap=mk.ROCK,
        end_pole=(0.0, 0.64, 0.0),
    )
    rock.with_tone(np.clip(rock.vertices[:, 1] / 0.64, 0, 1))
    jitter = rng.uniform(-3, 3, 3)
    tall = _crystal(0.43, 2.32, 0.34, 0.2).transformed(mk.rot_z(-4.0 + jitter[0]), (-0.08, 0.18, -0.12))
    right = _crystal(0.35, 1.30, 0.26, 0.6).transformed(
        mk.rot_y(-14.0) @ mk.rot_z(-33.0 + jitter[1]), (0.30, 0.22, 0.20)
    )
    left = _crystal(0.31, 1.02, 0.24, 0.0).transformed(
        mk.rot_y(28.0) @ mk.rot_z(38.0 + jitter[2]), (-0.36, 0.22, 0.24)
    )
    return mk.merge([rock, tall, right, left])


# ---------------------------------------------------------------------------
# GoldenCowbell: bulging bell with an elliptical mouth, thick strap loop on top.
# ---------------------------------------------------------------------------


def golden_cowbell(rng: np.random.Generator) -> mk.Mesh:
    n, depth = 16, 0.75
    bulge = 1.0 + 0.02 * float(rng.random())
    profile = [  # (rx, y): dark mouth, thick lip, low bulge, narrow shoulders
        (0.66, 0.36),
        (0.86, 0.20),
        (0.98, 0.28),
        (0.91, 0.45),
        (1.00 * bulge, 0.86),
        (0.90, 1.28),
        (0.66, 1.62),
        (0.44, 1.80),
    ]
    bell = mk.loft(
        [mk.ring(n, rx, rx * depth, y, phase=math.pi / n) for rx, y in profile],
        [mk.GOLD] * (len(profile) - 1),
        start_cap=mk.GOLD,
        end_cap=mk.GOLD,
        end_pole=(0.0, 1.86, 0.0),
    )
    # The mouth is dark inside: the first ring and its fan.
    inside = (np.arange(len(bell.vertices)) < n) | (np.arange(len(bell.vertices)) == len(bell.vertices) - 2)
    bell.light = np.where(inside, 0.05, np.nan)
    # Clapper: a thick ball that hangs out of the mouth and touches the ground.
    r = 0.25
    clapper = mk.loft(
        [mk.ring(7, r * math.sin(a), r * math.sin(a), r - r * math.cos(a)) for a in (0.7, 1.35, 2.1)],
        [mk.GOLD, mk.GOLD],
        start_cap=mk.GOLD,
        end_cap=mk.GOLD,
        start_pole=(0.0, 0.0, 0.0),
        end_pole=(0.0, 2 * r, 0.0),
    )
    clapper.with_light(np.clip(0.25 + 0.5 * clapper.vertices[:, 2] / r, 0.12, 0.6))
    # Strap loop: an arch in the XY plane, wider along Z than thick.
    cy, rx, ry, thick, wide = 1.74, 0.50, 0.60, 0.15, 0.36
    sections = []
    for a in np.linspace(-18.0, 198.0, 9):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        centre = np.array([rx * c, cy + ry * s, 0.0])
        out = np.array([c * ry, s * rx, 0.0])
        out /= np.linalg.norm(out)
        u = 2 * math.pi * np.arange(6) / 6
        sections.append(centre + np.outer(np.cos(u) * thick, out) + np.outer(np.sin(u) * wide, [0.0, 0.0, 1.0]))
    loop = mk.loft(sections, [mk.RED] * 8).with_tone(0.6)
    return mk.merge([bell, clapper, loop])


# ---------------------------------------------------------------------------
# YetiFootprint: snow slab in the outline of a foot, the print pressed into the front.
# ---------------------------------------------------------------------------


def _sole(n: int, scale: float, z: float, lean: float):
    theta = -math.pi / 2 + 2 * math.pi * (np.arange(n) + 0.5) / n
    c, s = np.cos(theta), np.sin(theta)
    x = (0.74 + 0.15 * s) * np.sign(c) * np.abs(c) ** 0.72 + lean * (1 - s * s)
    y = 0.98 * np.sign(s) * np.abs(s) ** 0.72
    return np.stack([x * scale, 0.98 + y * scale, np.full(n, z)], axis=1)


def _sparkle(x: float, y: float, z: float, size: float, out: float) -> mk.Mesh:
    base = [(x - size, y, z), (x, y - size, z), (x + size, y, z), (x, y + size, z)]
    return mk.loft([base], [], end_cap=mk.ICE, end_pole=(x, y, z + out))


def yeti_footprint(rng: np.random.Generator) -> mk.Mesh:
    n, half = 14, 0.30
    lean = 0.03 + 0.02 * float(rng.random())
    sole = mk.loft(
        [
            _sole(n, 0.86, -half, lean),
            _sole(n, 1.00, -half + 0.10, lean),
            _sole(n, 1.00, half - 0.10, lean),
            _sole(n, 0.90, half, lean),
            _sole(n, 0.72, half, lean),
            _sole(n, 0.62, half - 0.11, lean),
        ],
        [mk.SNOW, mk.SNOW, mk.SNOW, mk.SNOW, mk.ICE],
        start_cap=mk.SNOW,
        end_cap=mk.ICE,
    )
    pieces = [sole]
    # Four round toes in an arc; the big toe is on the +X side.
    toes = [(-0.68, 1.90, 0.25), (-0.24, 2.17, 0.27), (0.24, 2.20, 0.29), (0.70, 1.96, 0.33)]
    for x, y, r in toes:
        rings = [(0.80, -half), (1.00, -0.02), (0.74, half)]
        toe = mk.loft(
            [mk.ring(8, r * k, r * k, z, phase=math.pi / 8) for k, z in rings],
            [mk.SNOW, mk.SNOW],
            start_cap=mk.SNOW,
            end_cap=mk.ICE,
            end_pole=(0.0, half - 0.10, 0.0),
        )
        # mk.ring lies in the XZ plane at height y; turn it so the disc faces +Z.
        toe = toe.transformed(mk.rot_x(90.0), (x, y, 0.0))
        pieces.append(toe)
    slab = mk.merge(pieces)
    # Snow lighter towards the top; the print deep blue in the middle, lighter at its edge.
    is_floor = slab.vertices[:, 2] < half - 0.05
    front = slab.vertices[:, 2] > 0
    slab.tone = np.where(front & is_floor, 0.15, np.nan)
    pieces = [slab]
    # Sparkle points: small raised diamonds, three on the front rim and four on the back.
    rim = _sole(n, 0.81, half - 0.012, lean)
    spots = [(rim[i, 0], rim[i, 1], 1) for i in (1, 5, 10)]
    spots += [(-0.30, 1.35, -1), (0.28, 0.75, -1), (-0.15, 0.40, -1), (0.25, 1.50, -1)]
    for x, y, side in spots:
        size = 0.055 if side > 0 else 0.085
        sparkle = _sparkle(x, y, half - 0.012, size, 0.035).with_tone(1.0).with_light(0.72)
        if side < 0:
            sparkle = sparkle.transformed(np.diag([-1.0, 1.0, -1.0]))
        pieces.append(sparkle)
    return mk.merge(pieces)


BUILDERS = {
    "ChocolateBar": chocolate_bar,
    "Edelweiss": edelweiss,
    "RockCrystal": rock_crystal,
    "GoldenCowbell": golden_cowbell,
    "YetiFootprint": yeti_footprint,
}


def build(part: str) -> mk.Mesh:
    seed, size, _ = TEMPLATES[part]
    mesh = BUILDERS[part](np.random.default_rng(seed))
    return mk.fit(mesh, size)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="output folder (git-ignored, e.g. build/kit-finds)")
    parser.add_argument("--parts", default=str(HERE / "parts.json"))
    args = parser.parse_args()
    out = Path(args.out)
    (out / "glb").mkdir(parents=True, exist_ok=True)

    png = mk.palette_png_bytes()
    (out / mk.PALETTE_FILE).write_bytes(png)
    templates = []
    for part, (seed, size, role) in TEMPLATES.items():
        name = f"{part}_1"
        mesh = build(part)
        positions, normals, uvs, indices = mk.bake(mesh)
        data = mk.write_glb(out / "glb" / f"{name}.glb", name, positions, normals, uvs, indices, png)
        lo, hi = positions.min(axis=0).astype(float), positions.max(axis=0).astype(float)
        templates.append(
            {
                "template": name,
                "part": part,
                "role": role,
                "variant": 1,
                "seed": seed,
                "mesh": f"glb/{name}.glb",
                "glbSha256": hashlib.sha256(data).hexdigest(),
                "triangles": int(len(indices)),
                "budget": BUDGET,
                "size": list(size),
                "meshSize": [round(float(x), 4) for x in hi - lo],
                "meshCentre": [round(float(x), 4) for x in (lo + hi) / 2],
                "scaleMin": None,
                "scaleMax": None,
                "tags": [],
                "attributes": {},
            }
        )
        print(f"{name:<16} seed {seed}  {len(indices):>3} triangles  size {[round(float(x), 3) for x in hi - lo]}")
    parts = {
        "kit": "finds",
        "issue": ISSUE,
        "units": "1 unit = 1 stud, Y up, front +Z, origin at the bottom centre",
        "largestDimension": LARGEST,
        "texture": {
            "file": mk.PALETTE_FILE,
            "size": [mk.TEX_W, mk.TEX_H],
            "sha256": hashlib.sha256(png).hexdigest(),
            "bands": mk.MATERIAL_NAMES,
        },
        "templates": templates,
        "notBuilt": NOT_BUILT,
    }
    Path(args.parts).write_text(json.dumps(parts, indent=2) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
