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


def render(items, width, height, *, pitch, yaw=0.0, pixels_per_stud=None, centre=None, texture=None):
    """Orthographic render. Returns (image, project) where project maps world points to pixels."""
    w, h = width * SS, height * SS
    view = mk.rot_x(pitch) @ mk.rot_y(yaw)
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
    for item in sorted(items, key=lambda it: it.alpha < 1):
        tex = sheet_tex if item.texture is None else np.asarray(item.texture, dtype=np.float64) / 255
        screen = project(item.positions)
        order = item.indices
        if item.alpha < 1:
            order = order[np.argsort(screen[order][:, :, 2].mean(axis=1))]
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
            if item.alpha < 1:
                region[mask] = region[mask] * (1 - item.alpha) + colour[mask] * item.alpha
                seen[y0 : y1 + 1, x0 : x1 + 1] |= mask
            else:
                region[mask] = colour[mask]
                sub[mask] = z[mask]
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
        used = item.positions[np.unique(item.indices)]
        lo, hi = used.min(axis=0), used.max(axis=0)
        width = hi[0] - lo[0]
        shift = x - lo[0]
        placed.append(item.placed(offset=(shift, 0.0, -(lo[2] + hi[2]) / 2)))
        labels.append((label, x + width / 2, hi[1]))
        x += width + gap
    return placed, labels, x - gap


def gallery_sheet(path, title, entries, *, character, levels=(), width=2400, height=1000, pitch=0.0, note="", gap=1.0):
    """One sheet. With pitch 0 (pure front view) heights are exact, so horizontal lines mark
    multiples of the character height C; they are drawn only behind the objects."""
    placed, labels, total = lineup(entries, gap)
    texture = Image.open(HERE_OUT / "world1_palette.png").convert("RGB")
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


HERE_OUT = Path(".")
TRANSITION_HEIGHT = 7.41  # H(2), plan section 3: large parts may stand in zone 2 at least this high


# Issue #144, section Gallery: the stations next to the character and the ball at 100 % of D(z)
# for zone 1 and zone 10 (concept 7.3: D(1) = 4.00, D(10) = 12.50).
BALL_Z01, BALL_Z10 = 4.00, 12.50


def box_item(size, colour):
    w, h, d = size
    lo, hi = np.array([-w / 2, 0.0, -d / 2]), np.array([w / 2, h, d / 2])
    corners = np.array([[(hi if (i >> k) & 1 else lo)[k] for k in range(3)] for i in range(8)])
    faces = np.array([[0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5]])
    return flat_item(mk.Mesh(corners, faces, np.zeros(len(faces), dtype=int)), colour)


