"""The AlpineHut of set zone03 (issue #145): the decoration of zone 3, one variant.

Used by generate.py. Built in studs, front +Z, 20 high to the ridge. The roof (with its snow)
covers about 28 x 22 studs, the walls stand on 22.5 x 17.5 (issue: "footprint about 28 x 22").

What the hut shows (Spielraum, shape details only):
- a ground floor of stone with the door and a stone step on the front (+Z);
- an upper floor of dark squared logs whose ends cross at the corners;
- a boarded gable with a balcony, a glass door and a small attic window;
- windows with red shutters and a white cross, snow on the sills of the ground floor;
- a wide gable roof (ridge along Z) under thick snow with a wavy lip, purlin ends under the
  gable, stones on the roof, a short stone chimney with a snow cap below the ridge;
- snow drifts at the walls.

build_alpine_hut returns (mesh, meta): meta["boxes"] are the invisible colliding boxes
(name, lo, hi), meta["door"] the door on the front and meta["chimneyTop"] the chimney's top, in
the same stud coordinates as the mesh. meta["groups"] lists the triangles per detail group.
"""

from __future__ import annotations

import math

import meshkit as mk
import shapes as sh
from meshkit import RED, ROCK, SNOW, TRUNK, WOOD

HALF_W, HALF_D = 11.0, 8.5  # the log walls: 22 wide (x), 17 deep (z)
STONE_OUT = 0.25  # the stone floor stands out this far under the logs
STONE_TOP = 6.4
EAVE_X, EAVE_Y, RIDGE_Y = 12.7, 8.5, 17.75  # underside of the roof at the eave and at the ridge
ROOF_Z = 10.6
ROOF_WOOD, ROOF_SNOW = 0.6, 1.2
SLOPE = (RIDGE_Y - EAVE_Y) / EAVE_X
LOG = 0.8  # thickness of the wall logs
BALCONY = (8.0, 2.3)  # half width and depth


def roof_under(x: float) -> float:
    return RIDGE_Y - abs(x) * SLOPE


def roof_top(x: float) -> float:
    return roof_under(x) + (ROOF_WOOD + ROOF_SNOW) * math.hypot(1.0, SLOPE)


class Groups:
    """The shapes of the hut by detail group, so parts.json can say what costs triangles."""

    def __init__(self):
        self.mesh = mk.Mesh()
        self.counts: dict[str, int] = {}

    def add(self, group: str, mesh: mk.Mesh):
        self.mesh = self.mesh.add(mesh)
        self.counts[group] = self.counts.get(group, 0) + mesh.triangle_count


def on_wall(mesh: mk.Mesh, along: float, y: float, face: str, out: float) -> mk.Mesh:
    """Puts a shape built facing +Z with its back at z = 0 on one of the four walls."""
    if face == "front":
        return mesh.transformed(offset=(along, y, out))
    if face == "back":
        return mesh.transformed(mk.rot_y(180), offset=(along, y, -out))
    if face == "right":
        return mesh.transformed(mk.rot_y(90), offset=(out, y, along))
    return mesh.transformed(mk.rot_y(-90), offset=(-out, y, along))


def window(rng, width, height, *, sill: bool) -> mk.Mesh:
    """A window facing +Z around the origin: dark pane, white cross, two red shutters swung
    open a little, and (on the ground floor) a sill with snow."""
    w, h = width / 2, height / 2
    mesh = sh.box((-w, -h, 0.0), (w, h, 0.14), ROCK)
    mesh = mesh.add(sh.box((-0.08, -h, 0.14), (0.08, h, 0.21), SNOW))
    mesh = mesh.add(sh.box((-w, -0.08, 0.14), (w, 0.08, 0.21), SNOW))
    for side in (-1, 1):
        lo, hi = (0.0, -h - 0.12, 0.0), (side * 1.04 * w, h + 0.12, 0.2)
        shutter = sh.box((min(lo[0], hi[0]), lo[1], lo[2]), (max(lo[0], hi[0]), hi[1], hi[2]), RED)
        swing = -side * (8.0 + 14.0 * rng.random())
        mesh = mesh.add(shutter.transformed(mk.rot_y(swing), offset=(side * w, 0.0, 0.0)))
    if sill:
        mesh = mesh.add(sh.box((-w - 0.3, -h - 0.3, 0.0), (w + 0.3, -h, 0.55), TRUNK))
        snow = sh.snow_cap(rng, width + 0.5, 0.62, 0.26 + 0.1 * rng.random(), segments=6)
        mesh = mesh.add(snow.transformed(offset=(0.0, -h - 0.03, 0.27)))
    return mesh


