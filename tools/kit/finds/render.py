"""Previews and gallery of the finds kit (issue #179), drawn with an own small rasteriser.

    python tools/kit/finds/render.py --out <folder written by generate.py>

Writes <folder>/preview/<Template>.png and <folder>/gallery/*.png:
  01_sizes.png          all finds at scale 1 next to the reference sizes of the issue
  02_views_<Part>.png   one find from the front, the side and the game camera
  03_small_sizes.png    all finds stuck in the zone 1 ball and the zone 10 ball, game camera

The finds are drawn with their own texture (the shading is baked in) and only a little extra
light, so the pictures show what the texture gives. Stand-ins are plain shapes without texture.
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import meshkit as mk

HERE = Path(__file__).resolve().parent
SS = 2  # supersampling
SKY = np.array([0.80, 0.87, 0.96])
GROUND = np.array([0.93, 0.95, 0.99])
SUN = np.array([-0.35, 0.80, 0.50])
SUN = SUN / np.linalg.norm(SUN)
# Game camera of the issue: above and behind, about 30 degrees down. The distance and the field
# of view are not in the issue; these are the Roblox default field of view and a usual follow
# distance, stated on the sheets.
GAME_PITCH = 30.0
GAME_FOV = 70.0
GAME_DISTANCE = 14.0


# ---------------------------------------------------------------------------
# Scene objects
# ---------------------------------------------------------------------------


class Drawable:
    def __init__(self, positions, faces, normals, *, uvs=None, colours=None, ambient=0.6):
        self.positions = np.asarray(positions, dtype=np.float64)
        self.faces = np.asarray(faces, dtype=np.int64)
        self.normals = np.asarray(normals, dtype=np.float64)
        self.uvs = uvs
        self.colours = colours
        self.ambient = ambient

    def placed(self, matrix=None, offset=(0, 0, 0), scale=1.0) -> "Drawable":
        m = np.eye(3) if matrix is None else np.asarray(matrix)
        return Drawable(
            (self.positions * scale) @ m.T + np.asarray(offset),
            self.faces,
            self.normals @ m.T,
            uvs=self.uvs,
            colours=self.colours,
            ambient=self.ambient,
        )


def load_find(out: Path, template: str) -> Drawable:
    glb = mk.read_glb(out / "glb" / f"{template}.glb")
    return Drawable(glb["positions"], glb["indices"], glb["normals"], uvs=glb["uvs"], ambient=0.86)


def plain(mesh: mk.Mesh, colour) -> Drawable:
    normals = mk.vertex_normals(mesh.vertices, mesh.faces)
    colours = np.tile(np.asarray(colour, dtype=np.float64), (len(mesh.vertices), 1))
    return Drawable(mesh.vertices, mesh.faces, normals, colours=colours, ambient=0.62)


def sphere(diameter: float, colour=(0.97, 0.98, 1.0)) -> Drawable:
    r = diameter / 2
    rings = [mk.ring(28, r * math.sin(a), r * math.sin(a), r - r * math.cos(a)) for a in np.linspace(0.2, math.pi - 0.2, 13)]
    mesh = mk.loft(rings, [0] * 12, start_cap=0, end_cap=0, start_pole=(0, 0, 0), end_pole=(0, diameter, 0))
    return plain(mesh, colour)


def box(w: float, h: float, d: float, colour) -> Drawable:
    rings = [mk.ring(4, w / math.sqrt(2), d / math.sqrt(2), y, phase=math.pi / 4) for y in (0.0, h)]
    return plain(mk.loft(rings, [0], start_cap=0, end_cap=0).faceted(), colour)


def pet(body_height: float, colour=(1.0, 0.72, 0.42)) -> Drawable:
    """Stand-in pet: a round body of the given height with two ears."""
    r = body_height / 2
    body = sphere(body_height, colour)
    ear = sphere(r * 0.55, colour)
    parts = [body, ear.placed(offset=(-r * 0.55, body_height * 0.86, 0)), ear.placed(offset=(r * 0.55, body_height * 0.86, 0))]
    return parts


def disc(diameter: float, centre_y: float, colour=(0.62, 0.66, 0.74)) -> Drawable:
    """Today's placeholder: a flat disc (a billboard in the game), drawn upright facing +Z."""
    r = diameter / 2
    rings = [mk.ring(32, r, r, y) for y in (-0.02, 0.02)]
    mesh = mk.loft(rings, [0], start_cap=0, end_cap=0).transformed(mk.rot_x(90.0), (0, centre_y, 0))
    return plain(mesh, colour)