def render_stations(parts, c):
    """Previews and gallery sheets of the issue #144 templates (stations and the marker)."""
    station_tex = Image.open(HERE_OUT / parts["stationTexture"]["file"]).convert("RGB")
    entries = [e for e in parts["templates"] if e.get("issue") == 144]
    items = {}
    for entry in entries:
        if entry["mesh"] is None:
            continue
        alpha = 1.0 - (entry.get("meshTransparency") or 0.0)
        item = load_item(HERE_OUT / entry["mesh"], texture=station_tex, alpha=alpha)
        items[entry["part"]] = (item, entry)
        w, h, d = entry["size"]
        info = f"seed {entry['seed']}   {entry['triangles']}/{entry['budget']} tris   {w:g} x {d:g} x {h:g} studs (W x D x H)"
        preview(HERE_OUT / "previews" / f"{entry['template']}.png", entry["template"], item, info, station_tex)

    figure = (character(c), f"character\nC = {c:.1f}")
    ball_colour = (200, 214, 255)
    ball_1 = (sphere(BALL_Z01 / 2, ball_colour), f"ball 100 % Z01\nD = {BALL_Z01:.2f}")
    ball_10 = (sphere(BALL_Z10 / 2, ball_colour), f"ball 100 % Z10\nD = {BALL_Z10:.2f}")
    refs = [figure, ball_1, ball_10]

    def label(part, extra=""):
        _, e = items[part]
        w, h, d = e["size"]
        return f"{e['template']}\n{w:g} x {d:g} x {h:g}{extra}"

    marker = next(e for e in entries if e["part"] == "FindPointMarker")
    foot = next(b for b in marker["boxes"] if b["primaryPart"])
    marker_item = (box_item(foot["size"], (250, 204, 60)), "FindPointMarker_1\nfoot 1 x 1 x 0.2\n(invisible in game)")
    note = "Front view, orthographic: heights are exact. Dashed lines mark multiples of the character height C = 5. Grey/blue = size references only."
    yaw = 0.0
    stations = [
        (items["Scale"][0].placed(yaw=yaw), label("Scale", "\nbody 10, arch 20")),
        (items["UpgradeStand"][0].placed(yaw=yaw), label("UpgradeStand")),
        (items["EggStation"][0].placed(yaw=yaw), label("EggStation")),
    ]
    gallery_sheet(
        HERE_OUT / "gallery" / "07_stations_sizes.png",
        "world1 stations (#144) next to the character and the ball at 100 % of D(z) for zone 1 and zone 10",
        refs + stations + [marker_item],
        character=c,
        levels=(1.0, 2.0, 2.4, 4.0),
        width=2600,
        height=1100,
        note=note,
    )
    barrier, _ = items["Barrier"]
    gallery_sheet(
        HERE_OUT / "gallery" / "08_barrier_full.png",
        "world1 Barrier_1 (#144): 150 x 2 x 20, half transparent (MeshPart Transparency 0.5), whole width",
        refs + [(barrier, label("Barrier"))],
        character=c,
        levels=(1.0, 4.0),
        width=2600,
        height=700,
        note=note,
    )
    centre = barrier.cropped(-32.0, 32.0)
    gallery_sheet(
        HERE_OUT / "gallery" / "08b_barrier_centre.png",
        "world1 Barrier_1: middle part (x from -32 to 32) with the padlock, next to the references",
        refs + [(centre, "Barrier_1, middle\n(cut at x = +-32)")],
        character=c,
        levels=(1.0, 2.0, 4.0),
        width=2400,
        height=1000,
        note=note,
    )
    look_yaw = 25.0
    look = [(items[p][0].placed(yaw=look_yaw), items[p][1]["template"]) for p in ("Scale", "UpgradeStand", "EggStation")]
    gallery_sheet(
        HERE_OUT / "gallery" / "09_stations_look.png",
        "world1 stations (#144): look, camera from above",
        refs + look + [(centre.placed(yaw=look_yaw * 0.4), "Barrier_1 (middle)")],
        character=c,
        width=2800,
        height=1100,
        pitch=25.0,
        note="Orthographic, camera pitch 25 deg (closer to the game camera). For the look; sizes are on sheets 07 and 08.",
    )


