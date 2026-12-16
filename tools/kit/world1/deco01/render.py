"""Previews and gallery of set deco01 of the world1 kit (issue #193): the floor only.

    python tools/kit/world1/deco01/render.py --out <same folder as deco01/generate.py --out>

Reads <out>/glb/SquareFloor_1.glb and tools/kit/world1/deco01/parts.json. Writes
<out>/previews/SquareFloor_1.png and <out>/gallery/*.png. The copied Deco templates need no
gallery: they are the zone01 meshes, whose look review passed (PR #160).

Reference sizes of the issue, as plain stand-ins (not assets): the character (5 studs), a ball
of 4 studs and the outline of Scale_1 (16 x 10 x 16). The ground around the floor is the flat
colour of the snow ground blocks of zone 1 (235, 240, 245); Roblox's own lighting is not
simulated. The renderer is ../shared/gallery.py; the perspective camera is here. preview.py
(the floor with the real station meshes on it) uses the helpers of this file.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import gallery  # noqa: E402
import meshkit as mk  # noqa: E402

FLOOR = "SquareFloor_1"
BALL = 4.0
SCALE_SIZE = (16.0, 10.0, 16.0)  # Scale_1 of set stations
GROUND_COLOUR = (235, 240, 245)  # snow ground of zone 1
BALL_COLOUR = (200, 214, 255)
SCALE_COLOUR = (120, 130, 175)
FOV = 70.0  # Roblox's default vertical field of view
PERSPECTIVE_EDGE = 1.5  # studs: longest triangle edge of the floor under the perspective camera
SMOOTH = 8  # the palette is enlarged this many times for the floor (see smooth_palette)


def ground_item(half: float, near_z: float | None = None) -> gallery.Item:
    """Flat snow ground. Drawn with a one-pixel texture, so it is shaded like the floor and its
    colour on the sheet is the ground colour (a flat-coloured item is shaded much darker)."""
    zmax = half if near_z is None else near_z
    vertices = np.array([[-half, -0.01, -half], [half, -0.01, -half], [half, -0.01, zmax], [-half, -0.01, zmax]])
    faces = np.array([[0, 2, 1], [0, 3, 2]])
    shade = 0.88 + 0.12 * 0.796  # what gallery.render adds for a face looking up
    pixel = np.clip(np.round(np.array(GROUND_COLOUR) / shade), 0, 255).astype(np.uint8)
    texture = Image.fromarray(pixel.reshape(1, 1, 3), "RGB")
    uvs = np.full((4, 2), 0.5)
    return gallery.Item(vertices, faces, np.tile([0.0, 1.0, 0.0], (4, 1)), uvs=uvs, texture=texture)


def scale_stand_in(offset=(0.0, 0.0, 0.0)) -> list:
    box = gallery.box_item(SCALE_SIZE, SCALE_COLOUR)
    box.alpha = 0.35
    outline = gallery.outline_item(SCALE_SIZE, (60, 66, 110), thickness=0.12)
    return [box.placed(offset=offset), outline.placed(offset=offset)]


def references(at=(0.0, 0.0, 0.0), spacing=3.5):
    """Character and ball side by side around `at`."""
    x, _, z = at
    figure = gallery.character(5.0).placed(offset=(x - spacing / 2, 0.0, z))
    ball = gallery.sphere(BALL / 2, BALL_COLOUR).placed(offset=(x + spacing, 0.0, z))
    return [figure, ball]


def perspective(items, eye, target, width, height):
    """Items moved into a space where gallery.render's orthographic front view is this
    perspective camera: x and y are pixels, z is 1 / distance (larger is nearer, and it is linear
    on the screen, so the depth test between the floor and the ground stays exact)."""
    eye, target = np.asarray(eye, dtype=np.float64), np.asarray(target, dtype=np.float64)
    forward = target - eye
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, [0.0, 1.0, 0.0])
    right /= np.linalg.norm(right)
    up = np.cross(right, forward)
    focal = (height / 2) / math.tan(math.radians(FOV) / 2)
    moved = []
    for item in items:
        v = item.positions - eye
        xc, yc, zc = v @ right, v @ up, v @ forward
        if zc.min() <= 0.5:
            raise SystemExit("perspective: an item reaches behind the camera")
        positions = np.stack([focal * xc / zc, focal * yc / zc, 1.0 / zc], axis=1)
        moved.append(gallery.Item(positions, item.indices, item.normals, item.uvs, item.colour, item.texture, item.alpha))
    return moved


def smooth_palette(texture: Image.Image) -> Image.Image:
    """The palette as the game shows it. gallery.render takes the nearest texel, a graphics card
    blends between texels. Most meshes of the kit do not show the difference, but a joint of the
    floor runs across all rows of the rock band within 0.6 studs and would be drawn as stripes.
    Enlarging the palette with the same blending first gives the smooth shade of the game."""
    return texture.resize((texture.width * SMOOTH, texture.height * SMOOTH), Image.BILINEAR)


def floor_item(out: Path, entry: dict, texture: Image.Image) -> gallery.Item:
    return gallery.load_item(out / entry["mesh"], texture=smooth_palette(texture))


def subdivided(item: gallery.Item, max_edge: float) -> gallery.Item:
    """The same surface in smaller triangles: every edge longer than `max_edge` is cut in the
    middle. gallery.render lays the texture over a triangle straight on the screen, which is
    only right for a small triangle once the camera has perspective; the long joint strips of
    the floor would bend their shade otherwise."""
    positions, normals, uvs = [list(a) for a in (item.positions, item.normals, item.uvs)]
    done, todo = [], [tuple(int(i) for i in tri) for tri in item.indices]
    while todo:
        tri = todo.pop()
        lengths = [np.linalg.norm(np.subtract(positions[tri[k]], positions[tri[(k + 1) % 3]])) for k in range(3)]
        k = int(np.argmax(lengths))
        if lengths[k] <= max_edge:
            done.append(tri)
            continue
        a, b, c = tri[k], tri[(k + 1) % 3], tri[(k + 2) % 3]
        mid = len(positions)
        positions.append((np.asarray(positions[a]) + positions[b]) / 2)
        normals.append((np.asarray(normals[a]) + normals[b]) / 2)
        uvs.append((np.asarray(uvs[a]) + uvs[b]) / 2)
        todo += [(a, mid, c), (mid, b, c)]
    return gallery.Item(np.array(positions), np.array(done), np.array(normals), np.array(uvs), item.colour, item.texture, item.alpha)


def captioned(image: Image.Image, title: str, note: str) -> Image.Image:
    sheet = Image.new("RGB", (image.width, image.height + 110), gallery.BACKGROUND)
    sheet.paste(image, (0, 110))
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 16), title, fill=(30, 34, 60), font=gallery.font(30))
    draw.text((24, 60), note, fill=(70, 76, 110), font=gallery.font(18))
    return sheet


def main():
    parts, out = gallery.render_arguments(__doc__, HERE)
    texture = Image.open(out / parts["texture"]["file"]).convert("RGB")
    entry = next(e for e in parts["templates"] if e["template"] == FLOOR)
    floor = floor_item(out, entry, texture)
    info = f"seed {entry['seed']}   {entry['triangles']}/{entry['budget']} tris   size {entry['meshSize']} studs"
    gallery.preview(out / "previews" / f"{FLOOR}.png", FLOOR, floor, info, texture)
    size = entry["meshSize"]
    pattern = f"{entry['slabs']} slabs, joints {entry['jointWidth']:g} wide, colour only"

    # 01: from above, front (+Z) at the bottom. Scale_1 where zone 1 plans it (28 studs behind
    # the centre), character and ball in the middle.
    scene = [ground_item(64.0), floor] + scale_stand_in((0.0, 0.0, -28.0)) + references((0.0, 0.0, 6.0))
    image, _, _ = gallery.render(scene, 1800, 1800, pitch=90.0, pixels_per_stud=1800 / 124, centre=(0.0, 0.0), texture=texture)
    captioned(
        image,
        f"world1 deco01: {FLOOR} from above ({size[0]:g} x {size[2]:g} studs, {pattern})",
        "Orthographic top view, front (+Z) at the bottom. Blue box = Scale_1 (16 x 10 x 16) where zone 1 plans it; "
        + "grey = character 5; blue ball = 4.",
    ).save(out / "gallery" / "01_floor_top.png", format="PNG", optimize=False, compress_level=9)

    # 02: the normal game camera: behind a character who walks up to the square from the front.
    w, h = 2000, 1250
    eye, target = (0.0, 13.0, 78.0), (0.0, 0.0, 22.0)
    scene = (
        [ground_item(170.0, near_z=72.0), subdivided(floor, PERSPECTIVE_EDGE)]
        + scale_stand_in((0.0, 0.0, -28.0))
        + [gallery.character(5.0).placed(offset=(-1.5, 0.0, 59.0)), gallery.sphere(BALL / 2, BALL_COLOUR).placed(offset=(-1.5, 0.0, 53.5))]
        + references((-14.0, 0.0, 4.0))
    )
    image, _, _ = gallery.render(perspective(scene, eye, target, w, h), w, h, pitch=0.0, pixels_per_stud=1.0, centre=(0.0, 0.0), texture=texture)
    captioned(
        image,
        f"world1 deco01: {FLOOR} from the game camera",
        "Perspective, field of view 70 deg, camera 13 studs up and 19 behind a character in front of the plate, looking at the square. "
        + "Blue box = Scale_1; grey = character 5; blue ball = 4.",
    ).save(out / "gallery" / "02_floor_game_camera.png", format="PNG", optimize=False, compress_level=9)

    # 03: sizes, front view: heights are exact.
    c = parts["character"]
    figure = (gallery.character(c), f"character\nC = {c:.1f}")
    ball = (gallery.sphere(BALL / 2, BALL_COLOUR), f"ball\n{BALL:.1f}")
    scale = (scale_stand_in(), "Scale_1 (outline)\n16 x 10 x 16")
    gallery.gallery_sheet(
        out / "gallery" / "03_floor_sizes_front.png",
        f"world1 deco01: {FLOOR} next to the reference sizes ({size[0]:g} across, {size[1]:g} high)",
        [figure, ball, scale, (floor, f"{FLOOR}\n{size[0]:g} x {size[1]:g} x {size[2]:g}")],
        character=c,
        texture=texture,
        levels=(1.0,),
        width=3000,
        height=700,
        note="Front view, orthographic: heights are exact. The plate is flat (0.2); it lies on the ground under the stations.",
    )

    # 04: close-up of the edge: smooth and slightly rounded, no step, nothing above the top.
    gallery.detail_sheet(
        out / "gallery" / "04_floor_edge_close.png",
        f"world1 deco01: {FLOOR} edge close-up (top {size[1]:g}, the pattern has no height)",
        "Left: the front edge from a low camera: one flat top, a slightly rounded edge, no step. Right: the edge from 30 deg above, next to the character and the 4-stud ball.",
        [
            ("front edge, low camera (8 deg), 12 studs across", [ground_item(64.0), floor], 8.0, 0.0, ((0.0, 0.1, 49.0), 12.0)),
            ("edge and joints from above, 30 deg", [ground_item(64.0), floor] + references((0.0, 0.0, 42.0)), 30.0, 0.0, ((0.0, 0.0, 44.0), 30.0)),
        ],
        columns=2,
    )
    print(f"wrote preview and gallery of {FLOOR} to {out}")


if __name__ == "__main__":
    main()
