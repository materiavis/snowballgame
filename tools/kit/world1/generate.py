"""Generator of the world1 kit: zone 1 (issue #142, F14) and the stations (issue #144).

    python tools/kit/world1/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png (zone 1 parts),
<out>/world1_stations_palette.png (stations) and tools/kit/world1/parts.json.
Every template comes from the fixed seed in PARTS or stations.STATIONS: running it twice gives
identical files. Sizes, budgets, roles, tags and scale ranges are the ones of the issues; only the
shape details (Spielraum) are chosen here.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

import numpy as np

import meshkit as mk
import stationkit as sk
import stations as st
from meshkit import FIR, RED, ROCK, SNOW, TRUNK, WOOD

HERE = Path(__file__).resolve().parent
KIT = "world1"
ZONE = 1
CHARACTER = 5.00  # C, issue #142 (F14)
D_ZONE = 4.00  # D(1), concept 7.3
# Round shapes: a box as wide as the mesh would stick out at the corners (an invisible wall),
# so the contact boxes of firs, rocks, pebbles and cones cover this share of the mesh width.
ROUND_BOX_SHARE = 0.85

# Signpost (issue #142): post from 0 to 2.50, signs between 2.50 and 4.00, one sign size.
SIGN_ZONE = (2.50, 4.00)
SIGN_LENGTH, SIGN_HEIGHT, SIGN_DEPTH = 1.70, 0.40, 0.20
POST_RADIUS = 0.20


# ---------------------------------------------------------------------------
# Shapes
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


def build_fir(rng, *, segments, tiers, base_radius, trunk_radius, trunk_height, top_share, overlap):
    height = 1.0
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
    return _lumpy(rng, profile, bands, segments, r, h, noise_amp, squash, waves_on=(5, 6))


def build_stone(rng, *, segments, width, height, snow_from, noise_amp, squash):
    """A small stone for the pebble cluster: fewer rings, snow cap without a lip."""
    h, r = height, width / 2
    profile = [
        (0.0, 0.0),
        (0.80 * r, 0.0),
        (1.00 * r, 0.30 * h),
        (0.80 * r, snow_from * h),
        (0.42 * r, 0.90 * h),
        (0.0, h),
    ]
    bands = [ROCK, ROCK, ROCK, SNOW, SNOW]
    return _lumpy(rng, profile, bands, segments, r, h, noise_amp, squash, waves_on=(3,))


def _lumpy(rng, profile, bands, segments, r, h, noise_amp, squash, waves_on):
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
        waves={i: wave for i in waves_on},
        radial=radial,
    )
    # Uneven top: lift and tilt the upper part a little, the flat foot stays on the ground.
    tilt = rng.normal(scale=0.06, size=2)
    lift = mk.Noise(rng, 3, 1.5 / max(r, 1e-6), 0.05 * h)
    share = np.clip(mesh.vertices[:, 1] / h, 0, 1) ** 1.5
    mesh.vertices[:, 1] += share * (lift(mesh.vertices) + tilt[0] * mesh.vertices[:, 0] + tilt[1] * mesh.vertices[:, 2])
    return mesh


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta); meta may name boxes and signs in builder units.
# ---------------------------------------------------------------------------


def build_taennchen(rng):
    # Squat and wide (look reference): about as wide as high.
    return build_fir(
        rng,
        segments=11,
        tiers=int(rng.integers(2, 4)),
        base_radius=0.50 + 0.08 * rng.random(),
        trunk_radius=0.09,
        trunk_height=0.10,
        top_share=0.55,
        overlap=1.55,
    ), {}


def build_large_fir(rng):
    return build_fir(
        rng,
        segments=16,
        tiers=int(rng.integers(4, 6)),
        base_radius=0.29 + 0.04 * rng.random(),
        trunk_radius=0.055,
        trunk_height=0.09,
        top_share=0.38,
        overlap=1.6,
    ), {}


def build_small_rock(rng):
    return build_rock(
        rng,
        segments=18,
        width=1.30 + 0.20 * rng.random(),  # bellied: wider than high
        height=1.0,
        snow_from=0.64 + 0.06 * rng.random(),
        noise_amp=0.09,
        squash=0.80 + 0.12 * rng.random(),
    ), {}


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
        side = build_rock(rng, segments=12, width=0.55 + 0.1 * rng.random(), height=0.38, snow_from=0.62, noise_amp=0.08, squash=0.85)
        angle = rng.random() * 2 * math.pi
        mesh = mesh.add(side.transformed(offset=(0.55 * math.cos(angle), 0.0, 0.42 * math.sin(angle))))
    return mesh, {}


def build_pebble(rng):
    """A little cluster of three snow-capped stones; the middle one sets the height."""
    mesh = build_stone(rng, segments=7, width=1.1 + 0.15 * rng.random(), height=1.0, snow_from=0.6, noise_amp=0.08, squash=0.85)
    angle = rng.random() * 2 * math.pi
    for k in range(2):
        a = angle + k * (2.2 + 0.6 * rng.random())
        h = 0.45 + 0.2 * rng.random()
        stone = build_stone(rng, segments=7, width=0.55 + 0.25 * h, height=h, snow_from=0.62, noise_amp=0.08, squash=0.9)
        mesh = mesh.add(stone.transformed(offset=(0.62 * math.cos(a), 0.0, 0.5 * math.sin(a))))
    return mesh, {}


# Pine cone profile along its axis (stem end to tip): radius steps out and in, so each ring
# reads as a row of scales. Outward bands are the lit scale tips, inward bands the dark gaps.
CONE_PROFILE = [
    (0.0, 0.0),
    (0.12, 0.02),
    (0.22, 0.10),
    (0.17, 0.14),
    (0.25, 0.24),
    (0.19, 0.29),
    (0.24, 0.40),
    (0.17, 0.45),
    (0.20, 0.56),
    (0.13, 0.61),
    (0.14, 0.72),
    (0.08, 0.78),
    (0.09, 0.86),  # blunt tip, no thin spike
    (0.0, 0.91),
]


def build_pine_cone(rng):
    """A pine cone lying in the snow, with snow on the scales that face up."""
    bands = []
    for i in range(len(CONE_PROFILE) - 1):
        outward = CONE_PROFILE[i + 1][0] > CONE_PROFILE[i][0]
        bands.append(WOOD if outward else TRUNK)
    stretch = 0.92 + 0.16 * rng.random()
    profile = [(r * (0.9 + 0.2 * rng.random()) if 0 < i < len(CONE_PROFILE) - 1 else r, y * stretch) for i, (r, y) in enumerate(CONE_PROFILE)]
    cone = mk.lathe(profile, bands, 8, phase=rng.random() * math.pi)
    # Lay it down along X, one end a little higher, turned a little around Y.
    lift = 6.0 + 6.0 * rng.random()
    yaw = (rng.random() - 0.5) * 30.0
    cone = cone.transformed(mk.rot_y(yaw) @ mk.rot_z(-90.0 + lift))
    v = cone.vertices[cone.faces]
    normal = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    normal /= np.linalg.norm(normal, axis=1, keepdims=True) + 1e-12
    centre_y = v[:, :, 1].mean(axis=1)
    lo, hi = cone.vertices[:, 1].min(), cone.vertices[:, 1].max()
    snowy = (normal[:, 1] > 0.55) & (centre_y > lo + 0.55 * (hi - lo))
    cone.materials = np.where(snowy, SNOW, cone.materials)
    return cone, {}


def sign_board(direction):
    """One sign (always the same size): a thick rounded board, red arrow tip, snow strip. Faces +Z."""
    length, board_h, depth = SIGN_LENGTH, SIGN_HEIGHT, SIGN_DEPTH
    board = mk.lathe(
        [
            (0.0, depth / 2),
            (0.85, depth / 2),
            (1.0, depth / 2 - depth * 0.3),
            (1.0, -depth / 2 + depth * 0.3),
            (0.85, -depth / 2),
            (0.0, -depth / 2),
        ],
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
        [
            (0.0, depth * 0.42),
            (0.85, depth * 0.42),
            (1.0, depth * 0.30),
            (1.0, -depth * 0.30),
            (0.85, -depth * 0.42),
            (0.0, -depth * 0.42),
        ],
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
    """Built in studs: post 0..2.50 below the signs, signs inside 2.50..4.00, cap at 4.00."""
    top = SIGN_ZONE[1]
    cap = top - 0.22
    post = mk.lathe(
        [
            (0.0, 0.0),
            (POST_RADIUS, 0.0),
            (POST_RADIUS * 0.95, cap),
            (POST_RADIUS * 1.35, cap + 0.04),
            (POST_RADIUS * 1.2, cap + 0.15),
            (0.0, top),
        ],
        [WOOD, WOOD, SNOW, SNOW, SNOW],
        8,
        phase=math.pi / 8,
    )
    count = 1 + int(rng.integers(0, 2))
    first = 1 if rng.random() < 0.5 else -1
    # Sign centres: inside the sign zone with room for the snow strip and the tilt.
    heights = [3.50] if count == 1 else [3.52, 2.88]
    mesh, signs = post, []
    for b in range(count):
        direction = first if b == 0 else (-first if rng.random() < 0.7 else first)
        tilt = (rng.random() - 0.5) * 6.0
        board = sign_board(direction).transformed(
            mk.rot_z(tilt),
            offset=(direction * (SIGN_LENGTH / 2 - 0.05), heights[b], POST_RADIUS + SIGN_DEPTH / 2 - 0.04),
        )
        signs.append((board.vertices.min(axis=0), board.vertices.max(axis=0)))
        mesh = mesh.add(board)
    lo = np.min([s[0] for s in signs], axis=0)
    hi = np.max([s[1] for s in signs], axis=0)
    boxes = [
        ("Foot", np.array([-POST_RADIUS, 0.0, -POST_RADIUS]), np.array([POST_RADIUS, top, POST_RADIUS])),
        ("Signs", lo, hi),
    ]
    return mesh, {"boxes": boxes, "signs": signs, "post": (0.0, SIGN_ZONE[0])}


# ---------------------------------------------------------------------------
# Templates (issue #142)
# ---------------------------------------------------------------------------

FIXED, KNOCK = "fixed", "knock-over"

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("Taennchen", "obstacle, fixed (small fir, stepped cone with snow caps)", FIXED, 4.00, 400, (1.0, 1.3), build_taennchen, [14201, 14202]),
    ("LargeFir", "obstacle, fixed (tall stepped fir)", FIXED, 7.69, 1200, (1.0, 1.3), build_large_fir, [14231, 14232]),
    ("SmallRock", "obstacle, fixed (round boulder with snow cap)", FIXED, 2.00, 400, (1.0, 1.3), build_small_rock, [14211, 14212]),
    ("RockBlock", "obstacle, fixed (big round rock)", FIXED, 5.76, 1200, (1.0, 1.3), build_rock_block, [14241, 14245]),
    ("Signpost", "obstacle, fixed (wooden signpost, no real names or logos)", FIXED, 4.00, 400, None, build_signpost, [14223, 14224]),
    ("Pebble", "knock-over obstacle (small stones, a little cluster with snow)", KNOCK, 0.93, 200, None, build_pebble, [14251, 14252]),
    ("PineCone", "knock-over obstacle (pine cone lying in the snow)", KNOCK, 0.50, 200, None, build_pine_cone, [14261, 14262]),
]


def template_name(part: str, kind: str, variant: int) -> str:
    # Knock-over parts exist in one size per zone (plan 4.1): <Part>_Z01_<Variant>.
    return f"{part}_Z{ZONE:02d}_{variant}" if kind == KNOCK else f"{part}_{variant}"


def r4(value: float) -> float:
    return float(round(float(value), 4))


def box_entry(name, lo, hi, primary, share=1.0, attributes=None):
    lo, hi = np.asarray(lo, dtype=np.float64), np.asarray(hi, dtype=np.float64)
    centre, size = (lo + hi) / 2, hi - lo
    size = np.array([size[0] * share, size[1], size[2] * share])
    return {
        "name": name,
        "primaryPart": primary,
        "size": [r4(size[0]), r4(size[1]), r4(size[2])],
        "position": [r4(centre[0]), r4(centre[1]), r4(centre[2])],
        "tags": ["Obstacle"],
        "attributes": attributes or {},
    }


def band_box(points, name, y0, y1, primary, share=ROUND_BOX_SHARE, attributes=None):
    band = points[(points[:, 1] >= y0 - 1e-6) & (points[:, 1] <= y1 + 1e-6)]
    lo, hi = band.min(axis=0), band.max(axis=0)
    lo[1], hi[1] = y0, y1
    return box_entry(name, lo, hi, primary, share, attributes)


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes with the Obstacle tag. The first is the foot (PrimaryPart)."""
    points = mesh.vertices
    if kind == KNOCK:
        return [band_box(points, "Foot", 0.0, height, True, attributes={"KnockOverSize": height})]
    if "boxes" in meta:
        boxes = []
        for i, (name, lo, hi) in enumerate(meta["boxes"]):
            lo, hi = mapping([lo])[0], mapping([hi])[0]
            lo[1], hi[1] = max(0.0, lo[1]), min(height, hi[1])
            boxes.append(box_entry(name, lo, hi, i == 0))
        return boxes
    if part == "LargeFir":
        return [
            band_box(points, "Foot", 0.0, 0.42 * height, True),
            band_box(points, "Middle", 0.42 * height, 0.72 * height, False),
            band_box(points, "Top", 0.72 * height, height, False),
        ]
    # Firs: every tier is its own shell, take all points. RockBlock: the tallest shell is the
    # main rock; a low second shell is the side boulder and gets its own box.
    shells = _shells(mesh) if part == "RockBlock" else [np.arange(len(points))]
    main = max(shells, key=lambda s: points[s][:, 1].max())
    main_points = points[main]
    split = 0.45 if part == "Taennchen" else 0.55
    boxes = [
        band_box(main_points, "Foot", 0.0, split * height, True),
        band_box(main_points, "Top", split * height, height, False),
    ]
    if part == "RockBlock":
        for shell in shells:
            side = points[shell]
            if side[:, 1].max() < 0.6 * height:  # the side boulder of a RockBlock
                boxes.append(band_box(side, "Side", 0.0, side[:, 1].max(), False))
    return boxes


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