def build_alpine_hut(rng):
    g = Groups()
    stone_w, stone_d = HALF_W + STONE_OUT, HALF_D + STONE_OUT
    upper = roof_under(HALF_W)  # top of the log floor at the side walls = foot of the gable

    # Ground floor: stone, on a slightly wider plinth, with a few stones standing out.
    g.add("stone floor", sh.box((-stone_w, 0.0, -stone_d), (stone_w, STONE_TOP, stone_d), ROCK))
    g.add("stone floor", sh.box((-stone_w - 0.3, 0.0, -stone_d - 0.3), (stone_w + 0.3, 0.7, stone_d + 0.3), ROCK))
    for sx, sz in ((-1, 1), (1, 1), (1, -1), (-1, -1)):
        # Corner stones, long side in turn along the front and along the side.
        for i in range(3):
            along_x = (i % 2 == 0) == (sx * sz > 0)
            lx, lz = (2.0, 1.1) if along_x else (1.1, 2.0)
            lx, lz = lx + 0.4 * rng.random(), lz + 0.4 * rng.random()
            y0 = 0.9 + i * 1.85
            xs = sorted((sx * (stone_w - lx), sx * (stone_w + 0.18)))
            zs = sorted((sz * (stone_d - lz), sz * (stone_d + 0.18)))
            g.add("stone floor", sh.box((xs[0], y0, zs[0]), (xs[1], y0 + 1.3, zs[1]), ROCK))
    spots = ((-3.1, 1.7, "front"), (3.2, 4.4, "front"), (-9.3, 5.0, "front"), (0.5, 2.1, "back"), (-8.8, 4.6, "back"))
    spots += ((8.6, 1.8, "back"), (0.6, 4.7, "right"), (-1.0, 1.9, "right"), (6.4, 2.0, "left"), (-0.8, 4.6, "left"))
    for along, y, face in spots:
        w, h = 1.3 + 0.6 * rng.random(), 0.8 + 0.3 * rng.random()
        stone = sh.box((-w / 2, -h / 2, -0.3), (w / 2, h / 2, 0.16), ROCK)
        g.add("stone floor", on_wall(stone, along, y, face, stone_w if face in ("right", "left") else stone_d))

    # Upper floor: squared logs, their ends crossing at the corners in turn.
    layer = (upper - STONE_TOP) / 3
    for i in range(3):
        y0, y1 = STONE_TOP + i * layer, STONE_TOP + (i + 1) * layer
        ex = 0.7 if i % 2 == 0 else 0.0
        ez = 0.7 - ex
        for s in (-1, 1):
            jx, jz = 0.12 * rng.random(), 0.12 * rng.random()
            z = s * (HALF_D - LOG / 2)
            g.add("log walls", sh.box((-HALF_W - ex - jx, y0, z - LOG / 2), (HALF_W + ex + jx, y1, z + LOG / 2), TRUNK))
            x = s * (HALF_W - LOG / 2)
            g.add("log walls", sh.box((x - LOG / 2, y0, -HALF_D - ez - jz), (x + LOG / 2, y1, HALF_D + ez + jz), TRUNK))

    # Gables: boarded triangles up to the ridge, front and back.
    gable = [(-HALF_W, upper), (HALF_W, upper), (0.0, RIDGE_Y)]
    g.add("gables", sh.prism(gable, HALF_D - LOG, HALF_D, WOOD))
    g.add("gables", sh.prism(gable, -HALF_D, -HALF_D + LOG, WOOD))

    # Roof: wooden slabs, thick snow, purlins whose ends show under the gable.
    timber, cover, crest = sh.gable_roof(rng, EAVE_X, EAVE_Y, RIDGE_Y, -ROOF_Z, ROOF_Z, wood=ROOF_WOOD, snow=ROOF_SNOW, rings=9, lip=0.45)
    g.add("roof timber", timber)
    g.add("roof snow", cover)
    for x in (0.0, -6.5, 6.5, -HALF_W, HALF_W):
        top = roof_under(x) - (0.1 if x == 0.0 else 0.0)
        g.add("roof timber", sh.box((x - 0.45, top - 0.9, -ROOF_Z - 0.2), (x + 0.45, top, ROOF_Z + 0.2), TRUNK))
    # Stones weigh the roof down, as on alpine huts; they show through the snow.
    for x, z in ((7.2, 4.5), (-8.3, 5.6), (6.0, -5.5), (-9.0, -6.4)):
        stone = sh.blob(rng, (1.9 + 0.4 * rng.random(), 1.2, 1.6 + 0.4 * rng.random()), ROCK, noise_amp=0.12)
        g.add("roof stones", stone.transformed(mk.rot_y(rng.random() * 360.0), offset=(x, roof_top(x) + 0.05, z)))

    # Chimney: short and of stone, on the back half of the left slope, below the ridge.
    cx, cz, half = -5.0, -2.0, 1.1
    chimney_top = 18.55
    g.add("chimney", sh.box((cx - half, roof_under(cx - half), cz - half), (cx + half, chimney_top, cz + half), ROCK))
    g.add("chimney", sh.box((cx - half - 0.3, chimney_top, cz - half - 0.3), (cx + half + 0.3, chimney_top + 0.35, cz + half + 0.3), ROCK))
    g.add("chimney", sh.snow_cap(rng, 2.6, 2.6, 0.5).transformed(offset=(cx, chimney_top + 0.33, cz)))
    chimney_top += 0.83

    # Front (+Z): door with a stone step, windows on both floors, balcony under the gable.
    front = stone_d
    door_lo, door_hi = (-2.0, 0.0, front), (2.0, 6.0, front + 0.3)
    g.add("door", sh.box(door_lo, door_hi, TRUNK))
    g.add("door", sh.box((-1.55, 0.0, front + 0.3), (1.55, 5.5, front + 0.44), WOOD))
    g.add("door", sh.box((0.9, 2.6, front + 0.44), (1.2, 3.0, front + 0.62), ROCK))
    g.add("door", sh.box((-3.0, 0.0, front), (3.0, 0.35, front + 2.0), ROCK))
    low, high = 3.6, STONE_TOP + (upper - STONE_TOP) / 2
    for x in (-6.4, 6.4):
        g.add("windows", on_wall(window(rng, 2.4, 2.4, sill=True), x, low, "front", stone_d))
    for x in (-4.6, 4.6):
        g.add("windows", on_wall(window(rng, 2.4, 2.0, sill=False), x, high, "front", HALF_D))
    for x in (-4.2, 4.2):
        g.add("windows", on_wall(window(rng, 1.8, 1.9, sill=False), x, upper + 2.1, "front", HALF_D))
    for z, face in ((-4.5, "right"), (3.5, "left"), (-4.5, "left")):
        g.add("windows", on_wall(window(rng, 2.4, 2.4, sill=True), z, low, face, stone_w))
    for z, face in ((3.0, "right"), (-0.5, "left")):
        g.add("windows", on_wall(window(rng, 2.4, 2.0, sill=False), z, high, face, HALF_W))
    for x in (-5.0, 5.0):
        g.add("windows", on_wall(window(rng, 2.4, 2.4, sill=True), x, low, "back", stone_d))
    g.add("windows", on_wall(window(rng, 2.0, 2.0, sill=False), 0.0, upper + 2.4, "back", HALF_D))
    attic = [(0.0, 15.2), (0.7, 15.9), (0.0, 16.6), (-0.7, 15.9)]
    g.add("windows", sh.prism(attic, HALF_D, HALF_D + 0.15, ROCK))

    bw, bd = BALCONY
    floor, rail_z = upper, HALF_D + bd - 0.1
    g.add("balcony", sh.box((-bw, floor, HALF_D), (bw, floor + 0.3, HALF_D + bd), TRUNK))
    for x in (-7.0, -2.4, 2.4, 7.0):
        g.add("balcony", sh.box((x - 0.3, floor - 0.5, HALF_D), (x + 0.3, floor, HALF_D + bd + 0.1), TRUNK))
    for x in (-7.6, 7.6):
        g.add("balcony", sh.beam((x, floor - 2.4, HALF_D), (x, floor - 0.3, HALF_D + bd - 0.3), 0.45, 0.45, TRUNK))
    boards = 7
    for i in range(boards):
        x = -bw + 0.85 + i * (2 * bw - 1.7) / (boards - 1)
        g.add("balcony", sh.box((x - 0.85, floor + 0.3, rail_z - 0.12), (x + 0.85, floor + 1.75, rail_z + 0.12), TRUNK))
    for x in (-bw, bw):
        g.add("balcony", sh.box((x - 0.12, floor + 0.3, HALF_D + 0.2), (x + 0.12, floor + 1.75, rail_z), TRUNK))
    g.add("balcony", sh.box((-bw - 0.2, floor + 1.75, rail_z - 0.25), (bw + 0.2, floor + 2.0, rail_z + 0.25), TRUNK))
    g.add("balcony", sh.snow_cap(rng, 2 * bw - 1.0, 0.7, 0.3).transformed(offset=(0.0, floor + 1.97, rail_z)))
    g.add("balcony", sh.box((-1.6, floor + 0.3, HALF_D), (1.6, floor + 4.4, HALF_D + 0.2), TRUNK))
    g.add("balcony", sh.box((-1.25, floor + 0.3, HALF_D + 0.2), (1.25, floor + 4.1, HALF_D + 0.3), ROCK))
    g.add("balcony", sh.box((-0.08, floor + 0.3, HALF_D + 0.3), (0.08, floor + 4.1, HALF_D + 0.36), SNOW))
    g.add("balcony", sh.box((-1.25, floor + 2.3, HALF_D + 0.3), (1.25, floor + 2.46, HALF_D + 0.36), SNOW))

    # Snow drifts at the walls, inside the outline of the roof.
    for x, z, rx, rz, h in ((-HALF_W - 0.6, HALF_D - 2.5, 1.8, 3.0, 1.7), (3.0, -HALF_D - 0.5, 4.2, 1.8, 1.4), (HALF_W - 1.6, HALF_D + 1.0, 2.6, 1.4, 1.2)):
        drift = sh.snow_mound(rng, rx, rz, h, 10, noise_amp=0.07)
        g.add("drifts", drift.transformed(offset=(x, 0.0, z)))

    boxes = [
        ("Foot", (-stone_w, 0.0, -stone_d), (stone_w, upper, stone_d)),
        ("Roof", (-HALF_W / 2, upper, -HALF_D), (HALF_W / 2, crest, HALF_D)),
    ]
    meta = {"boxes": boxes, "door": (door_lo, door_hi), "chimneyTop": chimney_top, "groups": dict(g.counts)}
    return g.mesh, meta
