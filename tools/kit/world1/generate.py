"""Generator of the world1 kit, zone 1 (issue #142).

    python tools/kit/world1/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb and <out>/world1_palette.png, and tools/kit/world1/parts.json.
Every template comes from the fixed seed in TEMPLATES: running it twice gives identical files.
Sizes, budgets, tags and scale ranges are the ones of issue #142; nothing here is tuned by eye
except the shape details the issue leaves open (Spielraum).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path

import numpy as np

import meshkit as mk
from meshkit import FIR, RED, ROCK, SNOW, TRUNK, WOOD

HERE = Path(__file__).resolve().parent
KIT = "world1"
ZONE = 1
D_ZONE = 4.00  # D(1), concept 7.3
KNOCK_OVER_SIZE = 0.93  # issue #142: KnockOverShare 0.7 x D(1) / KnockOverSizeRatio 3, provisional
LARGE_HEIGHT = 6.00  # issue #142: 1.5 x D(1)
SMALL = {"budget": 400, "height": KNOCK_OVER_SIZE, "scaleMin": None, "scaleMax": None}
LARGE = {"budget": 1200, "height": LARGE_HEIGHT, "scaleMin": 1.0, "scaleMax": 1.3}
# Round shapes: a box as wide as the mesh would stick out at the corners (an invisible wall),
# so the contact boxes of firs and rocks cover this share of the mesh width.
ROUND_BOX_SHARE = 0.85


# ---------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------


def fir_tier(rng, radius, y0, y1, segments, top, snow_wave, lean=(0.0, 0.0)):
    """One stepped tier: rounded green rim, snow on the upper part with a wavy lip."""
    h = y1 - y0
    profile = [
        (0.0, y0 + 0.10 * h),  # underside, slightly hollow
        (0.78 * radius, y0),
        (radius, y0 + 0.09 * h),  # soft rim
        (0.72 * radius, y0 + 0.40 * h),  # green flank up to the snow
        (0.78 * radius, y0 + 0.45 * h),  # snow lip, sticks out a little
        (0.62 * radius, y0 + 0.58 * h),
    ]
    bands = [FIR, FIR, FIR, SNOW, SNOW]
    if top:
        profile += [(0.30 * radius, y1 - 0.08 * h), (0.0, y1)]  # round top, no spike
        bands += [SNOW, SNOW]
    else:
        profile += [(0.0, y1)]  # hidden inside the next tier
        bands += [SNOW]
    waves = {4: (snow_wave * h, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)}
    waves[3] = (snow_wave * h, waves[4][1], waves[4][2])
    mesh = mk.lathe(profile, bands, segments, phase=rng.random() * math.pi, waves=waves)
    return mesh.transformed(offset=(lean[0], 0.0, lean[1]))


def build_fir(rng, *, height, segments, tiers, base_radius, trunk_radius, trunk_height, top_share, overlap):
    mesh = mk.lathe(
        [(0.0, 0.0), (trunk_radius, 0.0), (trunk_radius * 0.9, trunk_height * 1.4), (0.0, trunk_height * 1.45)],
        [TRUNK, TRUNK, TRUNK],
        max(6, segments // 2),
        phase=rng.random(),
    )
    step = (height - trunk_height) / (tiers - 1 + overlap)
    for i in range(tiers):
        y0 = trunk_height + i * step
        y1 = height if i == tiers - 1 else y0 + overlap * step
        radius = base_radius * (1.0 - (1.0 - top_share) * i / (tiers - 1)) * (0.95 + 0.1 * rng.random())
        lean = rng.normal(scale=0.025 * base_radius, size=2) * (i / max(1, tiers - 1))
        mesh = mesh.add(fir_tier(rng, radius, y0, y1, segments, i == tiers - 1, 0.05, lean))
    return mesh


def build_rock(rng, *, segments, width, height, snow_from, noise_amp, squash):
    """A bellied round rock: widest below the middle, flat foot, snow cap with a wavy lip."""
    h, r = height, width / 2
    profile = [
        (0.0, 0.0),
        (0.78 * r, 0.0),
        (0.96 * r, 0.10 * h),
        (1.00 * r, 0.27 * h),  # belly
        (0.90 * r, 0.46 * h),
        (0.72 * r, snow_from * h),  # rock ends here
        (0.76 * r, (snow_from + 0.035) * h),  # snow lip
        (0.55 * r, 0.87 * h),
        (0.26 * r, 0.975 * h),
        (0.0, h),
    ]
    bands = [ROCK, ROCK, ROCK, ROCK, ROCK, SNOW, SNOW, SNOW, SNOW]
    noise = mk.Noise(rng, 5, 2.2 / max(r, 1e-6), noise_amp)
    lumps = mk.Noise(rng, 4, 1.0 / max(r, 1e-6), noise_amp * 1.8)
    # Two or three broad bulges around the rock, so it reads as a chunk and not a pot.
    bulges = int(rng.integers(2, 4))
    bulge_phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta) * r, ys, np.sin(theta) * r], axis=1)
        return 1.0 + noise(points) + lumps(points) + noise_amp * 1.2 * np.cos(bulges * theta + bulge_phase)

    wave = (0.03 * h, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)
    mesh = mk.lathe(
        profile,
        bands,
        segments,
        phase=rng.random() * math.pi,
        sz=squash,
        waves={5: wave, 6: wave},
        radial=radial,
    )
    # Uneven top: lift and tilt the upper part a little, the flat foot stays on the ground.
    tilt = rng.normal(scale=0.06, size=2)
    lift = mk.Noise(rng, 3, 1.5 / max(r, 1e-6), 0.05 * h)
    share = np.clip(mesh.vertices[:, 1] / h, 0, 1) ** 1.5
    mesh.vertices[:, 1] += share * (lift(mesh.vertices) + tilt[0] * mesh.vertices[:, 0] + tilt[1] * mesh.vertices[:, 2])
    return mesh


def build_small_rock(rng):
    width = 1.30 + 0.20 * rng.random()  # bellied: wider than high
    return build_rock(
        rng,
        segments=18,
        width=width,
        height=1.0,
        snow_from=0.64 + 0.06 * rng.random(),
        noise_amp=0.09,
        squash=0.80 + 0.12 * rng.random(),
    )


def build_rock_block(rng):
    mesh = build_rock(
        rng,
        segments=24,
        width=1.15 + 0.15 * rng.random(),
        height=1.0,
        snow_from=0.66 + 0.06 * rng.random(),
        noise_amp=0.09,
        squash=0.82 + 0.1 * rng.random(),
    )
    if rng.random() < 0.5:
        # A smaller boulder leaning on the foot of the big one.
        side = build_rock(
            rng,
            segments=12,
            width=0.55 + 0.1 * rng.random(),
            height=0.38,
            snow_from=0.62,
            noise_amp=0.08,
            squash=0.85,
        )
        angle = rng.random() * 2 * math.pi
        mesh = mesh.add(side.transformed(offset=(0.55 * math.cos(angle), 0.0, 0.42 * math.sin(angle))))
    return mesh


def build_taennchen(rng):
    # Squat and wide (look reference): about as wide as high.
    return build_fir(
        rng,
        height=1.0,
        segments=11,
        tiers=int(rng.integers(2, 4)),
        base_radius=0.50 + 0.08 * rng.random(),
        trunk_radius=0.09,
        trunk_height=0.10,
        top_share=0.55,
        overlap=1.55,
    )


def build_large_fir(rng):
    return build_fir(
        rng,
        height=1.0,
        segments=16,
        tiers=int(rng.integers(4, 6)),
        base_radius=0.29 + 0.04 * rng.random(),
        trunk_radius=0.055,
        trunk_height=0.09,
        top_share=0.38,
        overlap=1.6,
    )


def sign_board(rng, length, board_h, depth, direction):
    """A thick rounded board with a red arrow tip and a snow strip on top. Faces +Z."""
    board = mk.lathe(
        [(0.0, depth / 2), (0.85, depth / 2), (1.0, depth / 2 - depth * 0.3), (1.0, -depth / 2 + depth * 0.3),
         (0.85, -depth / 2), (0.0, -depth / 2)],
        [WOOD] * 5,
        10,
        phase=math.pi / 10,
        sx=length / 2,
        sz=board_h / 2,
        exponent=0.35,
    )
    # Lathe axis is Y; turn it to Z so the flat faces look to the front (+Z).
    board = board.transformed(mk.rot_x(90))
    tip_r = board_h * 0.62
    tip = mk.lathe(
        [(0.0, depth * 0.42), (0.85, depth * 0.42), (1.0, depth * 0.30), (1.0, -depth * 0.30), (0.85, -depth * 0.42),
         (0.0, -depth * 0.42)],
        [RED] * 5,
        3,
        sx=tip_r,
        sz=tip_r,
    ).transformed(mk.rot_x(90), offset=(length / 2 - tip_r * 0.15, 0.0, 0.0))
    snow = mk.lathe(
        [(0.0, -0.5), (1.0, -0.35), (1.0, 0.1), (0.0, 0.5)],
        [SNOW] * 3,
        10,
        phase=math.pi / 10,
        sx=length * 0.46,
        sz=depth * 0.62,
        exponent=0.45,
    )
    snow = snow.transformed(np.diag([1.0, board_h * 0.36, 1.0]), offset=(-length * 0.04, board_h / 2 + board_h * 0.06, 0))
    mesh = board.add(tip).add(snow)
    if direction < 0:
        mesh = mesh.transformed(mk.rot_y(180))
    return mesh


def build_signpost(rng):
    height = 1.0
    post_r = 0.075
    post_top = 0.90
    post = mk.lathe(
        [(0.0, 0.0), (post_r, 0.0), (post_r * 0.95, post_top), (post_r * 1.35, post_top + 0.015),
         (post_r * 1.2, post_top + 0.06), (0.0, height)],
        [WOOD, WOOD, SNOW, SNOW, SNOW],
        8,
        phase=math.pi / 8,
    )
    boards = 1 + int(rng.integers(0, 2))
    mesh = post
    first = 1 if rng.random() < 0.5 else -1
    for b in range(boards):
        length = 0.62 + 0.08 * rng.random()
        board_h = 0.17
        depth = 0.10
        direction = first if b == 0 else -first
        y = 0.72 - b * 0.25
        tilt = (rng.random() - 0.5) * 8.0
        board = sign_board(rng, length, board_h, depth, direction)
        board = board.transformed(mk.rot_z(tilt), offset=(direction * (length / 2 - 0.02), y, post_r + depth / 2 - 0.02))
        mesh = mesh.add(board)
    return mesh


# ---------------------------------------------------------------------------
# Templates
# ---------------------------------------------------------------------------

# Fixed seeds: changing one changes that template. Recorded in parts.json.
TEMPLATES = [
    ("Taennchen", "knock-over obstacle (small fir, stepped cone with snow caps)", SMALL, build_taennchen, [14201, 14202]),
    ("SmallRock", "knock-over obstacle (round boulder with snow cap)", SMALL, build_small_rock, [14211, 14212]),
    ("Signpost", "knock-over obstacle (wooden signpost, no real names or logos)", SMALL, build_signpost, [14221, 14228]),
    ("LargeFir", "obstacle, fixed (tall stepped fir)", LARGE, build_large_fir, [14231, 14232]),
    ("RockBlock", "obstacle, fixed (big round rock)", LARGE, build_rock_block, [14241, 14245]),
]


def template_name(part: str, kind: dict, variant: int) -> str:
    # Small parts exist in exactly one size per zone (plan 4.1): <Part>_Z01_<Variant>.
    return f"{part}_Z{ZONE:02d}_{variant}" if kind is SMALL else f"{part}_{variant}"


def r4(value: float) -> float:
    return float(round(float(value), 4))


def contact_boxes(part: str, kind: dict, positions: np.ndarray):
    """Invisible boxes with the Obstacle tag. The first is the foot (PrimaryPart)."""
    height = kind["height"]

    def box(name, y0, y1, share, primary, attributes=None):
        band = positions[(positions[:, 1] >= y0 - 1e-6) & (positions[:, 1] <= y1 + 1e-6)]
        lo, hi = band.min(axis=0), band.max(axis=0)
        centre = (lo + hi) / 2
        size = (hi - lo) * share
        return {
            "name": name,
            "primaryPart": primary,
            "size": [r4(size[0]), r4(y1 - y0), r4(size[2])],
            "position": [r4(centre[0]), r4((y0 + y1) / 2), r4(centre[2])],
            "tags": ["Obstacle"],
            "attributes": attributes or {},
        }

    if kind is SMALL:
        share = 1.0 if part == "Signpost" else ROUND_BOX_SHARE
        return [box("Foot", 0.0, height, share, True, {"KnockOverSize": KNOCK_OVER_SIZE})]
    if part == "LargeFir":
        return [
            box("Foot", 0.0, 0.42 * height, ROUND_BOX_SHARE, True),
            box("Middle", 0.42 * height, 0.72 * height, ROUND_BOX_SHARE, False),
            box("Top", 0.72 * height, height, ROUND_BOX_SHARE, False),
        ]
    # RockBlock: lower and upper part of the main rock; rock_block_boxes adds the side boulder.
    return [
        box("Foot", 0.0, 0.55 * height, ROUND_BOX_SHARE, True),
        box("Top", 0.55 * height, height, ROUND_BOX_SHARE, False),
    ]


def build_all(out: Path):
    (out / "glb").mkdir(parents=True, exist_ok=True)
    png = mk.palette_png_bytes()
    (out / "world1_palette.png").write_bytes(png)
    templates = []
    for part, role, kind, builder, seeds in TEMPLATES:
        for variant, seed in enumerate(seeds, start=1):
            rng = np.random.default_rng(seed)
            raw = builder(rng)
            mesh = mk.normalise(raw, kind["height"])
            # Colour variation from the seed: each variant uses its own stretch of the gradients.
            low = 0.08 * rng.random()
            gradient = (low, 1.0 - 0.08 * rng.random())
            positions, normals, uvs, indices = mk.bake(mesh, gradient)
            name = template_name(part, kind, variant)
            data = mk.write_glb(out / "glb" / f"{name}.glb", name, positions, normals, uvs, indices, png)
            lo, hi = positions.min(axis=0), positions.max(axis=0)
            boxes = contact_boxes(part, kind, positions.astype(np.float64))
            if part == "RockBlock":
                boxes = rock_block_boxes(mesh, kind, boxes)
            entry = {
                "template": name,
                "part": part,
                "role": role,
                "zone": ZONE,
                "variant": variant,
                "seed": seed,
                "mesh": f"glb/{name}.glb",
                "glbSha256": hashlib.sha256(data).hexdigest(),
                "triangles": int(len(indices)),
                "budget": kind["budget"],
                "meshSize": [r4(hi[0] - lo[0]), r4(hi[1] - lo[1]), r4(hi[2] - lo[2])],
                "meshCentre": [r4((hi[0] + lo[0]) / 2), r4((hi[1] + lo[1]) / 2), r4((hi[2] + lo[2]) / 2)],
                "scaleMin": kind["scaleMin"],
                "scaleMax": kind["scaleMax"],
                "boxes": boxes,
            }
            templates.append(entry)
    return png, templates


def rock_block_boxes(mesh: mk.Mesh, kind: dict, boxes):
    """Give the side boulder of a RockBlock its own box (the main boxes stay as computed)."""
    vertices = mesh.vertices
    # The side boulder is a separate shell: find it by connectivity from the generator order.
    shells = _shells(mesh)
    if len(shells) < 2:
        return boxes
    main_shell = max(shells, key=lambda s: vertices[s][:, 1].max())
    main_points = vertices[main_shell]
    height = kind["height"]
    rebuilt = []
    for spec, (y0, y1) in zip(boxes, [(0.0, 0.55 * height), (0.55 * height, height)]):
        band = main_points[(main_points[:, 1] >= y0 - 1e-6) & (main_points[:, 1] <= y1 + 1e-6)]
        lo, hi = band.min(axis=0), band.max(axis=0)
        centre, size = (lo + hi) / 2, (hi - lo) * ROUND_BOX_SHARE
        rebuilt.append(
            dict(spec, size=[r4(size[0]), r4(y1 - y0), r4(size[2])], position=[r4(centre[0]), r4((y0 + y1) / 2), r4(centre[2])])
        )
    for shell in shells:
        if shell is main_shell:
            continue
        points = vertices[shell]
        lo, hi = points.min(axis=0), points.max(axis=0)
        centre, size = (lo + hi) / 2, (hi - lo) * ROUND_BOX_SHARE
        rebuilt.append(
            {
                "name": "Side",
                "primaryPart": False,
                "size": [r4(size[0]), r4(hi[1]), r4(size[2])],
                "position": [r4(centre[0]), r4(hi[1] / 2), r4(centre[2])],
                "tags": ["Obstacle"],
                "attributes": {},
            }
        )
    return rebuilt


def _shells(mesh: mk.Mesh):
    parent = list(range(len(mesh.vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for a, b, c in mesh.faces:
        for x, y in ((a, b), (b, c)):
            rx, ry = find(int(x)), find(int(y))
            if rx != ry:
                parent[max(rx, ry)] = min(rx, ry)
    groups = {}
    for v in range(len(mesh.vertices)):
        groups.setdefault(find(v), []).append(v)
    return [np.array(groups[k]) for k in sorted(groups)]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder for .glb and the palette (outside the repo)")
    parser.add_argument("--parts", default=str(HERE / "parts.json"), help="where to write parts.json")
    args = parser.parse_args()
    out = Path(args.out).resolve()
    repo = HERE.parent.parent.parent
    if repo in out.parents or out == repo:
        raise SystemExit("--out must be outside the repository: binary files go to Materiavis Files")
    png, templates = build_all(out)
    parts = {
        "kit": KIT,
        "issue": 142,
        "units": "1 unit = 1 stud, Y up, front +Z, origin at the bottom centre",
        "zone": ZONE,
        "ballMaxD": D_ZONE,
        "knockOverSize": KNOCK_OVER_SIZE,
        "largeHeight": LARGE_HEIGHT,
        "texture": {
            "file": "world1_palette.png",
            "size": [mk.TEX_W, mk.TEX_H],
            "sha256": hashlib.sha256(png).hexdigest(),
            "bands": mk.MATERIAL_NAMES,
        },
        "templates": templates,
    }
    text = json.dumps(parts, indent=2, ensure_ascii=True) + "\n"
    with open(args.parts, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    for entry in templates:
        print(f"{entry['template']:<20} seed {entry['seed']}  {entry['triangles']:>4} / {entry['budget']} tris  size {entry['meshSize']}")
    print(f"wrote {len(templates)} meshes to {out}")


if __name__ == "__main__":
    os.environ.setdefault("PYTHONHASHSEED", "0")
    main()