def build_all(out: Path):
    (out / "glb").mkdir(parents=True, exist_ok=True)
    png = mk.palette_png_bytes()
    (out / "world1_palette.png").write_bytes(png)
    templates = []
    for part, role, kind, height, budget, scale, builder, seeds in PARTS:
        for variant, seed in enumerate(seeds, start=1):
            rng = np.random.default_rng(seed)
            raw, meta = builder(rng)
            mesh, mapping = mk.normalise(raw, height)
            # Colour variation from the seed: each variant uses its own stretch of the gradients.
            low = 0.08 * rng.random()
            gradient = (low, 1.0 - 0.08 * rng.random())
            positions, normals, uvs, indices = mk.bake(mesh, gradient)
            name = template_name(part, kind, variant)
            data = mk.write_glb(out / "glb" / f"{name}.glb", name, positions, normals, uvs, indices, png)
            lo, hi = positions.min(axis=0), positions.max(axis=0)
            entry = {
                "template": name,
                "part": part,
                "role": role,
                "kind": kind,
                "zone": ZONE,
                "variant": variant,
                "seed": seed,
                "mesh": f"glb/{name}.glb",
                "glbSha256": hashlib.sha256(data).hexdigest(),
                "triangles": int(len(indices)),
                "budget": budget,
                "height": height,
                "meshSize": [r4(hi[0] - lo[0]), r4(hi[1] - lo[1]), r4(hi[2] - lo[2])],
                "meshCentre": [r4((hi[0] + lo[0]) / 2), r4((hi[1] + lo[1]) / 2), r4((hi[2] + lo[2]) / 2)],
                "scaleMin": scale[0] if scale else None,
                "scaleMax": scale[1] if scale else None,
                "boxes": contact_boxes(part, kind, height, mesh, meta, mapping),
            }
            if "signs" in meta:
                signs = []
                for slo, shi in meta["signs"]:
                    slo, shi = mapping([slo])[0], mapping([shi])[0]
                    signs.append({"bottom": r4(slo[1]), "top": r4(shi[1])})
                entry["post"] = {"from": meta["post"][0], "to": meta["post"][1]}
                entry["sign"] = {"length": SIGN_LENGTH, "height": SIGN_HEIGHT, "depth": SIGN_DEPTH}
                entry["signs"] = signs
            templates.append(entry)
    station_png = sk.palette_png_bytes()
    (out / STATION_TEXTURE).write_bytes(station_png)
    templates += build_stations(out, station_png)
    return png, station_png, templates


