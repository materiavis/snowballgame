"""Generator of set zone09 of the world1 kit: the obstacles of zone 9, Gletscher (issue #154).

    python tools/kit/world1/zone09/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_palette.png and tools/kit/world1/zone09/parts.json.
Every template comes from the fixed seed in PARTS: running it twice gives identical files. Sizes,
budgets, roles, tags and scale ranges are the ones of the issue (starting values of plan F17 / D2:
measured against the character C = 5 studs, the Look review sets the final ones). Only the shape
details (Spielraum) are chosen here. The shared code of the kit is in ../shared.

Ice: the shared palette has no ice colour (snow, fir, trunk, rock, wood, red). Ice is drawn in the
snow band, whose shaded side is the cool blue of the look reference, and told apart from snow by
its shape: ice is faceted (flat-shaded, sharp edges), snow is smooth and round.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import meshkit as mk  # noqa: E402
import setkit as kit  # noqa: E402
from meshkit import RED, ROCK, SNOW, WOOD  # noqa: E402
from setkit import FIXED, KNOCK  # noqa: E402

SET = "zone09"
ZONE = 9
D_ZONE = 11.52  # D(9); the issue's gallery sizes are 40 % and 100 % of it
ICE = SNOW  # see the module docstring: ice is the snow band with a faceted shape
# Round shapes: a box as wide as the mesh would stick out at the corners (an invisible wall),
# so the contact boxes of round parts cover this share of the mesh width.
ROUND_BOX_SHARE = 0.85

# RouteFlag, built in studs: a thin pole with one small flag at the top, no text.
FLAG_TOP = 3.50
POLE_RADIUS = 0.11
CLOTH_THICKNESS = 0.05


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def facet(mesh: mk.Mesh) -> mk.Mesh:
    """Gives every triangle its own corners, so the baked light is flat per face: cut ice."""
    vertices = mesh.vertices[mesh.faces].reshape(-1, 3)
    faces = np.arange(len(vertices)).reshape(-1, 3)
    return mk.Mesh(vertices, faces, mesh.materials.copy())


def on_ground(mesh: mk.Mesh) -> mk.Mesh:
    """Cuts everything below the ground flat: a block sunk a little stands on y = 0."""
    mesh.vertices[:, 1] = np.maximum(mesh.vertices[:, 1], 0.0)
    return mesh


def lean(mesh: mk.Mesh, dx: float, dz: float) -> mk.Mesh:
    """Shears a shape so its top leans by dx, dz per stud of height (a leaning tower)."""
    vertices = mesh.vertices.copy()
    vertices[:, 0] += vertices[:, 1] * dx
    vertices[:, 2] += vertices[:, 1] * dz
    return mk.Mesh(vertices, mesh.faces.copy(), mesh.materials.copy())


def noisy(rng, amplitude, terms=4, frequency=2.2, bulges=None):
    """A radial function for mk.lathe: seeded noise plus a few large bulges around the axis."""
    noise = mk.Noise(rng, terms, frequency, amplitude)
    count = int(rng.integers(2, 4)) if bulges is None else bulges
    phase = rng.random() * 2 * math.pi

    def radial(theta, ys):
        points = np.stack([np.cos(theta), ys, np.sin(theta)], axis=1)
        return 1.0 + noise(points) + amplitude * 0.8 * np.cos(count * theta + phase)

    return radial


def blob(rng, size, material, *, segments=8, cap=None, exponent=1.0, noise_amp=0.10) -> mk.Mesh:
    """A lumpy round chunk around the origin, `size` = (x, y, z). `cap` colours the top (snow)."""
    profile = [(0.0, -0.5), (0.76, -0.32), (1.0, 0.0), (0.72, 0.34), (0.0, 0.5)]
    bands = [material] * 4
    if cap is not None:
        profile = [(0.0, -0.5), (0.78, -0.32), (1.0, -0.02), (0.84, 0.16), (0.60, 0.36), (0.0, 0.5)]
        bands = [material, material, material, cap, cap]
    radial = noisy(rng, noise_amp, frequency=2.4)
    mesh = mk.lathe(profile, bands, segments, phase=rng.random() * math.pi, exponent=exponent, radial=radial)
    return mesh.transformed(np.diag([size[0] / 2, size[1], size[2] / 2]))


def ice_chunk(rng, size, segments=6) -> mk.Mesh:
    """A broken piece of ice: an angular faceted block around the origin, `size` = (x, y, z)."""
    profile = [(0.0, -0.5), (0.86, -0.40), (1.0, 0.05), (0.70, 0.42), (0.0, 0.5)]
    radial = noisy(rng, 0.16, terms=3, frequency=2.0)
    mesh = mk.lathe(profile, [ICE] * 4, segments, phase=rng.random() * math.pi, exponent=0.8, radial=radial)
    turn = mk.rot_x((rng.random() - 0.5) * 30.0) @ mk.rot_z((rng.random() - 0.5) * 30.0)
    return facet(mesh.transformed(turn @ np.diag([size[0] / 2, size[1], size[2] / 2])))


def snow_mound(rng, radius_x, radius_z, height, segments, noise_amp=0.10) -> mk.Mesh:
    """A low smooth snow drift standing on the ground around the origin."""
    profile = [(0.0, 0.0), (1.0, 0.0), (0.80, 0.55), (0.42, 0.92), (0.0, 1.0)]
    radial = noisy(rng, noise_amp, frequency=2.0, bulges=int(rng.integers(2, 5)))
    mesh = mk.lathe(profile, [SNOW] * 4, segments, phase=rng.random() * math.pi, radial=radial)
    return mesh.transformed(np.diag([radius_x, height, radius_z]))


def cloth(x0, length, top, heights, sway, droop, material, columns=5) -> mk.Mesh:
    """A flag: a thin closed strip in the XY plane (facing +Z) from x0 to x0 + length.

    heights(u) is the cloth height at u = 0..1 along it, sway(u) its offset along Z (the wave),
    droop the drop of the far end. The edge at u = 0 is held by the pole.
    """
    t = CLOTH_THICKNESS / 2
    vertices = []
    for i in range(columns + 1):
        u = i / columns
        x = x0 + u * length
        y_top = top - droop * u * u
        y_bottom = y_top - heights(u)
        z = sway(u)
        # FT, FB, BT, BB: front (+Z) top and bottom, back top and bottom.
        vertices += [(x, y_top, z + t), (x, y_bottom, z + t), (x, y_top, z - t), (x, y_bottom, z - t)]
    faces = []
    for i in range(columns):
        ft, fb, bt, bb = 4 * i, 4 * i + 1, 4 * i + 2, 4 * i + 3
        nft, nfb, nbt, nbb = ft + 4, fb + 4, bt + 4, bb + 4
        faces += [(fb, nfb, nft), (fb, nft, ft)]  # front, +Z
        faces += [(bb, nbt, nbb), (bb, bt, nbt)]  # back, -Z
        faces += [(ft, nft, nbt), (ft, nbt, bt)]  # top edge
        faces += [(fb, nbb, nfb), (fb, bb, nbb)]  # bottom edge
    last = 4 * columns
    faces += [(0, 2, 3), (0, 3, 1)]  # the held edge
    faces += [(last, last + 3, last + 2), (last, last + 1, last + 3)]  # the free edge
    mesh = mk.Mesh(np.array(vertices), np.array(faces), np.full(len(faces), material))
    return mk.orient_outward(mesh)


# ---------------------------------------------------------------------------
# Parts. Each builder returns (mesh, meta); meta may name the solid points the boxes follow.
# ---------------------------------------------------------------------------


def build_route_flag(rng):
    """Built in studs: a glacier route marker. A thin wooden pole stuck in a small drift with
    one red flag at the top (a rectangle or a pennant by the seed), blowing a little. No text."""
    pennant = rng.random() < 0.5
    pole_top = FLAG_TOP - 0.02
    pole = mk.lathe(
        [(0.0, -0.2), (POLE_RADIUS, -0.2), (POLE_RADIUS * 0.85, pole_top - 0.06), (POLE_RADIUS * 0.55, pole_top), (0.0, pole_top + 0.02)],
        [WOOD, WOOD, WOOD, WOOD],
        6,
        phase=math.pi / 6,
    )
    length = 0.90 + 0.15 * rng.random() if not pennant else 1.10 + 0.15 * rng.random()
    full = 0.62 + 0.08 * rng.random()
    waves, wave_phase, amplitude = 1.0 + 0.5 * rng.random(), rng.random() * 2 * math.pi, 0.08 + 0.04 * rng.random()

    def heights(u):
        return full * (1.0 - 0.9 * u) if pennant else full * (1.0 - 0.08 * u)

    def sway(u):
        return amplitude * u * math.sin(2 * math.pi * waves * u + wave_phase)

    flag = cloth(POLE_RADIUS * 0.5, length, FLAG_TOP - 0.06, heights, sway, 0.10 + 0.08 * rng.random(), RED)
    solid = pole.add(flag)
    # The pole stands not quite upright; the flag blows to the right (+X) and faces the front.
    tilt = mk.rot_z((rng.random() - 0.5) * 6.0) @ mk.rot_x((rng.random() - 0.5) * 5.0)
    solid = on_ground(solid.transformed(tilt))
    drift = snow_mound(rng, 0.46 + 0.10 * rng.random(), 0.42 + 0.08 * rng.random(), 0.22, 8, noise_amp=0.08)
    return solid.add(drift), {"solid": solid.vertices.copy(), "flag": "pennant" if pennant else "rectangle"}


def build_ice_cone(rng):
    """A small cone of glacier ice: faceted, a little crooked, with one or two smaller cones
    beside it and a smooth snow drift around the foot."""
    sides = 7
    profile = [(0.0, 0.0), (1.0, 0.0), (0.86, 0.22), (0.62, 0.52), (0.36, 0.80), (0.10, 0.98), (0.0, 1.0)]
    profile = [(r * 0.80, y * 2.50) for r, y in profile]
    cone = mk.lathe(profile, [ICE] * 6, sides, phase=rng.random() * math.pi, radial=noisy(rng, 0.14, terms=3))
    solid = facet(lean(cone, (rng.random() - 0.5) * 0.16, (rng.random() - 0.5) * 0.12))
    for k in range(1 + int(rng.integers(0, 2))):
        angle = rng.random() * 2 * math.pi + k * math.pi
        h = 0.9 + 0.5 * rng.random()
        small = mk.lathe(
            [(0.0, 0.0), (0.42, 0.0), (0.30, 0.40 * h), (0.12, 0.85 * h), (0.0, h)],
            [ICE] * 4,
            5,
            phase=rng.random() * math.pi,
            radial=noisy(rng, 0.12, terms=3),
        )
        out = np.array([math.cos(angle), 0.0, math.sin(angle)])
        small = small.transformed(mk.rot_x(out[2] * 14.0) @ mk.rot_z(-out[0] * 14.0), offset=out * (0.78 + 0.10 * rng.random()) + np.array([0.0, -0.05, 0.0]))
        solid = solid.add(facet(on_ground(small)))
    drift = snow_mound(rng, 1.05 + 0.12 * rng.random(), 0.98 + 0.12 * rng.random(), 0.30, 10, noise_amp=0.08)
    return solid.add(drift), {"solid": solid.vertices.copy()}


def build_ice_lump(rng):
    """A rounded lump of glacier ice, faceted, half sunk in a drift, with two small chips."""
    w = 1.9 + 0.3 * rng.random()
    lump = blob(rng, (w, 1.55, w * (0.78 + 0.12 * rng.random())), ICE, segments=9, exponent=0.85, noise_amp=0.12)
    lump = facet(on_ground(lump.transformed(mk.rot_y(rng.random() * 360.0) @ mk.rot_z((rng.random() - 0.5) * 16.0), offset=(0.0, 0.66, 0.0))))
    solid = lump
    for k in range(2):
        angle = rng.random() * 2 * math.pi
        s = 0.40 + 0.18 * rng.random()
        chip = ice_chunk(rng, (s, s * 0.7, s * 0.85), segments=5)
        reach = w * 0.55 + 0.25
        solid = solid.add(on_ground(chip.transformed(offset=(reach * math.cos(angle), 0.18 * s, reach * math.sin(angle) * 0.8))))
    drift = snow_mound(rng, w * 0.62, w * 0.55, 0.42, 10, noise_amp=0.08)
    return solid.add(drift), {"solid": lump.vertices.copy()}


def serac_tower(rng, height, sx, sz, segments, steps):
    """The faceted ice body of a serac: stacked blocks that step inward, a thin snow ledge on
    every step, a jagged broken top. Returns the body and the radius share of its top."""
    profile = [(0.0, 0.0), (1.05, 0.0)]
    bands = [ICE]
    r = 1.05
    for k in range(steps):
        y1 = height * (k + 1) / steps
        top_r = r - 0.06 - 0.06 * rng.random()
        profile.append((top_r, y1 - 0.05 * height / steps))
        bands.append(ICE)
        if k < steps - 1:
            r = top_r - 0.05 - 0.05 * rng.random()
            profile.append((r, y1 + 0.02 * height / steps))  # the ledge: a thin step of snow
            bands.append(SNOW)
    profile.append((0.0, height + 0.02))
    bands.append(ICE)
    jag = (0.06 * height, int(rng.integers(3, 5)), rng.random() * 2 * math.pi)
    body = mk.lathe(
        profile,
        bands,
        segments,
        phase=rng.random() * math.pi,
        sx=sx,
        sz=sz,
        exponent=0.75,
        radial=noisy(rng, 0.10, terms=4, frequency=1.6),
        waves={len(profile) - 2: jag},
    )
    return facet(body), profile[-2][0]


def snow_cap(rng, radius, sx, sz, thickness, segments=12) -> mk.Mesh:
    """Smooth snow on top of a tower, with a lip hanging over the edge, around y = 0."""
    lip = (0.12 * thickness, int(rng.integers(3, 6)), rng.random() * 2 * math.pi)
    cap = mk.lathe(
        [(0.0, -0.45 * thickness), (radius * 1.02, -0.30 * thickness), (radius * 1.10, 0.0), (radius * 0.80, 0.55 * thickness), (radius * 0.35, 0.92 * thickness), (0.0, thickness)],
        [SNOW] * 5,
        segments,
        phase=rng.random() * math.pi,
        sx=sx,
        sz=sz,
        exponent=0.85,
        radial=noisy(rng, 0.08, terms=3),
        waves={1: lip},
    )
    return cap


def build_serac(rng):
    """Built in studs: a serac, a tall tower of glacier ice. Faceted blocks stepping inward with
    snow on the steps, leaning a little, a smooth snow cap with an overhanging lip, broken ice
    blocks and a drift at the foot. One seed may have a second, lower tower grown onto it."""
    body_h = 13.4
    sx, sz = 3.1 + 0.4 * rng.random(), 2.5 + 0.3 * rng.random()
    dx, dz = (rng.random() - 0.5) * 0.10, (rng.random() - 0.5) * 0.06
    body, top_share = serac_tower(rng, body_h, sx, sz, 13, 4)
    solid = lean(body, dx, dz)
    cap = snow_cap(rng, top_share, sx, sz, 1.6)
    solid = solid.add(cap.transformed(offset=(body_h * dx, body_h + 0.05, body_h * dz)))
    if rng.random() < 0.5:
        side = 1.0 if rng.random() < 0.5 else -1.0
        twin_h = body_h * (0.55 + 0.12 * rng.random())
        tsx, tsz = sx * 0.55, sz * 0.60
        twin, twin_top = serac_tower(rng, twin_h, tsx, tsz, 8, 3)
        twin = lean(twin, side * 0.08, dz)
        twin = twin.add(snow_cap(rng, twin_top, tsx, tsz, 0.9, segments=9).transformed(offset=(twin_h * side * 0.08, twin_h + 0.05, twin_h * dz)))
        solid = solid.add(twin.transformed(offset=(side * sx * 0.95, 0.0, (rng.random() - 0.5) * sz * 0.5)))
    mesh = solid
    # Broken blocks that fell off the tower, in front and at the sides.
    for k in range(3):
        angle = rng.random() * math.pi * 0.6 + 0.2 * math.pi + (k - 1) * 0.75 * math.pi
        s = 1.4 + 0.9 * rng.random()
        block = ice_chunk(rng, (s, s * 0.75, s * 0.85))
        reach = np.array([math.cos(angle) * (sx + 0.4 * s), 0.0, math.sin(angle) * (sz + 0.4 * s)])
        mesh = mesh.add(on_ground(block.transformed(offset=reach + np.array([0.0, 0.25 * s, 0.0]))))
    drift = snow_mound(rng, sx * 1.30, sz * 1.35, 1.0 + 0.3 * rng.random(), 16, noise_amp=0.07)
    return mesh.add(drift), {"solid": solid.vertices.copy()}


def build_glacier_table(rng):
    """Built in studs: a glacier table. A big flat rock slab with snow on it, tilted a little,
    standing on a faceted ice pedestal that the sun melted out of the glacier; a melt drift and
    two stones at the foot."""
    ped_h = 5.0 + 0.3 * rng.random()
    pedestal = mk.lathe(
        [(0.0, 0.0), (1.95, 0.0), (1.55, 0.10 * ped_h), (1.12, 0.36 * ped_h), (0.98, 0.62 * ped_h), (1.12, 0.86 * ped_h), (1.42, ped_h), (0.0, ped_h + 0.05)],
        [ICE] * 7,
        8,
        phase=rng.random() * math.pi,
        sx=1.0,
        sz=0.86,
        radial=noisy(rng, 0.12, terms=4, frequency=1.8),
    )
    pedestal = facet(lean(pedestal, (rng.random() - 0.5) * 0.06, (rng.random() - 0.5) * 0.05))
    top = pedestal.vertices[pedestal.vertices[:, 1] > ped_h - 0.1].mean(axis=0)
    slab_w, slab_d, slab_t = 6.4 + 0.8 * rng.random(), 4.9 + 0.6 * rng.random(), 1.75 + 0.25 * rng.random()
    tilt = mk.rot_y(rng.random() * 360.0) @ mk.rot_z((rng.random() - 0.5) * 14.0) @ mk.rot_x((rng.random() - 0.5) * 10.0)
    # The slab shows its rock flanks from the game camera; snow only on the top face.
    slab = mk.lathe(
        [(0.0, -0.5), (0.80, -0.42), (0.97, -0.15), (1.0, 0.12), (0.90, 0.32), (0.70, 0.42), (0.0, 0.5)],
        [ROCK, ROCK, ROCK, ROCK, SNOW, SNOW],
        12,
        phase=rng.random() * math.pi,
        exponent=0.6,
        radial=noisy(rng, 0.08, frequency=2.4),
    ).transformed(np.diag([slab_w / 2, slab_t, slab_d / 2]))
    centre = np.array([top[0], ped_h + 0.40 * slab_t, top[2]])
    slab = slab.transformed(tilt, offset=centre)
    cushion = snow_mound(rng, slab_w * 0.34, slab_d * 0.32, 0.40, 12, noise_amp=0.08)
    slab = slab.add(cushion.transformed(tilt, offset=centre + tilt @ np.array([0.0, 0.32 * slab_t, 0.0])))
    mesh = pedestal.add(slab)
    drift = snow_mound(rng, 2.7 + 0.3 * rng.random(), 2.4 + 0.3 * rng.random(), 0.65, 12, noise_amp=0.08)
    mesh = mesh.add(drift)
    for k in range(2):
        angle = rng.random() * 2 * math.pi
        s = 0.55 + 0.30 * rng.random()
        stone = blob(rng, (s, s * 0.7, s * 0.85), ROCK, segments=6, cap=SNOW)
        mesh = mesh.add(on_ground(stone.transformed(offset=(2.4 * math.cos(angle), 0.25 * s, 2.1 * math.sin(angle)))))
    return mesh, {"pedestal": pedestal.vertices.copy(), "slab": slab.vertices.copy()}


# ---------------------------------------------------------------------------
# Templates (issue #154, section Parts)
# ---------------------------------------------------------------------------

# part, role, kind, height, budget, scale range, builder, fixed seeds (recorded in parts.json)
PARTS = [
    ("RouteFlag", "knock-over obstacle (route marker flag on a short pole, no text)", KNOCK, 3.50, 400, None, build_route_flag, [15401, 15403]),
    ("IceCone", "knock-over obstacle (small ice cone)", KNOCK, 2.50, 400, None, build_ice_cone, [15411, 15412]),
    ("IceLump", "knock-over obstacle (rounded ice lump)", KNOCK, 1.50, 400, None, build_ice_lump, [15421, 15422]),
    ("Serac", "obstacle, fixed (serac, tall ice tower)", FIXED, 15.00, 1200, (1.0, 1.3), build_serac, [15431, 15434]),
    ("GlacierTable", "obstacle, fixed (glacier table, a rock on an ice pedestal)", FIXED, 8.00, 1200, (1.0, 1.3), build_glacier_table, [15441, 15442]),
]


def contact_boxes(part, kind, height, mesh: mk.Mesh, meta, mapping):
    """Invisible boxes with the Obstacle tag. The first is the foot (PrimaryPart). Boxes follow the
    solid part of the mesh, never the low snow drift around it (that would be an invisible wall)."""
    if kind == KNOCK:
        # One box as high as KnockOverSize = the part's real height (issue #154, F14 / D2).
        solid = mapping(meta["solid"])
        solid[:, 1] = np.clip(solid[:, 1], 0.0, height)
        share = 1.0 if part == "RouteFlag" else ROUND_BOX_SHARE
        return [kit.band_box(solid, "Foot", 0.0, height, True, share, attributes={"KnockOverSize": height})]
    if part == "GlacierTable":
        pedestal, slab = mapping(meta["pedestal"]), mapping(meta["slab"])
        slab[:, 1] = np.clip(slab[:, 1], 0.0, height)
        under = float(slab[:, 1].min())
        return [
            kit.band_box(pedestal, "Foot", 0.0, 0.40 * under, True, ROUND_BOX_SHARE),
            kit.band_box(pedestal, "Pedestal", 0.40 * under, under, False, ROUND_BOX_SHARE),
            kit.band_box(slab, "Slab", under, height, False, ROUND_BOX_SHARE),
        ]
    solid = mapping(meta["solid"])
    solid[:, 1] = np.clip(solid[:, 1], 0.0, height)
    return [
        kit.band_box(solid, "Foot", 0.0, 0.30 * height, True, ROUND_BOX_SHARE),
        kit.band_box(solid, "Middle", 0.30 * height, 0.65 * height, False, ROUND_BOX_SHARE),
        kit.band_box(solid, "Top", 0.65 * height, height, False, ROUND_BOX_SHARE),
    ]


def part_fields(entry, meta, mapping):
    """parts.json fields only some parts have: the flag shape of the route flag."""
    if "flag" in meta:
        entry["flag"] = meta["flag"]


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    png, templates = kit.build_zone_templates(out, ZONE, PARTS, contact_boxes, part_fields)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [154],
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
