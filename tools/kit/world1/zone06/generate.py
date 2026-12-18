"""Generator of set zone06 of the world1 kit: zone 6, Skipiste (issue #146).

    python tools/kit/world1/zone06/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png and tools/kit/world1/zone06/parts.json.
Every template comes from the fixed seed in PARTS: running it twice gives identical files. Sizes,
budgets, roles, tags and scale ranges are the ones of the issue (starting values of plan F17 / D2:
measured against the character C = 5 studs; the Look review sets the final ones). Only the shape
details (Spielraum) are chosen here. The shared code of the kit is in ../shared; the shapes of
this set are in shapes.py, the three machines in machines.py.

Colours: the shared palette, unchanged (snow, fir, trunk, rock, wood, red). Dark rubber, glass
and lamps are tones: the same bands with a fixed share of the baked light (shapes.py). That is
why this set bakes with its own loop (build_templates) instead of setkit.build_zone_templates:
the loop is the same, but it passes shapes.tone_uv to meshkit.bake.

Front +Z as in every set. The 180 degree turn of Roblox's mesh import is undone by the kit join
(tools/kit/world1/KitSets.luau, plan D4), never here.
"""

from __future__ import annotations

import hashlib
import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import machines as mc  # noqa: E402
import meshkit as mk  # noqa: E402
import setkit as kit  # noqa: E402
import shapes as sh  # noqa: E402
from meshkit import FIR, RED, SNOW  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402
from shapes import RUBBER, STEEL  # noqa: E402

SET = "zone06"
ZONE = 6
D_ZONE = 8.70  # D(6), concept 7.3; the issue's gallery sizes are 40 % and 100 % of it
DECO = "decoration"
# Round shapes: a box as wide as the mesh would stick out at the corners (an invisible wall),
# so the contact box of the snow heap covers this share of its width.
ROUND_BOX_SHARE = 0.85


# ---------------------------------------------------------------------------
# Small parts. Each builder returns (mesh, meta). meta["solid"] are the points the contact box
# goes around (no snow drift), meta["look"] says what tells the seeds apart.
# ---------------------------------------------------------------------------


def build_ski_pole(rng):
    """A slope marker pole, thick so it does not flicker far away: red with two white bands,
    standing a little crooked in a drift. One seed carries a round marker disc on the front
    (+Z, red rim, white field, no number), the other a red gate flag with a white band."""
    disc = rng.random() < 0.5
    r = 0.23
    profile = [(0.0, -0.2), (r * 1.05, -0.2), (r, 0.95), (r, 1.32), (r, 1.69), (r, 2.06), (r, 2.40)]
    bands = [RED, RED, SNOW, RED, SNOW, RED]
    if disc:
        profile += [(r * 1.6, 2.48), (r * 1.65, 2.66), (r * 1.05, 2.84), (0.0, 2.88)]  # a knob
        bands += [RED, RED, SNOW, SNOW]
    else:
        profile += [(r * 1.3, 2.46), (r * 1.15, 2.62), (0.0, 2.70)]
        bands += [SNOW, SNOW, SNOW]
    solid = mk.lathe(profile, bands, 8, phase=math.pi / 8)
    if disc:
        rho, depth, bevel = 0.50 + 0.04 * rng.random(), 0.18, 0.04
        board = mk.lathe(
            [
                (0.0, -depth / 2),
                (0.9 * rho, -depth / 2),
                (rho, -depth / 2 + bevel),
                (rho, depth / 2 - bevel),
                (0.9 * rho, depth / 2),
                (0.62 * rho, depth / 2 + 0.012),
                (0.0, depth / 2 + 0.012),
            ],
            [RED, RED, RED, RED, RED, SNOW],
            10,
        )
        solid = solid.add(board.transformed(mk.rot_x(90), offset=(0.0, 1.87, r + depth / 2 - 0.03)))
    else:
        side = 1.0 if rng.random() < 0.5 else -1.0
        low, high, thick = 1.50, 2.36, 0.14
        stations = [(0.1, 0.0, 0.0), (0.45, 0.07, 0.02), (0.8, -0.05, 0.05), (1.12, 0.05, 0.09), (1.42, -0.02, 0.14)]
        rings = [[(side * x, low + rise, z - thick / 2), (side * x, low + rise, z + thick / 2), (side * x, high, z + thick / 2), (side * x, high, z - thick / 2)] for x, z, rise in stations]
        solid = solid.add(sh.loft(rings, [RED, SNOW, RED, RED]))
    lean = mk.rot_z((2.0 + 4.0 * rng.random()) * (1.0 if rng.random() < 0.5 else -1.0)) @ mk.rot_x((rng.random() - 0.5) * 5.0)
    solid = sh.on_ground(solid.transformed(lean))
    drift = sh.snow_mound(rng, 0.62 + 0.1 * rng.random(), 0.55 + 0.1 * rng.random(), 0.24, 8, noise_amp=0.06)
    look = "round marker disc on the front" if disc else "gate flag to the side"
    return solid.add(drift), {"solid": solid.vertices.copy(), "look": look}