STATION_TEXTURE = "world1_stations_palette.png"


def station_box(name, lo, hi, tags, options, primary, mapping):
    lo, hi = mapping([lo])[0], mapping([hi])[0]
    centre, size = (lo + hi) / 2, hi - lo
    entry = {
        "name": name,
        "primaryPart": primary,
        "size": [r4(size[0]), r4(size[1]), r4(size[2])],
        "position": [r4(centre[0]), r4(centre[1]), r4(centre[2])],
        "tags": list(tags),
        "attributes": {},
    }
    entry.update(options)
    return entry


def build_stations(out: Path, png: bytes):
    """Templates of issue #144: one variant each, no scale range, tags on the Model or on
    invisible parts and attachments, never on the mesh."""
    templates = []
    for part, role, size, budget, model_tags, builder, seed, transparency in st.STATIONS:
        name = f"{part}_1"
        entry = {
            "template": name,
            "part": part,
            "role": role,
            "kind": "station" if builder else "marker",
            "issue": 144,
            "zone": None,
            "variant": 1,
            "seed": seed,
            "mesh": None,
            "texture": None,
            "glbSha256": None,
            "triangles": 0,
            "budget": budget,
            "size": list(size),
            "height": size[1],
            "meshSize": None,
            "meshCentre": None,
            "meshTransparency": transparency,
            "scaleMin": None,
            "scaleMax": None,
            "modelTags": list(model_tags),
            "streamingMode": "Atomic" if model_tags else None,
        }
        if builder is None:
            meta = st.marker_meta()

            def mapping(points):
                return np.asarray(points, dtype=np.float64)

        else:
            rng = np.random.default_rng(seed)
            raw, meta = builder(rng)
            # The bulbs of the string of lights come last: they glow in the texture (core value
            # per vertex) instead of being shaded like the rest.
            bulbs, bulb_core = meta["lights"].mesh()
            core = np.concatenate([np.full(len(raw.vertices), np.nan), bulb_core])
            mesh, mapping = sk.fit(raw.add(bulbs), size)
            low = 0.08 * rng.random()
            gradient = (low, 1.0 - 0.08 * rng.random())
            positions, normals, uvs, indices = sk.bake(mesh, core, gradient)
            data = mk.write_glb(out / "glb" / f"{name}.glb", name, positions, normals, uvs, indices, png, "world1_stations_palette")
            lo, hi = positions.min(axis=0), positions.max(axis=0)
            entry.update(
                {
                    "mesh": f"glb/{name}.glb",
                    "texture": STATION_TEXTURE,
                    "glbSha256": hashlib.sha256(data).hexdigest(),
                    "triangles": int(len(indices)),
                    "meshSize": [r4(hi[0] - lo[0]), r4(hi[1] - lo[1]), r4(hi[2] - lo[2])],
                    "meshCentre": [r4((hi[0] + lo[0]) / 2), r4((hi[1] + lo[1]) / 2), r4((hi[2] + lo[2]) / 2)],
                }
            )
            groups = dict(meta["groups"])
            groups["bulbs"] = bulbs.triangle_count
            entry["bulbs"] = meta["lights"].count
            entry["triangleGroups"] = groups
        boxes = [station_box(n, lo, hi, tags, options, i == 0, mapping) for i, (n, lo, hi, tags, options) in enumerate(meta["boxes"])]
        by_name = {b["name"]: b for b in boxes}
        attachments = []
        for a_name, box_name, point, tags in meta["attachments"]:
            world = mapping([point])[0]
            local = world - np.array(by_name[box_name]["position"])
            attachments.append(
                {
                    "name": a_name,
                    "box": box_name,
                    "position": [r4(local[0]), r4(local[1]), r4(local[2])],
                    "worldPosition": [r4(world[0]), r4(world[1]), r4(world[2])],
                    "tags": list(tags),
                }
            )
        entry["boxes"] = boxes
        entry["attachments"] = attachments
        templates.append(entry)
    return templates


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder for .glb and the palette (outside the repo)")
    parser.add_argument("--parts", default=str(HERE / "parts.json"), help="where to write parts.json")
    args = parser.parse_args()
    out = Path(args.out).resolve()
    repo = HERE.parent.parent.parent
    if repo in out.parents or out == repo:
        raise SystemExit("--out must be outside the repository: binary files go to Materiavis Files")
    png, station_png, templates = build_all(out)
    parts = {
        "kit": KIT,
        "issues": [142, 144],
        "units": "1 unit = 1 stud, Y up, front +Z, origin at the bottom centre",
        "zone": ZONE,
        "character": CHARACTER,
        "ballMaxD": D_ZONE,
        "texture": {
            "file": "world1_palette.png",
            "size": [mk.TEX_W, mk.TEX_H],
            "sha256": hashlib.sha256(png).hexdigest(),
            "bands": mk.MATERIAL_NAMES,
        },
        "stationTexture": {
            "file": STATION_TEXTURE,
            "size": [sk.TEX_W, sk.TEX_H],
            "sha256": hashlib.sha256(station_png).hexdigest(),
            "bands": sk.MATERIAL_NAMES,
        },
        "templates": templates,
    }
    text = json.dumps(parts, indent=2, ensure_ascii=True) + "\n"
    with open(args.parts, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    for entry in templates:
        print(
            f"{entry['template']:<18} seed {entry['seed']}  {entry['triangles']:>4} / {entry['budget']} tris"
            f"  size {entry['meshSize']}  boxes {len(entry['boxes'])}"
            + (f"  signs {entry['signs']}" if "signs" in entry else "")
        )
    print(f"wrote {len(templates)} meshes to {out}")


if __name__ == "__main__":
    main()