def ground(size: float = 400.0) -> Drawable:
    v = np.array([[-size, 0, -size], [size, 0, -size], [size, 0, size], [-size, 0, size]], dtype=np.float64)
    f = np.array([[0, 2, 1], [0, 3, 2]])
    n = np.tile([0.0, 1.0, 0.0], (4, 1))
    return Drawable(v, f, n, colours=np.tile(GROUND, (4, 1)), ambient=1.0)


# ---------------------------------------------------------------------------
# Camera and rasteriser
# ---------------------------------------------------------------------------


class Camera:
    def __init__(self, eye, target, fov_deg: float, width: int, height: int):
        self.eye = np.asarray(eye, dtype=np.float64)
        forward = np.asarray(target, dtype=np.float64) - self.eye
        forward /= np.linalg.norm(forward)
        right = np.cross(forward, [0.0, 1.0, 0.0])
        right /= np.linalg.norm(right)
        up = np.cross(right, forward)
        self.basis = np.array([right, up, forward])
        self.focal = (height / 2) / math.tan(math.radians(fov_deg) / 2)
        self.width, self.height = width, height

    def project(self, points):
        local = (points - self.eye) @ self.basis.T
        depth = local[:, 2]
        safe = np.where(depth > 1e-6, depth, 1e-6)
        x = self.width / 2 + self.focal * local[:, 0] / safe
        y = self.height / 2 - self.focal * local[:, 1] / safe
        return x, y, depth


def orbit(target, distance: float, yaw_deg: float, pitch_deg: float):
    """Eye position: yaw 0 looks at the front (+Z side) of the target, pitch looks down."""
    yaw, pitch = math.radians(yaw_deg), math.radians(pitch_deg)
    direction = np.array([math.sin(yaw) * math.cos(pitch), math.sin(pitch), math.cos(yaw) * math.cos(pitch)])
    return np.asarray(target, dtype=np.float64) + direction * distance


def render(drawables, camera: Camera, texture: np.ndarray) -> Image.Image:
    w, h = camera.width * SS, camera.height * SS
    big = Camera(camera.eye, camera.eye + camera.basis[2], 1.0, w, h)
    big.basis, big.focal = camera.basis, camera.focal * SS
    colour = np.empty((h, w, 3))
    colour[:] = SKY
    zbuf = np.full((h, w), np.inf)
    th, tw = texture.shape[:2]
    for item in drawables:
        px, py, depth = big.project(item.positions)
        shade = item.ambient + (1 - item.ambient) * np.clip(item.normals @ SUN, 0, 1)
        for face in item.faces:
            d = depth[face]
            if (d < 0.05).any():
                continue
            x, y = px[face], py[face]
            area = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
            if area >= 0:  # back face (y points down on screen)
                continue
            x0, x1 = max(int(math.floor(x.min())), 0), min(int(math.ceil(x.max())), w - 1)
            y0, y1 = max(int(math.floor(y.min())), 0), min(int(math.ceil(y.max())), h - 1)
            if x0 > x1 or y0 > y1:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            w0 = ((x[1] - gx) * (y[2] - gy) - (x[2] - gx) * (y[1] - gy)) / area
            w1 = ((x[2] - gx) * (y[0] - gy) - (x[0] - gx) * (y[2] - gy)) / area
            w2 = 1.0 - w0 - w1
            inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
            if not inside.any():
                continue
            # Perspective-correct weights.
            q0, q1, q2 = w0 / d[0], w1 / d[1], w2 / d[2]
            total = q0 + q1 + q2
            total[total == 0] = 1
            q0, q1, q2 = q0 / total, q1 / total, q2 / total
            z = q0 * d[0] + q1 * d[1] + q2 * d[2]
            region = zbuf[y0 : y1 + 1, x0 : x1 + 1]
            mask = inside & (z < region)
            if not mask.any():
                continue
            if item.uvs is not None:
                uv = item.uvs[face]
                u = q0 * uv[0, 0] + q1 * uv[1, 0] + q2 * uv[2, 0]
                v = q0 * uv[0, 1] + q1 * uv[1, 1] + q2 * uv[2, 1]
                tx = np.clip((u * tw).astype(int), 0, tw - 1)
                ty = np.clip((v * th).astype(int), 0, th - 1)
                rgb = texture[ty, tx]
            else:
                c = item.colours[face]
                rgb = q0[..., None] * c[0] + q1[..., None] * c[1] + q2[..., None] * c[2]
            light = q0 * shade[face[0]] + q1 * shade[face[1]] + q2 * shade[face[2]]
            rgb = rgb * light[..., None]
            region[mask] = z[mask]
            colour[y0 : y1 + 1, x0 : x1 + 1][mask] = rgb[mask]
    image = Image.fromarray(np.round(np.clip(colour, 0, 1) * 255).astype(np.uint8), "RGB")
    return image.resize((camera.width, camera.height), Image.LANCZOS)