def build_snow_heap(rng):
    """A heap of snow a groomer pushed up: a long lumpy ridge, steeper on the side the blade
    left, a smaller heap against one end, round clods at the foot and broken slabs of packed
    snow on the flanks (their hard edges are what tells the heap from a soft drift)."""
    rx, rz, high = 2.15 + 0.25 * rng.random(), 1.50 + 0.2 * rng.random(), 1.9
    shape = [(0.0, 0.0), (1.0, 0.0), (0.93, 0.22), (0.68, 0.62), (0.34, 0.92), (0.0, 1.0)]
    main = sh.snow_mound(rng, rx, rz, high, 12, noise_amp=0.10, profile=shape)
    push = 1.0 if rng.random() < 0.5 else -1.0
    main.vertices[:, 2] += push * 0.4 * (main.vertices[:, 1] / high) ** 1.2
    end = 1.0 if rng.random() < 0.5 else -1.0
    second = sh.snow_mound(rng, rx * 0.55, rz * 0.72, 1.2 + 0.15 * rng.random(), 9, noise_amp=0.10)
    solid = main.add(second.transformed(offset=(end * rx * 0.66, 0.0, -push * 0.3)))

    def surface(angle, out):
        """A point on the main heap, `out` 0..1 from the crest to the foot."""
        level = float(np.interp(out, [r for r, _ in shape[:0:-1]], [y for _, y in shape[:0:-1]]))
        return np.array([math.cos(angle) * out * rx, level * high, math.sin(angle) * out * rz + push * 0.4 * level**1.2])

    mesh = solid
    start = rng.random() * 2 * math.pi
    for k in range(3):
        angle = start + 2 * math.pi * k / 3 + 0.6 * rng.random()
        s = 0.75 + 0.3 * rng.random()
        clod = sh.blob(rng, (s, s * 0.8, s * 0.9), SNOW, segments=7, exponent=0.75, noise_amp=0.09)
        mesh = mesh.add(sh.on_ground(clod.transformed(mk.rot_y(rng.random() * 360.0), offset=surface(angle, 1.05) + (0.0, 0.3 * s, 0.0))))
    for k in range(7):
        angle = start + 1.0 + 2 * math.pi * k / 7 + 0.5 * rng.random()
        out = 0.35 + 0.45 * rng.random()
        w, d = 0.75 + 0.45 * rng.random(), 0.55 + 0.3 * rng.random()
        slab = sh.box((-w / 2, -0.13, -d / 2), (w / 2, 0.13, d / 2), SNOW)
        turn = mk.rot_y(rng.random() * 360.0) @ mk.rot_z((rng.random() - 0.5) * 60.0) @ mk.rot_x((rng.random() - 0.5) * 50.0)
        mesh = mesh.add(slab.transformed(turn, offset=surface(angle, out) + (0.0, 0.1, 0.0)))
    return sh.on_ground(mesh), {"solid": solid.vertices.copy(), "look": f"steep side to the {'front' if push < 0 else 'back'}, small heap at the {'right' if end > 0 else 'left'} end"}


