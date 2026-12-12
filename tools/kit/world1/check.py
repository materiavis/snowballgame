"""Mesh check of the world1 kit (issue #142, F14; stations of issue #144 in checkstations.py).

    python tools/kit/world1/check.py --out <folder written by generate.py>

Checks every template in tools/kit/world1/parts.json against its .glb: triangle budget, origin
at the bottom centre, size, front +Z, UVs, texture, normals, and the contact boxes the kit file
will get (tags, KnockOverSize, scale range). Exits with 1 and lists every problem if one fails.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

import meshkit as mk
from checkstations import check_stations

HERE = Path(__file__).resolve().parent
TOL = 1e-3
# Issue #142, section Parts (F14): part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "Taennchen": ("fixed", 4.00, 400, (1.0, 1.3)),
    "LargeFir": ("fixed", 7.69, 1200, (1.0, 1.3)),
    "SmallRock": ("fixed", 2.00, 400, (1.0, 1.3)),
    "RockBlock": ("fixed", 5.76, 1200, (1.0, 1.3)),
    "Signpost": ("fixed", 4.00, 400, None),
    "Pebble": ("knock-over", 0.93, 200, None),
    "PineCone": ("knock-over", 0.50, 200, None),
}
# Signpost: post from 0 to 2.50, the signs between 2.50 and 4.00, one sign size.
SIGN_ZONE = (2.50, 4.00)
TAGS_FROM_ISSUE = {"Obstacle"}


def check(parts: dict, out: Path) -> tuple[list[str], list[tuple]]:
    problems: list[str] = []
    rows = []

    def problem(where: str, text: str):
        problems.append(f"{where}: {text}")

    texture = parts.get("texture", {})
    palette_path = out / texture.get("file", "world1_palette.png")
    palette = palette_path.read_bytes() if palette_path.is_file() else None
    if palette is None:
        problem("texture", f"{palette_path} is missing")
    else:
        if hashlib.sha256(palette).hexdigest() != texture.get("sha256"):
            problem("texture", "palette sha256 differs from parts.json")
        with Image.open(palette_path) as image:
            if image.size != (mk.TEX_W, mk.TEX_H) or tuple(texture.get("size", ())) != (mk.TEX_W, mk.TEX_H):
                problem("texture", f"palette must be {mk.TEX_W} x {mk.TEX_H}, is {image.size}")
        if palette != mk.palette_png_bytes():
            problem("texture", "palette file is not the one the generator makes")

    names, seeds = set(), set()
    counts = {}
    for entry in parts.get("templates", []):
        if entry.get("issue") == 144:
            continue  # stations and the marker: checkstations.py
        name = entry.get("template", "?")
        part = entry.get("part")
        where = name
        if name in names:
            problem(where, "template name used twice")
        names.add(name)
        seed = entry.get("seed")
        if not isinstance(seed, int) or seed in seeds:
            problem(where, f"seed must be a unique whole number, is {seed}")
        seeds.add(seed)
        counts[part] = counts.get(part, 0) + 1

        if part not in SPEC:
            problem(where, f"part {part} is not in issue #142")
            continue
        kind, height, budget, scale = SPEC[part]
        small = kind == "knock-over"
        if entry.get("kind") != kind:
            problem(where, f"kind must be {kind}, is {entry.get('kind')}")
        pattern = rf"^{part}_Z01_\d+$" if small else rf"^{part}_\d+$"
        if not re.match(pattern, name):
            problem(where, f"name must match {pattern}")
        if entry.get("budget") != budget:
            problem(where, f"budget must be {budget}, is {entry.get('budget')}")
        if entry.get("height") != height:
            problem(where, f"height must be {height}, is {entry.get('height')}")
        if scale is None and (entry.get("scaleMin") is not None or entry.get("scaleMax") is not None):
            problem(where, "this part gets no scale range")
        if scale is not None and (entry.get("scaleMin"), entry.get("scaleMax")) != scale:
            problem(where, f"scale range must be {scale[0]}-{scale[1]}")

        path = out / entry.get("mesh", "")
        if not path.is_file():
            problem(where, f"{path} is missing")
            continue
        raw = path.read_bytes()
        if hashlib.sha256(raw).hexdigest() != entry.get("glbSha256"):
            problem(where, "glb sha256 differs from parts.json (generate again)")
        glb = mk.read_glb(path)
        document = glb["document"]
        positions, normals, uvs, faces = glb["positions"], glb["normals"], glb["uvs"], glb["indices"]

        # Triangle budget.
        triangles = len(faces)
        if triangles != entry.get("triangles"):
            problem(where, f"glb has {triangles} triangles, parts.json says {entry.get('triangles')}")
        if triangles > budget:
            problem(where, f"{triangles} triangles is over the budget of {budget}")

        # One node, one mesh, no node transform: the stored vertices are the final orientation,
        # so Y up and front +Z hold as generated.
        if len(document.get("nodes", [])) != 1 or len(document.get("meshes", [])) != 1:
            problem(where, "glb must hold exactly one node with one mesh")
        node = document["nodes"][0]
        for key in ("matrix", "rotation", "translation", "scale"):
            if key in node:
                problem(where, f"node has a {key}; the mesh must be stored as it stands")

        # Origin at the bottom centre, size.
        lo, hi = positions.min(axis=0), positions.max(axis=0)
        size = hi - lo
        if abs(lo[1]) > TOL:
            problem(where, f"bottom must be at y = 0, is {lo[1]:.4f}")
        if abs((lo[0] + hi[0]) / 2) > TOL or abs((lo[2] + hi[2]) / 2) > TOL:
            problem(where, f"bounding box must be centred on x and z, centre is {(lo + hi) / 2}")
        if abs(size[1] - height) > TOL:
            problem(where, f"height must be {height}, is {size[1]:.4f}")
        if np.max(np.abs(size - np.array(entry.get("meshSize", [0, 0, 0])))) > TOL:
            problem(where, f"meshSize in parts.json {entry.get('meshSize')} differs from the glb {size.round(4)}")

        # Front +Z: the signpost boards face the front, so the post is wider along X than deep.
        if part == "Signpost" and not size[0] > 2 * size[2]:
            problem(where, "signpost boards must face +Z (wide along X, thin along Z)")
        if part == "Signpost":
            check_signpost(entry, positions, uvs, problem, where)

        # Faces: no degenerate triangles, closed shells facing outward, unit normals.
        tri = positions[faces]
        cross = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        if (np.linalg.norm(cross, axis=1) < 1e-10).any():
            problem(where, "has degenerate triangles")
        volume = np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() / 6
        if volume <= 0:
            problem(where, "faces point inward (negative volume)")
        if np.abs(np.linalg.norm(normals, axis=1) - 1).max() > 1e-3:
            problem(where, "normals are not unit length")

        # UVs inside the palette, every triangle inside one colour band (no bleeding across).
        if uvs.min() < 0 or uvs.max() > 1:
            problem(where, "UVs outside 0..1")
        bands = mk.band_of_uv(uvs)
        if (bands[faces].min(axis=1) != bands[faces].max(axis=1)).any():
            problem(where, "a triangle spans two palette bands")
        if bands.max() >= len(mk.MATERIAL_NAMES):
            problem(where, "UV in an unused palette band")

        # Texture: the one palette, embedded, one material.
        if len(document.get("materials", [])) != 1 or len(document.get("images", [])) != 1:
            problem(where, "glb must have one material and one image (the palette)")
        if palette is not None and glb["png"] != palette:
            problem(where, "embedded texture is not the kit palette")

        # Contact boxes: the kit file gets these as invisible parts.
        boxes = entry.get("boxes", [])
        primary = [b for b in boxes if b.get("primaryPart")]
        if len(primary) != 1 or not boxes or boxes[0] is not primary[0]:
            problem(where, "exactly one box, the first, is the PrimaryPart (foot)")
        for box in boxes:
            bwhere = f"{where}.{box.get('name')}"
            bsize, bpos = np.array(box.get("size")), np.array(box.get("position"))
            if (bsize <= 0).any():
                problem(bwhere, "box size must be positive")
            if set(box.get("tags", [])) - TAGS_FROM_ISSUE or "Obstacle" not in box.get("tags", []):
                problem(bwhere, f"tags must be ['Obstacle'], are {box.get('tags')}")
            if bpos[1] - bsize[1] / 2 < -TOL or bpos[1] + bsize[1] / 2 > height + TOL:
                problem(bwhere, "box must stand between the ground and the top of the mesh")
            knock = box.get("attributes", {}).get("KnockOverSize")
            if small:
                if knock != height:
                    problem(bwhere, f"KnockOverSize must be the part's height {height}, is {knock}")
                if abs(bsize[1] - height) > TOL or abs(bpos[1] - height / 2) > TOL:
                    problem(bwhere, "the box must stand on the ground and be as high as KnockOverSize")
            elif knock is not None:
                problem(bwhere, "fixed parts carry no KnockOverSize")
            extra = set(box.get("attributes", {})) - {"KnockOverSize"}
            if extra:
                problem(bwhere, f"no other attributes on a box (design values stay out of kits): {sorted(extra)}")
        if small and len(boxes) != 1:
            problem(where, f"knock-over parts have one box, has {len(boxes)}")
        if not small and not 1 <= len(boxes) <= 3:
            problem(where, f"fixed parts have 1 to 3 boxes, has {len(boxes)}")
        if primary:
            foot = primary[0]
            if abs(foot["position"][1] - foot["size"][1] / 2) > TOL:
                problem(where, "the foot's underside must be on the ground (y = 0)")
        scale_text = f"{scale[0]}-{scale[1]}" if scale else "none"
        rows.append((name, entry.get("seed"), triangles, budget, [round(float(x), 3) for x in size], scale_text, len(boxes)))

    for part in sorted(SPEC):
        if counts.get(part, 0) != 2:
            problem(part, f"needs 2 variants (2 seeds), has {counts.get(part, 0)}")
    return problems, rows


def check_signpost(entry, positions, uvs, problem, where):
    """Post 0..2.50, signs inside 2.50..4.00, one sign size (from parts.json and the mesh)."""
    post = entry.get("post", {})
    if (post.get("from"), post.get("to")) != (0.0, SIGN_ZONE[0]):
        problem(where, f"post must run from 0 to {SIGN_ZONE[0]}, is {post}")
    sign = entry.get("sign") or {}
    if any(not isinstance(sign.get(k), (int, float)) or sign[k] <= 0 for k in ("length", "height", "depth")):
        problem(where, "parts.json needs the one sign size (length, height, depth)")
    signs = entry.get("signs", [])
    if not 1 <= len(signs) <= 3:
        problem(where, f"needs 1 to 3 signs, has {len(signs)}")
    for i, s in enumerate(signs):
        if s["bottom"] < SIGN_ZONE[0] - TOL or s["top"] > SIGN_ZONE[1] + TOL:
            problem(where, f"sign {i + 1} spans {s['bottom']}..{s['top']}, must stay inside {SIGN_ZONE[0]}..{SIGN_ZONE[1]}")
    spans = [round(s["top"] - s["bottom"], 1) for s in signs]
    if len(set(spans)) > 1:
        problem(where, f"signs differ in height {spans}; there is one sign size")
    # Measured on the mesh: the red arrow tips only sit on signs, so they must be in the zone.
    red = mk.band_of_uv(uvs) == mk.RED
    if red.any():
        ys = positions[red][:, 1]
        if ys.min() < SIGN_ZONE[0] - TOL or ys.max() > SIGN_ZONE[1] + TOL:
            problem(where, f"sign tips reach {ys.min():.3f}..{ys.max():.3f}, outside {SIGN_ZONE[0]}..{SIGN_ZONE[1]}")
    else:
        problem(where, "no sign found on the mesh (red arrow tips)")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder written by generate.py")
    parser.add_argument("--parts", default=str(HERE / "parts.json"))
    args = parser.parse_args()
    parts = json.loads(Path(args.parts).read_text(encoding="utf-8"))
    problems, rows = check(parts, Path(args.out))
    station_problems, station_rows = check_stations(parts, Path(args.out))
    problems += station_problems
    rows += station_rows
    print(f"{'template':<18} {'seed':>6} {'tris':>5} {'budget':>6}  {'size (x, y, z)':<24} {'scale':<8} boxes")
    for name, seed, tris, budget, size, scale_text, boxes in rows:
        print(f"{name:<18} {str(seed):>6} {tris:>5} {budget:>6}  {str(size):<24} {scale_text:<8} {boxes}")
    if problems:
        print(f"\nFAIL: {len(problems)} problem(s)")
        for text in problems:
            print(f"  {text}")
        sys.exit(1)
    print(f"\nPASS: {len(rows)} templates")


if __name__ == "__main__":
    main()
