"""Software renderer for the previews and gallery sheets of the world1 kit (orthographic
camera). Used by the render.py of every set.

Holds no part, no size and no sheet of one set (issue #182): a set loads its own .glb files,
names its reference sizes and lays out its sheets with the functions here. Reference objects
(character, ball, pet, box, outline) are plain stand-ins, not assets.
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import meshkit as mk

BACKGROUND = (236, 240, 248)
GROUND = (214, 222, 240)
SS = 2  # supersampling


def font(size: int):
    try:
        return ImageFont.truetype("arial.ttf", size)
    except OSError:
        return ImageFont.load_default(size)


class Item:
    """One mesh in the scene: positions, triangles and either uv+texture or a flat colour.
    `texture` overrides the sheet's texture (the stations have their own palette); `alpha` < 1
    draws it see-through (the Barrier's MeshPart Transparency 0.5 of #144)."""

    def __init__(self, positions, indices, normals, uvs=None, colour=None, texture=None, alpha=1.0):
        self.positions = positions
        self.indices = indices
        self.normals = normals
        self.uvs = uvs
        self.colour = colour
        self.texture = texture
        self.alpha = alpha

    def placed(self, scale=1.0, yaw=0.0, offset=(0.0, 0.0, 0.0)):
        rot = mk.rot_y(yaw)
        return Item(
            self.positions @ rot.T * scale + np.asarray(offset),
            self.indices,
            self.normals @ rot.T,
            self.uvs,
            self.colour,
            self.texture,
            self.alpha,
        )

    def cropped(self, xmin, xmax):
        """Only the triangles with every corner between xmin and xmax (a close-up of the gate)."""
        xs = self.positions[self.indices][:, :, 0]
        keep = (xs.min(axis=1) >= xmin) & (xs.max(axis=1) <= xmax)
        return Item(self.positions, self.indices[keep], self.normals, self.uvs, self.colour, self.texture, self.alpha)

    def clipped(self, lo, hi):
        """Only the triangles whose middle lies inside the box lo..hi (a close-up of a detail)."""
        mid = self.positions[self.indices].mean(axis=1)
        keep = ((mid >= np.asarray(lo)) & (mid <= np.asarray(hi))).all(axis=1)
        return Item(self.positions, self.indices[keep], self.normals, self.uvs, self.colour, self.texture, self.alpha)

    def opaque(self):
        return Item(self.positions, self.indices, self.normals, self.uvs, self.colour, self.texture, 1.0)


def load_item(path, texture=None, alpha=1.0) -> Item:
    data = mk.read_glb(path)
    return Item(data["positions"], data["indices"], data["normals"], data["uvs"], texture=texture, alpha=alpha)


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


def render(items, width, height, *, pitch, yaw=0.0, pixels_per_stud=None, centre=None, texture=None, focus=None):
    """Orthographic render. Returns (image, project) where project maps world points to pixels.
    `focus` = (world point, studs across the picture) zooms in on a detail."""
    w, h = width * SS, height * SS
    view = mk.rot_x(pitch) @ mk.rot_y(yaw)
    if focus is not None:
        point = np.asarray(focus[0], dtype=np.float64) @ view.T
        centre, pixels_per_stud = (point[0], point[1]), width / focus[1]
    all_points = np.vstack([it.positions[np.unique(it.indices)] for it in items]) @ view.T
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
    sheet_tex = None if texture is None else np.asarray(texture, dtype=np.float64) / 255
    seen = np.zeros((h, w), dtype=bool)
    # Opaque items first, then see-through ones back to front over them (no depth write).
    # A see-through item is drawn as a solid object into its own layer (with its own depth test,
    # so its parts hide each other correctly) and the layer is then laid over the picture.
    for item in sorted(items, key=lambda it: it.alpha < 1):
        tex = sheet_tex if item.texture is None else np.asarray(item.texture, dtype=np.float64) / 255
        screen = project(item.positions)
        order = item.indices
        scene_colour, scene_depth = colour_buf, depth
        if item.alpha < 1:
            colour_buf, depth = colour_buf.copy(), depth.copy()
        for tri in order:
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
            colour = np.clip(base * shade, 0, 1)
            region[mask] = colour[mask]
            sub[mask] = z[mask]
        if item.alpha < 1:
            drawn = depth > scene_depth
            scene_colour[drawn] = scene_colour[drawn] * (1 - item.alpha) + colour_buf[drawn] * item.alpha
            seen |= drawn
            colour_buf, depth = scene_colour, scene_depth
    image = Image.fromarray(np.round(colour_buf * 255).astype(np.uint8), "RGB")
    image = image.resize((width, height), Image.LANCZOS)
    covered = np.isfinite(depth) | seen
    coverage = Image.fromarray(np.where(covered, 255, 0).astype(np.uint8), "L").resize((width, height), Image.LANCZOS)

    def to_pixels(points):
        s = project(points)
        return s[:, :2] / SS

    return image, to_pixels, coverage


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
        group = item if isinstance(item, list) else [item]  # a list = shapes that stay together
        used = np.vstack([it.positions[np.unique(it.indices)] for it in group])
        lo, hi = used.min(axis=0), used.max(axis=0)
        width = hi[0] - lo[0]
        shift = x - lo[0]
        placed += [it.placed(offset=(shift, 0.0, -(lo[2] + hi[2]) / 2)) for it in group]
        labels.append((label, x + width / 2, hi[1]))
        x += width + gap
    return placed, labels, x - gap


def gallery_sheet(path, title, entries, *, character, texture=None, levels=(), width=2400, height=1000, pitch=0.0, note="", gap=1.0):
    """One sheet. With pitch 0 (pure front view) heights are exact, so horizontal lines mark
    multiples of the character height C; they are drawn only behind the objects. `texture` is
    the palette of the items that carry none of their own."""
    placed, labels, total = lineup(entries, gap)
    scene = placed if pitch == 0 else [ground_plane(-1.0, total + 1.0)] + placed
    top_pad, bottom_pad = 190, 50
    image, to_pixels, coverage = render(scene, width - 190, height - top_pad - bottom_pad, pitch=pitch, texture=texture)
    behind = Image.new("RGB", image.size, BACKGROUND)
    lines = ImageDraw.Draw(behind)
    small = font(16)
    left = to_pixels(np.array([[-1.0, 0.0, 0.0]]))[0][0]
    right = to_pixels(np.array([[total + 1.0, 0.0, 0.0]]))[0][0]
    for share in levels:
        y = to_pixels(np.array([[0.0, share * character, 0.0]]))[0][1]
        for x in range(int(left), int(right), 14):
            lines.line([(x, y), (x + 7, y)], fill=(170, 150, 200), width=2)
    ground_y = to_pixels(np.array([[0.0, 0.0, 0.0]]))[0][1]
    if pitch == 0:
        lines.line([(left, ground_y), (right, ground_y)], fill=(120, 128, 160), width=3)
    if pitch == 0:
        image = Image.composite(image, behind, coverage)
    sheet = Image.new("RGB", (width, height), BACKGROUND)
    sheet.paste(image, (0, top_pad))
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 18), title, fill=(30, 34, 60), font=font(30))
    draw.text((24, 58), note, fill=(70, 76, 110), font=font(18))
    if pitch == 0:
        for share in levels:
            y = top_pad + to_pixels(np.array([[0.0, share * character, 0.0]]))[0][1]
            text = f"{share:g} C = {share * character:.2f}"
            draw.text((right + 8, y - 9), text, fill=(120, 90, 160), font=small)
    for index, (label, x, top) in enumerate(labels):
        px = to_pixels(np.array([[x, top, 0.0]]))[0]
        rows = label.split("\n")
        # Three label heights in turn so neighbouring labels of narrow objects do not overlap.
        raise_by = 46 * (index % 3)
        if raise_by:
            draw.line([(px[0], top_pad + px[1] - 6), (px[0], top_pad + px[1] - raise_by)], fill=(160, 166, 190), width=1)
        for i, row in enumerate(rows):
            tw = draw.textlength(row, font=small)
            y = top_pad + px[1] - 24 - raise_by - 18 * (len(rows) - 1 - i)
            draw.text((px[0] - tw / 2, y), row, fill=(30, 34, 60), font=small)
    # Ruler at the left: one tick per stud.
    tallest = max(top for _, _, top in labels)
    base = to_pixels(np.array([[-0.6, 0.0, 0.0]]))[0]
    for stud in range(0, int(math.ceil(tallest)) + 1):
        p = to_pixels(np.array([[-0.6, float(stud), 0.0]]))[0]
        draw.line([(p[0] - 8, top_pad + p[1]), (p[0] + 8, top_pad + p[1])], fill=(90, 96, 130), width=2)
        draw.text((p[0] - 34, top_pad + p[1] - 9), f"{stud}", fill=(90, 96, 130), font=small)
    top_p = to_pixels(np.array([[-0.6, float(math.ceil(tallest)), 0.0]]))[0]
    draw.line([(base[0], top_pad + base[1]), (top_p[0], top_pad + top_p[1])], fill=(90, 96, 130), width=2)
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