def ski(colour, stripe):
    """One ski standing on its tail: top sheet to the front (+Z), tip curling to the front."""
    path = [(-0.5, 0.0), (0.6, 0.0), (1.9, 0.0), (3.2, 0.0), (3.9, 0.04), (4.35, 0.2), (4.62, 0.45), (4.75, 0.72)]
    widths = [0.52, 0.54, 0.48, 0.56, 0.60, 0.56, 0.44, 0.26]
    thickness = [0.22, 0.22, 0.24, 0.22, 0.20, 0.18, 0.16, 0.14]
    mesh = sh.plank(path, widths, thickness, [colour, colour, colour, stripe, colour, colour, colour])
    # Binding: toe piece, heel piece and the plate between them.
    mesh = mesh.add(sh.box((-0.21, 1.70, 0.08), (0.21, 1.98, 0.36), STEEL))
    mesh = mesh.add(sh.box((-0.21, 2.32, 0.08), (0.21, 2.66, 0.42), STEEL))
    mesh = mesh.add(sh.box((-0.14, 1.95, 0.08), (0.14, 2.35, 0.2), RUBBER))
    return mesh


def build_skis_in_snow(rng):
    """A pair of skis stuck tails down into a mound of snow, crossed like an X seen from the
    front (+Z), top sheets and bindings to the front. One seed is red, the other green."""
    colour = RED if rng.random() < 0.5 else FIR
    cross_y = 2.45 + 0.2 * rng.random()
    front = 1.0 if rng.random() < 0.5 else -1.0  # which ski stands in front
    solid = mk.Mesh()
    for side in (-1.0, 1.0):
        angle = 15.0 + 4.0 * rng.random()
        lean = mk.rot_z(-side * angle) @ mk.rot_x((rng.random() - 0.5) * 6.0)
        z = 0.0 if side == front else -0.52
        x = -side * cross_y * math.tan(math.radians(angle))
        solid = solid.add(sh.on_ground(ski(colour, SNOW).transformed(lean, offset=(x, 0.0, z))))
    mound = sh.snow_mound(rng, 1.5 + 0.15 * rng.random(), 1.05 + 0.1 * rng.random(), 0.55, 10, noise_amp=0.07)
    look = ("red" if colour == RED else "green") + " skis, the " + ("left" if front < 0 else "right") + " one in front"
    return solid.add(mound.transformed(offset=(0.0, 0.0, -0.2))), {"solid": solid.vertices.copy(), "look": look}


# ---------------------------------------------------------------------------
# Templates (issue #146, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("SkiPole", "knock-over obstacle (slope marker pole)", KNOCK, 2.80, 400, None, build_ski_pole, [14601, 14603]),
    ("SnowHeap", "knock-over obstacle (heap of snow pushed up by a groomer)", KNOCK, 2.00, 400, None, build_snow_heap, [14611, 14612]),
    ("SkisInSnow", "obstacle, fixed (pair of skis stuck crossed in the snow)", FIXED, 4.50, 400, None, build_skis_in_snow, [14621, 14622]),
    ("SnowCannon", "obstacle, fixed (snow cannon on a stand)", FIXED, 10.00, 1200, (1.0, 1.3), mc.build_snow_cannon, [14631, 14633]),
    ("SnowGroomer", "obstacle, fixed (snow groomer vehicle, no real brand)", FIXED, 7.50, 1200, (1.0, 1.3), mc.build_snow_groomer, [14641, 14642]),
    ("LiftMast", "decoration at the zone edge (F7); one colliding box without tag", DECO, 20.00, 1200, None, mc.build_lift_mast, [14651]),
]


