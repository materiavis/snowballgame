"""Previews and gallery of the eggs kit (issues #174, #177). Own software renderer, orthographic camera.

    python tools/kit/eggs/render.py --out <same folder as generate.py --out>

Reads <out>/glb/*.glb (through trimesh, so the render shows the exported file) and
tools/kit/eggs/parts.json. Writes <out>/previews/<Template>.png and <out>/gallery/*.png.
Reference objects from the issue, section Gallery, are plain stand-ins, not assets:
character 2 x 5 x 2, a pet with a body 2.25 studs high, the ball of the egg's zone at 100 %
(zone 1: 4 studs, zone 5: 7.76 studs), and the outline of the egg station 10 x 10 x 12
(width x depth x height, as in #144). Egg2 (#177) is also shown next to Egg1.
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
BACKGROUND = np.array([236, 240, 248], dtype=np.float64) / 255.0
GROUND = (214, 222, 240)
SS = 2  # supersampling
LIGHT = np.array([-0.35, 0.85, 0.4]) / np.linalg.norm([-0.35, 0.85, 0.4])


def font(size: int):
    for name in ("arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


class Item:
    def __init__(self, positions, faces, normals, uvs=None, texture=None, colour=None):
        self.positions = np.asarray(positions, dtype=np.float64)
        self.faces = np.asarray(faces, dtype=np.int64)
        self.normals = np.asarray(normals, dtype=np.float64)
        self.uvs = uvs
        self.texture = texture
        self.colour = colour

    def moved(self, offset):
        return Item(self.positions + np.asarray(offset), self.faces, self.normals, self.uvs, self.texture, self.colour)


def load_glb(path: Path) -> Item:
    mesh = trimesh.load(path, force="mesh", process=False)
    image = mesh.visual.material.baseColorTexture
    texture = np.asarray(image.convert("RGB"), dtype=np.float64) / 255.0
    # trimesh flips V to the OpenGL convention on load; flip back to the glTF image rows.
    uvs = np.asarray(mesh.visual.uv, dtype=np.float64).copy()
    uvs[:, 1] = 1.0 - uvs[:, 1]
    return Item(mesh.vertices, mesh.faces, mesh.vertex_normals, uvs, texture)


def ellipsoid(rx, ry, rz, colour, base_y=0.0, segments=32, rings=16) -> Item:
    sphere = trimesh.creation.uv_sphere(radius=1.0, count=[rings, segments])
    positions = sphere.vertices * np.array([rx, ry, rz]) + np.array([0.0, base_y + ry, 0.0])
    normals = sphere.vertices / np.array([rx, ry, rz])
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    return Item(positions, sphere.faces, normals, colour=colour)


def box(sx, sy, sz, colour, base_y=0.0) -> Item:
    mesh = trimesh.creation.box(extents=[sx, sy, sz])
    mesh = trimesh.Trimesh(mesh.vertices[mesh.faces].reshape(-1, 3), np.arange(len(mesh.faces) * 3).reshape(-1, 3))
    normals = np.repeat(mesh.face_normals, 3, axis=0)
    return Item(mesh.vertices + np.array([0.0, base_y + sy / 2.0, 0.0]), mesh.faces, normals, colour=colour)


def character() -> list[Item]:
    """2 x 5 x 2 stand-in: a box body with a face mark on the front (+Z)."""
    return [
        box(2.0, 5.0, 2.0, np.array([0.55, 0.60, 0.72])),
        box(1.0, 0.5, 0.05, np.array([0.30, 0.34, 0.45]), base_y=3.9).moved((0.0, 0.0, 1.03)),
    ]


def pet() -> list[Item]:
    """Pet stand-in: a round body 2.25 studs high (owner decision Marco, 2026-12-09)."""
    return [ellipsoid(1.15, 1.125, 1.05, np.array([0.98, 0.78, 0.45]))]


def ball(diameter: float) -> list[Item]:
    radius = diameter / 2.0
    return [ellipsoid(radius, radius, radius, np.array([1.0, 1.0, 1.0]))]


def camera(yaw_deg: float, pitch_deg: float):
    yaw, pitch = math.radians(yaw_deg), math.radians(pitch_deg)
    right = np.array([math.cos(yaw), 0.0, -math.sin(yaw)])
    towards = np.array([math.sin(yaw) * math.cos(pitch), math.sin(pitch), math.cos(yaw) * math.cos(pitch)])
    up = np.cross(towards, right)
    return right, up, towards


def render(items, width, height, *, yaw, pitch, pixels_per_stud, centre, outlines=()):
    """Returns a PIL image. centre: world point at the image centre."""
    w, h = width * SS, height * SS
    scale = pixels_per_stud * SS
    right, up, towards = camera(yaw, pitch)
    centre = np.asarray(centre, dtype=np.float64)
    colour_buffer = np.empty((h, w, 3))
    colour_buffer[:] = BACKGROUND
    depth = np.full((h, w), -np.inf)

    def project(points):
        rel = points - centre
        return np.stack([w / 2 + rel @ right * scale, h / 2 - rel @ up * scale, rel @ towards], axis=1)

    for item in items:
        screen = project(item.positions)
        lambert = np.clip(item.normals @ LIGHT, 0.0, 1.0)
        for face in item.faces:
            p = screen[face]
            (x0, y0, _), (x1, y1, _), (x2, y2, _) = p
            area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
            if area >= 0:  # back face (screen y points down, so front faces have area < 0)
                continue
            xmin, xmax = max(int(math.floor(min(x0, x1, x2))), 0), min(int(math.ceil(max(x0, x1, x2))), w - 1)
            ymin, ymax = max(int(math.floor(min(y0, y1, y2))), 0), min(int(math.ceil(max(y0, y1, y2))), h - 1)
            if xmin > xmax or ymin > ymax:
                continue
            xs, ys = np.meshgrid(np.arange(xmin, xmax + 1) + 0.5, np.arange(ymin, ymax + 1) + 0.5)
            w0 = ((x1 - xs) * (y2 - ys) - (x2 - xs) * (y1 - ys)) / area
            w1 = ((x2 - xs) * (y0 - ys) - (x0 - xs) * (y2 - ys)) / area
            w2 = 1.0 - w0 - w1
            inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
            if not inside.any():
                continue
            z = w0 * p[0, 2] + w1 * p[1, 2] + w2 * p[2, 2]
            region = depth[ymin : ymax + 1, xmin : xmax + 1]
            visible = inside & (z > region)
            if not visible.any():
                continue
            shade = w0 * lambert[face[0]] + w1 * lambert[face[1]] + w2 * lambert[face[2]]
            if item.texture is not None:
                uv = item.uvs[face]
                u = w0 * uv[0, 0] + w1 * uv[1, 0] + w2 * uv[2, 0]
                v = w0 * uv[0, 1] + w1 * uv[1, 1] + w2 * uv[2, 1]
                # Bilinear, as the engine samples the texture.
                th, tw = item.texture.shape[:2]
                fx = np.clip(u * tw - 0.5, 0.0, tw - 1.0)
                fy = np.clip(v * th - 0.5, 0.0, th - 1.0)
                x0i, y0i = np.floor(fx).astype(int), np.floor(fy).astype(int)
                x1i, y1i = np.minimum(x0i + 1, tw - 1), np.minimum(y0i + 1, th - 1)
                ax, ay = (fx - x0i)[..., None], (fy - y0i)[..., None]
                tex = item.texture
                top = tex[y0i, x0i] * (1 - ax) + tex[y0i, x1i] * ax
                bottom = tex[y1i, x0i] * (1 - ax) + tex[y1i, x1i] * ax
                sampled = top * (1 - ay) + bottom * ay
                # The texture carries the baked shading; the key light only hints at the engine.
                colour = sampled * (0.86 + 0.14 * shade)[..., None]
            else:
                colour = item.colour[None, None, :] * (0.6 + 0.4 * shade)[..., None]
            region[visible] = z[visible]
            colour_buffer[ymin : ymax + 1, xmin : xmax + 1][visible] = np.clip(colour[visible], 0.0, 1.0)

    image = Image.fromarray(np.round(colour_buffer * 255).astype(np.uint8), "RGB")
    draw = ImageDraw.Draw(image)
    for corners, edges, colour in outlines:
        screen = project(np.asarray(corners, dtype=np.float64))
        for a, b in edges:
            draw.line([tuple(screen[a, :2]), tuple(screen[b, :2])], fill=colour, width=3 * SS)
    return image.resize((width, height), Image.LANCZOS)


def outline_box(sx, sy, sz, offset):
    corners = []
    for y in (0.0, sy):
        for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            corners.append((offset[0] + x * sx / 2, offset[1] + y, offset[2] + z * sz / 2))
    edges = [(0, 1), (1, 2), (2, 3), (3, 0), (4, 5), (5, 6), (6, 7), (7, 4), (0, 4), (1, 5), (2, 6), (3, 7)]
    return corners, edges, (60, 90, 160)


def ground(xmin, xmax, zmin, zmax) -> Item:
    positions = [(xmin, -0.02, zmin), (xmax, -0.02, zmin), (xmax, -0.02, zmax), (xmin, -0.02, zmax)]
    return Item(positions, [(0, 3, 2), (0, 2, 1)], [(0, 1, 0)] * 4, colour=np.array(GROUND) / 255.0)


def caption(image: Image.Image, title: str, lines=(), labels=()):
    draw = ImageDraw.Draw(image)
    draw.text((24, 18), title, fill=(30, 40, 70), font=font(34))
    for k, line in enumerate(lines):
        draw.text((24, 64 + 28 * k), line, fill=(60, 70, 100), font=font(22))
    for x, y, text in labels:
        box_w = draw.textlength(text, font=font(24))
        draw.text((x - box_w / 2, y), text, fill=(30, 40, 70), font=font(24))
    return image


# The gallery of each template (section Gallery of its issue): file prefix, the template shown
# beside it, the ball, and where the line-up stands (x of each object, label row, image centre,
# ground). Egg1's files have no prefix (round 1 of #174); later eggs use "<Template>_" so no
# reviewed file is overwritten in Files.
GALLERY = {
    "Egg1_1": {
        "issue": 174,
        "prefix": "",
        "beside": None,
        "ball": (4.0, "ball zone 1, 4 (100 %)"),
        "xs": {"character": -10.0, "pet": -6.6, "egg": -3.2, "ball": 0.8, "station": 10.5},
        "label_y": {"character": -0.6, "pet": -1.4, "egg": -0.6, "ball": -1.4, "station": -0.6},
        "centre_x": 1.0,
        "ground": (-16.0, 18.0),
    },
    # Issue #177: Egg2 next to Egg1 and the zone 5 ball. D(5) = 4 + 0.94 x (5 - 1) = 7.76 studs
    # (docs/kits/welt1-plan.md, section 3: visible ball diameter at the zone maximum).
    "Egg2_1": {
        "issue": 177,
        "prefix": "Egg2_1_",
        "beside": "Egg1_1",
        "ball": (7.76, "ball zone 5, 7.76 (100 %)"),
        "xs": {"character": -14.0, "pet": -10.4, "beside": -6.6, "egg": -3.4, "ball": 2.4, "station": 12.8},
        "label_y": {"character": -0.6, "pet": -1.4, "beside": -0.6, "egg": -1.4, "ball": -0.6, "station": -0.6},
        "centre_x": 2.0,
        "ground": (-17.0, 20.0),
    },
}


def size_label(template: str, info: dict) -> str:
    return f"{template} {info['meshSize'][0]} x {info['meshSize'][1]} x {info['meshSize'][2]}"


def gallery(out: Path, eggs: dict, template: str, infos: dict):
    folder = out / "gallery"
    folder.mkdir(parents=True, exist_ok=True)
    setup = GALLERY[template]
    egg, info = eggs[template], infos[template]
    prefix, beside = setup["prefix"], setup["beside"]
    # Line-up from the left: character, pet, (the other egg,) egg, ball, egg station outline
    # (10 w x 12 h x 10 d).
    xs = setup["xs"]
    centre = (setup["centre_x"], 5.6, 0.0)
    ball_diameter, ball_text = setup["ball"]
    items = [ground(setup["ground"][0], setup["ground"][1], -8.0, 8.0)]
    items += [i.moved((xs["character"], 0, 0)) for i in character()]
    items += [i.moved((xs["pet"], 0, 0)) for i in pet()]
    if beside:
        items += [eggs[beside].moved((xs["beside"], 0, 0))]
    items += [egg.moved((xs["egg"], 0, 0))]
    items += [i.moved((xs["ball"], 0, 0)) for i in ball(ball_diameter)]
    station = outline_box(10.0, 12.0, 10.0, (xs["station"], 0.0, 0.0))
    width, height, pps = 2400, 1100, 62.0
    sheets = [
        ("lineup_front.png", 0.0, 6.0, "front, almost level (6 deg down)"),
        ("lineup_gamecamera.png", 0.0, 30.0, "normal game camera: above and behind the player, 30 deg down"),
    ]
    written = []
    for name, yaw, pitch, view in sheets:
        image = render(items, width, height, yaw=yaw, pitch=pitch, pixels_per_stud=pps, centre=centre, outlines=[station])
        right, up, towards = camera(yaw, pitch)

        def label_at(key, text):
            rel = np.array([xs[key], setup["label_y"][key], 4.0 if pitch > 10 else 0.0]) - np.array(centre)
            return (width / 2 + rel @ right * pps, height / 2 - rel @ up * pps + 14, text)

        labels = [
            label_at("character", "character 2 x 5 x 2"),
            label_at("pet", "pet body 2.25 high"),
            label_at("egg", size_label(template, info)),
            label_at("ball", ball_text),
            label_at("station", "egg station outline 10 w x 10 d x 12 h (#144)"),
        ]
        if beside:
            labels.append(label_at("beside", size_label(beside, infos[beside])))
        caption(
            image,
            f"eggs kit (#{setup['issue']}): {template} next to the reference sizes",
            [f"Orthographic, 1 stud = {int(pps)} px. View: {view}. Stand-ins are plain shapes, not assets."],
            labels,
        )
        image.save(folder / f"{prefix}{name}", optimize=False, compress_level=9)
        written.append(f"{prefix}{name}")

    # Close-ups of the egg alone.
    closeups = [
        ("closeup_front.png", 0.0, 0.0, "front (+Z), level"),
        ("closeup_side.png", 90.0, 0.0, "side (+X), level"),
        ("closeup_gamecamera.png", 0.0, 30.0, "game camera, front (+Z), 30 deg down"),
    ]
    for name, yaw, pitch, view in closeups:
        items = [ground(-3.0, 3.0, -3.0, 3.0), egg]
        image = render(items, 1200, 1200, yaw=yaw, pitch=pitch, pixels_per_stud=240.0, centre=(0.0, 1.75, 0.0))
        caption(
            image,
            f"{template}: {view}",
            [f"{info['triangles']} triangles, seed {info['seed']}, orthographic; game camera = above and behind the player"],
        )
        image.save(folder / f"{prefix}{name}", optimize=False, compress_level=9)
        written.append(f"{prefix}{name}")

    # The two eggs alone, side by side: can they be told apart at once from the game camera?
    if beside:
        gap, pps_pair = 1.7, 200.0
        views = [
            ("compare_gamecamera.png", 0.0, 30.0, "game camera, front (+Z), 30 deg down"),
            ("compare_back_gamecamera.png", 180.0, 30.0, "game camera, back (-Z), 30 deg down"),
        ]
        for name, yaw, pitch, view in views:
            items = [ground(-5.0, 5.0, -3.0, 3.0), eggs[beside].moved((-gap, 0, 0)), egg.moved((gap, 0, 0))]
            image = render(items, 1800, 1100, yaw=yaw, pitch=pitch, pixels_per_stud=pps_pair, centre=(0.0, 1.9, 0.0))
            right, up, _ = camera(yaw, pitch)
            labels = []
            for x, text in ((-gap, beside), (gap, template)):
                rel = np.array([x, -0.2, 0.0]) - np.array([0.0, 1.9, 0.0])
                labels.append((1800 / 2 + rel @ right * pps_pair, 1100 / 2 - rel @ up * pps_pair + 40, text))
            caption(image, f"{beside} and {template}: {view}", ["Orthographic, same scale for both eggs."], labels)
            image.save(folder / f"{prefix}{name}", optimize=False, compress_level=9)
            written.append(f"{prefix}{name}")
    return written


def preview(out: Path, egg: Item, template: str, info: dict, palette: Path):
    folder = out / "previews"
    folder.mkdir(parents=True, exist_ok=True)
    views = [("front +Z", 0.0, 0.0), ("side +X", 90.0, 0.0), ("back -Z", 180.0, 0.0), ("top", 0.0, 89.0)]
    tiles = [
        render([egg], 600, 600, yaw=yaw, pitch=pitch, pixels_per_stud=140.0, centre=(0.0, 1.75, 0.0))
        for _, yaw, pitch in views
    ]
    sheet = Image.new("RGB", (2400, 920), tuple(int(c * 255) for c in BACKGROUND))
    for k, (tile, (label, _, _)) in enumerate(zip(tiles, views)):
        sheet.paste(tile, (600 * k, 90))
        ImageDraw.Draw(sheet).text((600 * k + 20, 700), label, fill=(30, 40, 70), font=font(26))
    texture = Image.open(palette).convert("RGB").resize((256 * 2 // 2, 128), Image.NEAREST)
    sheet.paste(texture, (2400 - 256 - 24, 920 - 128 - 24))
    caption(
        sheet,
        f"{template}: seed {info['seed']}, {info['triangles']} / {info['budget']} triangles, "
        f"size {info['meshSize'][0]} x {info['meshSize'][1]} x {info['meshSize'][2]}",
    )
    ImageDraw.Draw(sheet).text((24, 760), "palette 256 x 128 (bottom right)", fill=(60, 70, 100), font=font(22))
    sheet.save(folder / f"{template}.png", optimize=False, compress_level=9)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    parts = json.loads((HERE / "parts.json").read_text(encoding="utf-8"))
    infos = {info["template"]: info for info in parts["templates"]}
    eggs = {name: load_glb(args.out / info["mesh"]) for name, info in infos.items()}
    for info in parts["templates"]:
        preview(args.out, eggs[info["template"]], info["template"], info, args.out / parts["texture"]["file"])
        for name in gallery(args.out, eggs, info["template"], infos):
            print(f"gallery/{name}")
        print(f"previews/{info['template']}.png")


if __name__ == "__main__":
    main()