def box_item(size, colour):
    w, h, d = size
    lo, hi = np.array([-w / 2, 0.0, -d / 2]), np.array([w / 2, h, d / 2])
    corners = np.array([[(hi if (i >> k) & 1 else lo)[k] for k in range(3)] for i in range(8)])
    faces = np.array([[0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5]])
    return flat_item(mk.Mesh(corners, faces, np.zeros(len(faces), dtype=int)), colour)


def outline_item(size, colour, thickness=0.07):
    """The twelve edges of a box standing on the origin: a stand-in outline, not an asset."""
    w, h, d = size
    t = thickness / 2
    mesh = mk.Mesh()
    for axis, length in enumerate((w, h, d)):
        others = [k for k in range(3) if k != axis]
        for a in (-1, 1):
            for b in (-1, 1):
                lo, hi = np.zeros(3), np.zeros(3)
                lo[axis], hi[axis] = -length / 2 - t, length / 2 + t
                for k, sign in zip(others, (a, b)):
                    half = (w, h, d)[k] / 2
                    lo[k], hi[k] = sign * half - t, sign * half + t
                bar = box_item(hi - lo, colour)
                centre = (lo + hi) / 2
                bar_mesh = mk.Mesh(bar.positions + np.array([centre[0], centre[1] - (hi[1] - lo[1]) / 2 + h / 2, centre[2]]), bar.indices, np.zeros(len(bar.indices), dtype=int))
                mesh = mesh.add(bar_mesh)
    return flat_item(mesh, colour)


