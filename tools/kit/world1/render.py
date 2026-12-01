"""Previews and gallery of the world1 kit (software renderer, orthographic camera).

    python tools/kit/world1/render.py --out <same folder as generate.py --out>

Reads <out>/glb/*.glb and tools/kit/world1/parts.json. Writes <out>/previews/<Template>.png
(four views each) and <out>/gallery/*.png (templates next to the reference sizes of issue #142).
Reference objects are plain grey/blue stand-ins, not assets: character 5 studs, ball at 40 % and
100 % of D(1) = 4.00, a pet at 2.7 and 3.9 studs.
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
BACKGROUND = (236, 240, 248)
GROUND = (214, 222, 240)
SS = 2  # supersampling


def font(size: int):
    try:
        return ImageFont.truetype("arial.ttf", size)
    except OSError:
        return ImageFont.load_default(size)


class Item:
    """One mesh in the scene: positions, triangles and either uv+texture or a flat colour."""

    def __init__(self, positions, indices, normals, uvs=None, colour=None):
        self.positions = positions
        self.indices = indices
        self.normals = normals
        self.uvs = uvs
        self.colour = colour

    def placed(self, scale=1.0, yaw=0.0, offset=(0.0, 0.0, 0.0)):
        rot = mk.rot_y(yaw)
        return Item(
            self.positions @ rot.T * scale + np.asarray(offset),
            self.indices,
            self.normals @ rot.T,
            self.uvs,
            self.colour,
        )


def load_item(path) -> Item:
    data = mk.read_glb(path)
    return Item(data["positions"], data["indices"], data["normals"], data["uvs"])


def flat_item(mesh: mk.Mesh, colour) -> Item:
    return Item(mesh.vertices, mesh.faces, mk.vertex_normals(mesh.vertices, mesh.faces), colour=np.array(colour) / 255)


def sphere(radius, colour, segments=24):
    rings = 12
    profile = [(radius * math.sin(math.pi * i / rings), radius - radius * math.cos(math.pi * i / rings)) for i in range(rings + 1)]
    profile[0] = (0.0, 0.0)
    profile[-1] = (0.0, 2 * radius)
    return flat_item(mk.lathe(profile, [0] * rings, segments), colour)


def capsule(radius, height, colour, segments=16):
    profile = [(0.0, 0.0)]
    for i in range(1, 6):
        a = math.pi / 2 * i / 6
        profile.append((radius * math.sin(a), radius - radius * math.cos(a)))
    profile += [(radius, radius), (radius, height - radius)]
    for i in range(1, 6):
        a = math.pi / 2 * i / 6
        profile.append((radius * math.cos(a), height - radius + radius * math.sin(a)))
    profile.append((0.0, height))
    return mk.lathe(profile, [0] * (len(profile) - 1), segments)


def character(height=5.0):
    """A blocky stand-in figure, `height` studs tall (legs, body, arms, head)."""
    grey = (150, 156, 172)
    u = height / 5.0
    parts = [
        capsule(0.45 * u, 2.0 * u, grey).transformed(offset=(-0.5 * u, 0, 0)),
        capsule(0.45 * u, 2.0 * u, grey).transformed(offset=(0.5 * u, 0, 0)),
        capsule(0.95 * u, 2.1 * u, grey).transformed(np.diag([1.05, 1.0, 0.55]), offset=(0, 1.75 * u, 0)),
        capsule(0.38 * u, 1.9 * u, grey).transformed(offset=(-1.4 * u, 1.85 * u, 0)),
        capsule(0.38 * u, 1.9 * u, grey).transformed(offset=(1.4 * u, 1.85 * u, 0)),
        capsule(0.6 * u, 1.2 * u, grey).transformed(offset=(0, 3.8 * u, 0)),
    ]
    mesh = parts[0]
    for part in parts[1:]:
        mesh = mesh.add(part)
    top = mesh.vertices[:, 1].max()
    mesh = mesh.transformed(np.eye(3) * (height / top))
    return flat_item(mesh, grey)


def pet(height):
    """A round stand-in pet: body blob with two ears, `height` studs tall."""
    colour = (196, 170, 140)
    body = capsule(0.5, 1.0, colour).transformed(np.diag([1.0, 0.85, 0.9]))
    ear = capsule(0.12, 0.45, colour)
    mesh = body.add(ear.transformed(offset=(-0.22, 0.72, 0))).add(ear.transformed(offset=(0.22, 0.72, 0)))
    top = mesh.vertices[:, 1].max()
    return flat_item(mesh.transformed(np.eye(3) * (height / top)), colour)


def render(items, width, height, *, pitch, yaw=0.0, pixels_per_stud=None, centre=None, texture=None):
    """Orthographic render. Returns (image, project) where project maps world points to pixels."""
    w, h = width * SS, height * SS
    view = mk.rot_x(pitch) @ mk.rot_y(yaw)
    all_points = np.vstack([it.positions for it in items]) @ view.T
    lo, hi = all_points.min(axis=0), all_points.max(axis=0)
    if pixels_per_stud is None:
        pixels_per_stud = 0.86 * min(width / max(hi[0] - lo[0], 1e-6), height / max(hi[1] - lo[1], 1e-6))
    pps = pixels_per_stud * SS
    if centre is None:
        centre = ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2)

    def project(points):
        p = np.asarray(points) @ view.T
        return np.stack([(p[:, 0] - centre[0]) * pps + w / 2, h / 2 - (p[:, 1] - centre[1]) * pps, p[:, 2]], axis=1)

    colour_buf = np.zeros((h, w, 3))
    colour_buf[:] = np.array(BACKGROUND) / 255
    depth = np.full((h, w), -np.inf)
    light_dir = np.array([0.35, 0.8, 0.5])
    light_dir /= np.linalg.norm(light_dir)
    tex = None if texture is None else np.asarray(texture, dtype=np.float64) / 255
    for item in items:
        screen = project(item.positions)
        for tri in item.indices:
            p = screen[tri]
            x0, x1 = int(max(0, np.floor(p[:, 0].min()))), int(min(w - 1, np.ceil(p[:, 0].max())))
            y0, y1 = int(max(0, np.floor(p[:, 1].min()))), int(min(h - 1, np.ceil(p[:, 1].max())))
            if x1 < x0 or y1 < y0:
                continue
            denom = (p[1, 1] - p[2, 1]) * (p[0, 0] - p[2, 0]) + (p[2, 0] - p[1, 0]) * (p[0, 1] - p[2, 1])
            if abs(denom) < 1e-12:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            a = ((p[1, 1] - p[2, 1]) * (xs - p[2, 0]) + (p[2, 0] - p[1, 0]) * (ys - p[2, 1])) / denom
            b = ((p[2, 1] - p[0, 1]) * (xs - p[2, 0]) + (p[0, 0] - p[2, 0]) * (ys - p[2, 1])) / denom
            c = 1 - a - b
            inside = (a >= -1e-9) & (b >= -1e-9) & (c >= -1e-9)
            if not inside.any():
                continue
            z = a * p[0, 2] + b * p[1, 2] + c * p[2, 2]
            sub = depth[y0 : y1 + 1, x0 : x1 + 1]
            mask = inside & (z > sub)
            if not mask.any():
                continue
            n = item.normals[tri]
            normal = a[..., None] * n[0] + b[..., None] * n[1] + c[..., None] * n[2]
            normal /= np.linalg.norm(normal, axis=-1, keepdims=True) + 1e-12
            # A little real-time light on top of the baked one, as Roblox adds its own.
            lambert = np.clip(normal @ light_dir, 0, 1)
            if item.uvs is not None and tex is not None:
                uv = item.uvs[tri]
                u = a * uv[0, 0] + b * uv[1, 0] + c * uv[2, 0]
                v = a * uv[0, 1] + b * uv[1, 1] + c * uv[2, 1]
                tx = np.clip((u * tex.shape[1]).astype(int), 0, tex.shape[1] - 1)
                ty = np.clip((v * tex.shape[0]).astype(int), 0, tex.shape[0] - 1)
                base = tex[ty, tx]
                shade = (0.88 + 0.12 * lambert)[..., None]
            else:
                base = np.broadcast_to(item.colour, a.shape + (3,))
                shade = (0.55 + 0.45 * lambert)[..., None]
            region = colour_buf[y0 : y1 + 1, x0 : x1 + 1]
            region[mask] = np.clip(base * shade, 0, 1)[mask]
            sub[mask] = z[mask]
    image = Image.fromarray(np.round(colour_buf * 255).astype(np.uint8), "RGB")
    image = image.resize((width, height), Image.LANCZOS)

    def to_pixels(points):
        s = project(points)
        return s[:, :2] / SS

    return image, to_pixels, pps / SS


def ground_plane(xmin, xmax, zmin=-6.0, zmax=6.0):
    vertices = np.array([[xmin, -0.002, zmin], [xmax, -0.002, zmin], [xmax, -0.002, zmax], [xmin, -0.002, zmax]])
    faces = np.array([[0, 2, 1], [0, 3, 2]])
    item = flat_item(mk.Mesh(vertices, faces, np.zeros(2, dtype=int)), GROUND)
    item.normals = np.tile([0.0, 1.0, 0.0], (4, 1))
    return item


def lineup(entries, gap=1.0):
    """Place items left to right on a line at z = 0. entries: (item, label)."""
    placed, labels, x = [], [], 0.0
    for item, label in entries:
        lo, hi = item.positions.min(axis=0), item.positions.max(axis=0)
        width = hi[0] - lo[0]
        shift = x - lo[0]
        placed.append(item.placed(offset=(shift, 0.0, -(lo[2] + hi[2]) / 2)))
        labels.append((label, x + width / 2, hi[1]))
        x += width + gap
    return placed, labels, x - gap


def gallery_sheet(path, title, entries, *, width=1800, height=900, pitch=12.0, note="", gap=1.0):
    placed, labels, total = lineup(entries, gap)
    ground = ground_plane(-1.0, total + 1.0)
    texture = Image.open(HERE_OUT / "world1_palette.png").convert("RGB")
    image, to_pixels, pps = render([ground] + placed, width, height - 140, pitch=pitch, texture=texture)
    sheet = Image.new("RGB", (width, height), BACKGROUND)
    sheet.paste(image, (0, 100))
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 18), title, fill=(30, 34, 60), font=font(30))
    draw.text((24, 58), note, fill=(70, 76, 110), font=font(18))
    small = font(16)
    for index, (label, x, top) in enumerate(labels):
        px = to_pixels(np.array([[x, top, 0.0]]))[0]
        lines = label.split("\n")
        # Alternate label heights so neighbouring labels of narrow objects do not overlap.
        raise_by = 44 if index % 2 else 0
        if raise_by:
            draw.line([(px[0], 100 + px[1] - 6), (px[0], 100 + px[1] - raise_by)], fill=(160, 166, 190), width=1)
        for i, line in enumerate(lines):
            tw = draw.textlength(line, font=small)
            y = 100 + px[1] - 24 - raise_by - 18 * (len(lines) - 1 - i)
            draw.text((px[0] - tw / 2, y), line, fill=(30, 34, 60), font=small)
    # Ruler at the left: one tick per stud (vertical scale includes the camera pitch).
    base = to_pixels(np.array([[-0.6, 0.0, 0.0]]))[0]
    tallest = max(top for _, _, top in labels)
    for stud in range(0, int(math.ceil(tallest)) + 1):
        p = to_pixels(np.array([[-0.6, float(stud), 0.0]]))[0]
        draw.line([(p[0] - 8, 100 + p[1]), (p[0] + 8, 100 + p[1])], fill=(90, 96, 130), width=2)
        draw.text((p[0] - 34, 100 + p[1] - 9), f"{stud}", fill=(90, 96, 130), font=small)
    top_p = to_pixels(np.array([[-0.6, float(math.ceil(tallest)), 0.0]]))[0]
    draw.line([(base[0], 100 + base[1]), (top_p[0], 100 + top_p[1])], fill=(90, 96, 130), width=2)
    sheet.save(path, format="PNG", optimize=False, compress_level=9)


def preview(path, name, item, info, texture):
    views = [("front (+Z)", 10.0, 0.0), ("side (+X)", 10.0, -90.0), ("3/4 from above", 35.0, 35.0), ("top", 89.0, 0.0)]
    tile = 512
    sheet = Image.new("RGB", (tile * 2, tile * 2 + 60), BACKGROUND)
    draw = ImageDraw.Draw(sheet)
    draw.text((16, 14), f"{name}   {info}", fill=(30, 34, 60), font=font(22))
    size = item.positions.max(axis=0) - item.positions.min(axis=0)
    pps = 0.8 * tile / max(size)
    for i, (label, pitch, yaw) in enumerate(views):
        image, _, _ = render([item], tile, tile, pitch=pitch, yaw=yaw, pixels_per_stud=pps, texture=texture)
        x, y = (i % 2) * tile, 60 + (i // 2) * tile
        sheet.paste(image, (x, y))
        draw.text((x + 12, y + 10), label, fill=(70, 76, 110), font=font(18))
    sheet.save(path, format="PNG", optimize=False, compress_level=9)


HERE_OUT = Path(".")


def main():
    global HERE_OUT
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True)
    parser.add_argument("--parts", default=str(HERE / "parts.json"))
    args = parser.parse_args()
    HERE_OUT = Path(args.out).resolve()
    parts = json.loads(Path(args.parts).read_text(encoding="utf-8"))
    texture = Image.open(HERE_OUT / "world1_palette.png").convert("RGB")
    (HERE_OUT / "previews").mkdir(exist_ok=True)
    (HERE_OUT / "gallery").mkdir(exist_ok=True)
    items = {}
    for entry in parts["templates"]:
        item = load_item(HERE_OUT / entry["mesh"])
        items[entry["template"]] = (item, entry)
        info = f"seed {entry['seed']}   {entry['triangles']}/{entry['budget']} tris   size {entry['meshSize']} studs"
        preview(HERE_OUT / "previews" / f"{entry['template']}.png", entry["template"], item, info, texture)

    d = parts["ballMaxD"]
    ball_colour = (200, 214, 255)
    refs_small = [
        (character(5.0), "character\n5.0"),
        (sphere(0.4 * d / 2, ball_colour), f"ball 40 %\n{0.4 * d:.1f}"),
        (sphere(d / 2, ball_colour), f"ball 100 %\n{d:.1f}"),
        (pet(2.7), "pet\n2.7"),
        (pet(3.9), "pet\n3.9"),
    ]
    yaw = 20.0
    small = [
        (it.placed(yaw=yaw), f"{name}\n{e['triangles']} tris, h {e['meshSize'][1]}")
        for name, (it, e) in items.items()
        if e["scaleMin"] is None
    ]
    gallery_sheet(
        HERE_OUT / "gallery" / "01b_small_zone1_closeup.png",
        "world1 zone 1: small obstacles close up, next to the character and the 40 % ball",
        [refs_small[0], refs_small[1]] + small,
        gap=0.6,
        pitch=20.0,
        note="Orthographic, camera pitch 20 deg. Same scale for every object on this sheet.",
    )
    large = [(name, it, e) for name, (it, e) in items.items() if e["scaleMin"] is not None]
    gallery_sheet(
        HERE_OUT / "gallery" / "01_small_zone1.png",
        "world1 zone 1: small knock-over obstacles (KnockOverSize 0.93)",
        refs_small + small,
        note="Orthographic, camera pitch 12 deg. Grey/blue/tan shapes are size references only (not assets).",
    )
    large_1 = [(it.placed(yaw=yaw), f"{name} x1\n{e['triangles']} tris, h 6.00") for name, it, e in large]
    gallery_sheet(
        HERE_OUT / "gallery" / "02_large_scale1.png",
        "world1 zone 1: large obstacles at scale 1 (height 6.00)",
        refs_small + large_1,
        note="Orthographic, camera pitch 12 deg. Grey/blue/tan shapes are size references only (not assets).",
    )
    large_13 = [(it.placed(scale=1.3, yaw=yaw), f"{name} x1.3\nh 7.80") for name, it, e in large]
    transition = 7.41 / parts["largeHeight"]
    large_tr = [(it.placed(scale=transition, yaw=yaw), f"{name} x{transition:.3f}\nh 7.41 (zone 2)") for name, it, e in large]
    gallery_sheet(
        HERE_OUT / "gallery" / "03_large_scale1.3_and_transition.png",
        "world1: large obstacles at ScaleMax 1.3 and at the zone-2 transition height 7.41",
        refs_small[:3] + large_13 + large_tr,
        note="Orthographic, camera pitch 12 deg. Ball 4.0 is the zone-1 maximum; zone 2 D(2) = 4.94.",
    )
    overview = [(it.placed(yaw=yaw), name) for name, (it, e) in items.items()]
    gallery_sheet(
        HERE_OUT / "gallery" / "04_all_templates.png",
        "world1 zone 1: all 10 templates at scale 1",
        refs_small[:1] + refs_small[2:3] + overview,
        width=2400,
        height=900,
        pitch=25.0,
        note="Orthographic, camera pitch 25 deg (closer to the game camera).",
    )
    print(f"wrote previews and gallery to {HERE_OUT}")


if __name__ == "__main__":
    main()