def main():
    global HERE_OUT
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True)
    parser.add_argument("--parts", default=str(HERE / "parts.json"))
    parser.add_argument("--only", choices=["all", "stations"], default="all", help="stations: only the #144 templates")
    args = parser.parse_args()
    HERE_OUT = Path(args.out).resolve()
    parts = json.loads(Path(args.parts).read_text(encoding="utf-8"))
    texture = Image.open(HERE_OUT / "world1_palette.png").convert("RGB")
    (HERE_OUT / "previews").mkdir(exist_ok=True)
    (HERE_OUT / "gallery").mkdir(exist_ok=True)
    render_stations(parts, parts["character"])
    if args.only == "stations":
        print(f"wrote station previews and gallery to {HERE_OUT}")
        return
    items = {}
    for entry in parts["templates"]:
        if entry.get("issue") == 144:
            continue
        item = load_item(HERE_OUT / entry["mesh"])
        items[entry["template"]] = (item, entry)
        info = f"seed {entry['seed']}   {entry['triangles']}/{entry['budget']} tris   size {entry['meshSize']} studs"
        preview(HERE_OUT / "previews" / f"{entry['template']}.png", entry["template"], item, info, texture)

    c = parts["character"]
    d = parts["ballMaxD"]
    ball_colour = (200, 214, 255)
    figure = (character(c), f"character\nC = {c:.1f}")
    ball_low = (sphere(0.4 * d / 2, ball_colour), f"ball 40 %\n{0.4 * d:.1f}")
    ball_high = (sphere(d / 2, ball_colour), f"ball 100 %\n{d:.1f}")
    pets = [(pet(2.7), "pet\n2.7"), (pet(3.9), "pet\n3.9")]
    refs = [figure, ball_low, ball_high] + pets
    yaw = 20.0

    def of(part):
        return [(name, it, e) for name, (it, e) in items.items() if e["part"] == part]

    def at(part, scale, suffix=""):
        out = []
        for name, it, e in of(part):
            h = e["height"] * scale
            out.append((it.placed(scale=scale, yaw=yaw), f"{name} x{scale:g}{suffix}\nh {h:.2f} = {h / c:.2f} C"))
        return out

    note = "Front view, orthographic: heights are exact. Dashed lines mark multiples of the character height C = 5. Grey/blue/tan = size references only."
    gallery_sheet(
        HERE_OUT / "gallery" / "01_firs.png",
        "world1 zone 1: firs at scale 1 and 1.3 (smallest 0.8 C, largest at most 2 C)",
        [figure, ball_high] + at("Taennchen", 1.0) + at("Taennchen", 1.3) + at("LargeFir", 1.0) + at("LargeFir", 1.3),
        character=c,
        levels=(0.8, 1.0, 1.5, 2.0),
        note=note,
    )
    rock_transition = TRANSITION_HEIGHT / of("RockBlock")[0][2]["height"]
    rock_transition = math.ceil(rock_transition * 100) / 100  # issue #142: RockBlock scale >= 1.29
    gallery_sheet(
        HERE_OUT / "gallery" / "02_small_rocks.png",
        "world1 zone 1: SmallRock at scale 1 and 1.3 (smallest stone 0.4 C)",
        [figure, ball_low, ball_high] + at("SmallRock", 1.0) + at("SmallRock", 1.3),
        character=c,
        levels=(0.4, 1.0),
        width=1800,
        note=note,
    )
    gallery_sheet(
        HERE_OUT / "gallery" / "02b_rock_blocks.png",
        "world1 zone 1: RockBlock at scale 1 and 1.3 (largest stone at most 1.5 C)",
        [figure, ball_high] + at("RockBlock", 1.0) + at("RockBlock", 1.3),
        character=c,
        levels=(1.0, 1.5),
        note=note,
    )
    gallery_sheet(
        HERE_OUT / "gallery" / "03_signposts.png",
        "world1 zone 1: signposts (0.8 C; post 0 to 0.5 C, signs 0.5 to 0.8 C, one sign size)",
        [figure] + pets + at("Signpost", 1.0),
        character=c,
        levels=(0.5, 0.8, 1.0),
        width=1800,
        note=note,
    )
    gallery_sheet(
        HERE_OUT / "gallery" / "04_knock_over.png",
        "world1 zone 1: knock-over parts next to the ball at 1.6 and 4.0 (pebble 0.2 C, pine cone 0.1 C)",
        [figure, ball_low, ball_high] + at("Pebble", 1.0) + at("PineCone", 1.0),
        character=c,
        levels=(0.1, 0.2, 1.0),
        gap=0.6,
        width=1800,
        note=note,
    )
    gallery_sheet(
        HERE_OUT / "gallery" / "05_large_transition.png",
        "world1: LargeFir and RockBlock at the zone-2 transition height 7.41",
        [figure, ball_high]
        + at("LargeFir", 1.0, " (7.69 >= 7.41 already at scale 1)")
        + at("RockBlock", rock_transition, " (zone 2)"),
        character=c,
        levels=(1.0, 1.5),
        width=1800,
        note="Front view. LargeFir cannot go below scale 1 (7.69), so scale 1 already meets the 7.41 transition. RockBlock needs scale "
        + f"{rock_transition:g}.",
    )
    overview = [(it.placed(yaw=yaw), name) for name, (it, e) in items.items()]
    gallery_sheet(
        HERE_OUT / "gallery" / "06_all_templates_look.png",
        "world1 zone 1: all 14 templates at scale 1 (look, camera from above)",
        refs + overview,
        character=c,
        width=2600,
        pitch=25.0,
        note="Orthographic, camera pitch 25 deg (closer to the game camera). For the look; sizes are on sheets 01-05.",
    )
    print(f"wrote previews and gallery to {HERE_OUT}")


if __name__ == "__main__":
    main()