def detail_sheet(path, title, note, panels, *, columns, tile=(900, 760)):
    """Close-ups: `panels` = (caption, items, pitch, yaw[, focus]). A panel is fitted to its
    items, or zooms in on `focus` = (world point, studs across the panel)."""
    rows = math.ceil(len(panels) / columns)
    top = 96
    sheet = Image.new("RGB", (tile[0] * columns, top + tile[1] * rows), BACKGROUND)
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 16), title, fill=(30, 34, 60), font=font(30))
    draw.text((24, 58), note, fill=(70, 76, 110), font=font(18))
    for index, (caption, items, pitch, yaw, *rest) in enumerate(panels):
        image, _, _ = render(items, tile[0], tile[1] - 40, pitch=pitch, yaw=yaw, focus=rest[0] if rest else None)
        x, y = (index % columns) * tile[0], top + (index // columns) * tile[1]
        sheet.paste(image, (x, y + 40))
        draw.text((x + 16, y + 8), caption, fill=(30, 34, 60), font=font(20))
    sheet.save(path, format="PNG", optimize=False, compress_level=9)


def render_arguments(doc: str, set_dir: Path):
    """The command line of a set's render.py. Returns (parts, out) and makes the two folders."""
    parser = argparse.ArgumentParser(description=doc, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder written by the set's generate.py")
    parser.add_argument("--parts", default=str(set_dir / "parts.json"))
    args = parser.parse_args()
    out = Path(args.out).resolve()
    (out / "previews").mkdir(exist_ok=True)
    (out / "gallery").mkdir(exist_ok=True)
    return json.loads(Path(args.parts).read_text(encoding="utf-8")), out