# ---------------------------------------------------------------------------
# Sheets
# ---------------------------------------------------------------------------


def font(size: int):
    return ImageFont.load_default(size=size)


def label(image: Image.Image, xy, text: str, size: int = 16, anchor: str = "la"):
    draw = ImageDraw.Draw(image)
    draw.text(xy, text, fill=(25, 35, 60), font=font(size), anchor=anchor, stroke_width=2, stroke_fill=(255, 255, 255))


def flat(items):
    result = []
    for item in items:
        result.extend(item if isinstance(item, list) else [item])
    return result


def stuck_in_ball(finds, diameter: float, find_size: float, largest: float, yaw: float):
    """The ball and the finds stuck in its camera side, each scaled to `find_size` studs."""
    r = diameter / 2
    centre = np.array([0.0, r, 0.0])
    items = [sphere(diameter)]
    # Directions on the half of the ball that faces the game camera (camera at +Z, above).
    spots = [(-64, 36), (-33, 54), (0, 62), (33, 54), (64, 36)]
    for find, (az, el) in zip(finds, spots):
        a, e = math.radians(az + yaw), math.radians(el)
        normal = np.array([math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e)])
        # Local frame: the find's up is the ball's normal, its front turns towards the camera.
        front = np.array([0.0, 0.5, 1.0])
        front = front - normal * (front @ normal)
        front /= np.linalg.norm(front)
        right = np.cross(normal, front)
        matrix = np.array([right, normal, front]).T
        scale = find_size / largest
        sink = 0.12 * find_size  # the find sticks in the snow a little
        items.append(find.placed(matrix, centre + normal * (r - sink), scale))
    return items


def sheet_sizes(finds, names, texture, largest) -> Image.Image:
    items, labels, x = [ground()], [], 0.0

    def put(drawable, width, text):
        nonlocal x
        centre = x + width / 2
        for d in drawable if isinstance(drawable, list) else [drawable]:
            items.append(d.placed(offset=(centre, 0, 0)))
        labels.append((centre, text))
        x += width + 0.9

    put(box(2, 5, 2, (0.45, 0.55, 0.75)), 2.0, "character\n2 x 5 x 2")
    put(pet(2.25), 2.25, "pet body\n2.25 high")
    put(disc(2.5, 1.5), 2.5, "placeholder\ndisc 2.5")
    for find, name in zip(finds, names):
        size = find.positions.max(axis=0) - find.positions.min(axis=0)
        put(find, size[0], f"{name}\n{size[0]:.1f} x {size[1]:.1f} x {size[2]:.1f}")
    put(sphere(1.6), 1.6, "zone 1 ball\n40 % = 1.6")
    put(sphere(4.0), 4.0, "zone 1 ball\n100 % = 4")
    put(sphere(12.5), 12.5, "zone 10 ball\n12.5")
    total = x - 0.9
    width, height = 2400, 900
    target = np.array([total / 2, 5.2, 0.0])
    camera = Camera(orbit(target, 160.0, 0.0, 6.0), target, 6.1, width, height)
    image = render(items, camera, texture)
    for centre, text in labels:
        sx, sy, _ = camera.project(np.array([[centre, 0.0, 1.2]]))
        label(image, (float(sx[0]), float(sy[0]) + 14), text, 17, "ma")
    label(image, (16, 12), f"finds kit (#179), scale 1, largest dimension {largest} studs. PineCone: Not ready, not built.", 20)
    return image


def sheet_views(find, name, texture) -> Image.Image:
    size = find.positions.max(axis=0) - find.positions.min(axis=0)
    target = np.array([0.0, size[1] / 2, 0.0])
    panel = 520
    scene = [ground(), find]
    views = [
        ("front (+Z)", Camera(orbit(target, 60.0, 0.0, 0.0), target, 3.4, panel, panel)),
        ("side (+X)", Camera(orbit(target, 60.0, 90.0, 0.0), target, 3.4, panel, panel)),
        ("back (-Z)", Camera(orbit(target, 60.0, 180.0, 0.0), target, 3.4, panel, panel)),
        (f"game camera, {GAME_PITCH:.0f} deg down, zoomed", Camera(orbit(target, 60.0, 0.0, GAME_PITCH), target, 3.6, panel, panel)),
        (
            f"game camera at {GAME_DISTANCE:.0f} studs, FOV {GAME_FOV:.0f}, 480 x 270 px shown x2",
            Camera(orbit(target, GAME_DISTANCE, 0.0, GAME_PITCH), target, GAME_FOV, 480, 270),
        ),
    ]
    sheet = Image.new("RGB", (panel * 4 + 960, panel + 40), (255, 255, 255))
    x = 0
    for text, camera in views:
        image = render(scene, camera, texture)
        if camera.width == 480:
            image = image.resize((960, 540), Image.NEAREST)
        sheet.paste(image, (x, 40))
        label(sheet, (x + 8, 44), text, 16)
        x += image.width
    label(sheet, (8, 6), f"{name}  {size[0]:.1f} x {size[1]:.1f} x {size[2]:.1f} studs", 22)
    return sheet