def contact_boxes(part, kind, height, meta, mapping):
    """Invisible boxes. The first is the foot (PrimaryPart)."""
    if "boxes" in meta:
        # The machines name their boxes. The lift mast is decoration: its one box collides but
        # carries no tag, so the ball loses no size on it (issue #146, F7).
        boxes = []
        for i, (name, lo, hi) in enumerate(meta["boxes"]):
            lo, hi = mapping([lo])[0], mapping([hi])[0]
            lo[1], hi[1] = max(0.0, lo[1]), min(height, hi[1])
            entry = kit.box_entry(name, lo, hi, i == 0)
            if kind == DECO:
                entry["tags"] = []
            boxes.append(entry)
        return boxes
    solid = mapping(meta["solid"])
    solid[:, 1] = np.clip(solid[:, 1], 0.0, height)
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #146, F14 / D2).
        share = ROUND_BOX_SHARE if part == "SnowHeap" else 1.0
        return [kit.band_box(solid, "Foot", 0.0, height, True, share, attributes={"KnockOverSize": height})]
    # SkisInSnow: one flat box around the two skis, not around the mound.
    return [kit.band_box(solid, "Foot", 0.0, height, True, 1.0)]


def extra_fields(entry, meta, mapping):
    """parts.json fields: what tells the seeds of a part apart, and where a machine's front is."""
    entry["look"] = meta["look"]
    if "mouth" in meta:
        entry["mouth"] = [kit.r4(v) for v in meta["mouth"]]
    for key in ("blade", "cab"):
        if key in meta:
            entry[key] = {"fromZ": kit.r4(mapping([(0.0, 0.0, meta[key][0])])[0][2]), "toZ": kit.r4(mapping([(0.0, 0.0, meta[key][1])])[0][2])}
    if "ladder" in meta:
        low, high, z = meta["ladder"]
        entry["ladder"] = {"from": kit.r4(mapping([(0.0, low, z)])[0][1]), "to": kit.r4(mapping([(0.0, high, z)])[0][1]), "z": kit.r4(mapping([(0.0, low, z)])[0][2])}


def build_templates(out: Path):
    """setkit.build_zone_templates with this set's tones: the same loop and the same order of
    random draws (the builder first, then the two gradient values), baked with shapes.tone_uv."""
    (out / "glb").mkdir(parents=True, exist_ok=True)
    png = mk.palette_png_bytes()
    (out / kit.PALETTE_FILE).write_bytes(png)
    templates = []
    for part, role, kind, height, budget, scale, builder, seeds in PARTS:
        for variant, seed in enumerate(seeds, start=1):
            rng = np.random.default_rng(seed)
            raw, meta = builder(rng)
            mesh, mapping = mk.normalise(raw, height)
            low = 0.08 * rng.random()
            gradient = (low, 1.0 - 0.08 * rng.random())
            positions, normals, uvs, indices = mk.bake(mesh, gradient, uv=sh.tone_uv)
            name = kit.template_name(part, kind, variant, ZONE)
            data = mk.write_glb(out / "glb" / f"{name}.glb", name, positions, normals, uvs, indices, png)
            mesh_size, mesh_centre = kit.mesh_bounds(positions)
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
                "meshSize": mesh_size,
                "meshCentre": mesh_centre,
                "scaleMin": scale[0] if scale else None,
                "scaleMax": scale[1] if scale else None,
                "boxes": contact_boxes(part, kind, height, meta, mapping),
            }
            extra_fields(entry, meta, mapping)
            templates.append(entry)
    return png, templates


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = build_templates(out)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [146],
        "units": kit.UNITS,
        "zone": ZONE,
        "character": kit.CHARACTER,
        "ballMaxD": D_ZONE,
        "texture": kit.texture_entry(kit.PALETTE_FILE, (mk.TEX_W, mk.TEX_H), png, mk.MATERIAL_NAMES),
        "templates": templates,
    }
    kit.write_parts(parts_path, parts, out)


if __name__ == "__main__":
    main()