def sheet_small(finds, names, texture, largest) -> Image.Image:
    """Both balls at the same pixels per stud from the game camera, plus a closer look."""
    cases = [(4.0, 0.9, "zone 1 ball 4 studs, finds 0.9 studs"), (12.5, 2.75, "zone 10 ball 12.5 studs, finds 2.75 studs")]
    sheet = Image.new("RGB", (1920, 1180), (255, 255, 255))
    # Row 1: what the player sees (one camera rule for both: distance grows with the ball).
    x = 0
    for diameter, find_size, text in cases:
        scene = [ground()] + stuck_in_ball(finds, diameter, find_size, largest, 0.0)
        scene.append(box(2, 5, 2, (0.45, 0.55, 0.75)).placed(offset=(0, 0, -diameter / 2 - 1.5)))
        target = np.array([0.0, diameter / 2, 0.0])
        distance = GAME_DISTANCE + diameter
        camera = Camera(orbit(target, distance, 0.0, GAME_PITCH), target, GAME_FOV, 480, 270)
        image = render(scene, camera, texture).resize((960, 540), Image.NEAREST)
        sheet.paste(image, (x, 40))
        label(sheet, (x + 8, 44), f"{text}\ngame camera {distance:.1f} studs, FOV {GAME_FOV:.0f}, 480 x 270 px shown x2", 16)
        x += 960
    # Row 2: the same balls close up, to compare the shapes.
    x = 0
    for diameter, find_size, text in cases:
        scene = [ground()] + stuck_in_ball(finds, diameter, find_size, largest, 0.0)
        target = np.array([0.0, diameter * 0.62, 0.0])
        camera = Camera(orbit(target, diameter * 9, 0.0, GAME_PITCH), target, 7.6, 960, 560)
        sheet.paste(render(scene, camera, texture), (x, 620))
        label(sheet, (x + 8, 624), f"close up: {text}", 16)
        x += 960
    order = ", ".join(names)
    label(sheet, (8, 6), f"small-size sheet, InBallShare 0.22. On the ball from left to right: {order}", 18)
    return sheet


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder written by generate.py")
    parser.add_argument("--parts", default=str(HERE / "parts.json"))
    parser.add_argument("--only", default="", help="comma list: sizes, views, small, preview")
    args = parser.parse_args()
    out = Path(args.out)
    parts = json.loads(Path(args.parts).read_text(encoding="utf-8"))
    only = set(filter(None, args.only.split(",")))
    largest = parts["largestDimension"]
    texture = np.asarray(Image.open(out / parts["texture"]["file"]).convert("RGB"), dtype=np.float64) / 255.0
    templates = [entry["template"] for entry in parts["templates"]]
    names = [entry["part"] for entry in parts["templates"]]
    finds = [load_find(out, template) for template in templates]
    (out / "preview").mkdir(parents=True, exist_ok=True)
    (out / "gallery").mkdir(parents=True, exist_ok=True)

    def wanted(kind):
        return not only or kind in only

    if wanted("preview"):
        for find, template in zip(finds, templates):
            size = find.positions.max(axis=0) - find.positions.min(axis=0)
            target = np.array([0.0, size[1] / 2, 0.0])
            camera = Camera(orbit(target, 60.0, 28.0, 18.0), target, 3.6, 512, 512)
            render([ground(), find], camera, texture).save(out / "preview" / f"{template}.png")
    if wanted("sizes"):
        sheet_sizes(finds, names, texture, largest).save(out / "gallery" / "01_sizes.png")
    if wanted("views"):
        for find, name in zip(finds, names):
            sheet_views(find, name, texture).save(out / "gallery" / f"02_views_{name}.png")
    if wanted("small"):
        sheet_small(finds, names, texture, largest).save(out / "gallery" / "03_small_sizes.png")
    print(f"previews and gallery written to {out}")


if __name__ == "__main__":
    main()
