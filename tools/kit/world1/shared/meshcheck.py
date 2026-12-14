"""Checks every set of the world1 kit shares: the palette file, the .glb of one template, the
obstacle templates of a zone set, and the report a check prints.

Nothing here names a part, a size or a zone: a set passes its own SPEC in (issue #182). The
rules that are the same for every zone come from the kit plan (docs/kits/welt1-plan.md, 4.1):
knock-over parts have one box as high as their KnockOverSize and are named <Part>_Z<NN>_<v>,
fixed parts have 1 to 3 boxes and no KnockOverSize, every box carries the Obstacle tag.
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
from setkit import KNOCK

TOL = 1e-3
OBSTACLE_TAGS = {"Obstacle"}


def check_arguments(doc: str, set_dir: Path):
    """The command line of a set's check: --out (the generator's folder) and --parts."""
    parser = argparse.ArgumentParser(description=doc, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder written by the set's generate.py")
    parser.add_argument("--parts", default=str(set_dir / "parts.json"))
    args = parser.parse_args()
    return json.loads(Path(args.parts).read_text(encoding="utf-8")), Path(args.out)


def report(problems: list[str], rows: list[tuple]):
    """Prints the template table and PASS, or every problem and exits with 1."""
    print(f"{'template':<18} {'seed':>6} {'tris':>5} {'budget':>6}  {'size (x, y, z)':<24} {'scale':<8} boxes")
    for name, seed, tris, budget, size, scale_text, boxes in rows:
        print(f"{name:<18} {str(seed):>6} {tris:>5} {budget:>6}  {str(size):<24} {scale_text:<8} {boxes}")
    if problems:
        print(f"\nFAIL: {len(problems)} problem(s)")
        for text in problems:
            print(f"  {text}")
        sys.exit(1)
    print(f"\nPASS: {len(rows)} templates")


def check_palette(problem, out: Path, texture: dict, palette_kit):
    """The palette file of a set: there, the size and hash of parts.json, and exactly what
    `palette_kit` (meshkit or a set's own palette module) makes. Returns its bytes or None."""
    path = out / texture.get("file", "")
    if not texture.get("file") or not path.is_file():
        problem("texture", f"{path} is missing")
        return None
    palette = path.read_bytes()
    if hashlib.sha256(palette).hexdigest() != texture.get("sha256"):
        problem("texture", "palette sha256 differs from parts.json")
    want = (palette_kit.TEX_W, palette_kit.TEX_H)
    with Image.open(path) as image:
        if image.size != want or tuple(texture.get("size", ())) != want:
            problem("texture", f"palette must be {want[0]} x {want[1]}, is {image.size}")
    if palette != palette_kit.palette_png_bytes():
        problem("texture", "palette file is not the one the generator makes")
    return palette


def check_glb(problem, where: str, entry: dict, out: Path, budget: int, palette, palette_kit):
    """What holds for every mesh of the kit: file and hash, triangle budget, one node without a
    transform, origin at the bottom centre, sound faces, UVs inside one band of the set's
    palette, that palette embedded. Returns the mesh data, or None when the file is missing."""
    path = out / (entry.get("mesh") or "")
    if not entry.get("mesh") or not path.is_file():
        problem(where, f"{path} is missing")
        return None
    if hashlib.sha256(path.read_bytes()).hexdigest() != entry.get("glbSha256"):
        problem(where, "glb sha256 differs from parts.json (generate again)")
    glb = mk.read_glb(path)
    document = glb["document"]
    positions, normals, uvs, faces = glb["positions"], glb["normals"], glb["uvs"], glb["indices"]

    triangles = len(faces)
    if triangles != entry.get("triangles"):
        problem(where, f"glb has {triangles} triangles, parts.json says {entry.get('triangles')}")
    if triangles > budget:
        problem(where, f"{triangles} triangles is over the budget of {budget}")

    # One node, one mesh, no node transform: the stored vertices are the final orientation,
    # so Y up and front +Z hold as generated.
    if len(document.get("nodes", [])) != 1 or len(document.get("meshes", [])) != 1:
        problem(where, "glb must hold exactly one node with one mesh")
    for key in ("matrix", "rotation", "translation", "scale"):
        if key in document["nodes"][0]:
            problem(where, f"node has a {key}; the mesh must be stored as it stands")

    lo, hi = positions.min(axis=0), positions.max(axis=0)
    size = hi - lo
    if abs(lo[1]) > TOL:
        problem(where, f"bottom must be at y = 0, is {lo[1]:.4f}")
    if abs((lo[0] + hi[0]) / 2) > TOL or abs((lo[2] + hi[2]) / 2) > TOL:
        problem(where, f"bounding box must be centred on x and z, centre is {(lo + hi) / 2}")
    if np.abs(size - np.array(entry.get("meshSize") or [0, 0, 0])).max() > TOL:
        problem(where, f"meshSize in parts.json {entry.get('meshSize')} differs from the glb {size.round(4)}")

    # Faces: no degenerate triangles, closed shells facing outward, unit normals.
    tri = positions[faces]
    cross = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(cross, axis=1)
    if (area < 1e-10).any():
        problem(where, "has degenerate triangles")
    volume = np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() / 6
    if volume <= 0:
        problem(where, "faces point inward (negative volume)")
    if np.abs(np.linalg.norm(normals, axis=1) - 1).max() > 1e-3:
        problem(where, "normals are not unit length")

    # UVs inside the palette, every triangle inside one colour band (no bleeding across).
    if uvs.min() < 0 or uvs.max() > 1:
        problem(where, "UVs outside 0..1")
    bands = palette_kit.band_of_uv(uvs)
    if (bands[faces].min(axis=1) != bands[faces].max(axis=1)).any():
        problem(where, "a triangle spans two palette bands")
    if bands.max() >= len(palette_kit.MATERIAL_NAMES):
        problem(where, "UV in an unused palette band")

    # Texture: the one palette of the set, embedded, one material.
    if len(document.get("materials", [])) != 1 or len(document.get("images", [])) != 1:
        problem(where, "glb must have one material and one image (the set's palette)")
    if palette is not None and glb["png"] != palette:
        problem(where, "embedded texture is not the set's palette")

    return {
        "positions": positions,
        "uvs": uvs,
        "faces": faces,
        "bands": bands,
        "area": area,
        "size": size,
        "triangles": triangles,
    }


def check_obstacle_set(parts: dict, out: Path, spec: dict, zone: int, variants: int, part_check=None):
    """Every obstacle template of one zone set against its .glb and the set's SPEC.

    spec: part -> (kind, height, budget, scale range or None), from the zone's asset issue.
    part_check(entry, mesh, problem, where) adds the checks only one part needs.
    Returns (problems, rows for report()).
    """
    problems: list[str] = []
    rows = []

    def problem(where: str, text: str):
        problems.append(f"{where}: {text}")

    if parts.get("zone") != zone:
        problem("parts.json", f"zone must be {zone}, is {parts.get('zone')}")
    palette = check_palette(problem, out, parts.get("texture", {}), mk)

    names, seeds = set(), set()
    counts = {}
    for entry in parts.get("templates", []):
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

        if part not in spec:
            problem(where, f"part {part} is not in the SPEC of this set")
            continue
        kind, height, budget, scale = spec[part]
        small = kind == KNOCK
        if entry.get("kind") != kind:
            problem(where, f"kind must be {kind}, is {entry.get('kind')}")
        if entry.get("zone") != zone:
            problem(where, f"zone must be {zone}, is {entry.get('zone')}")
        pattern = rf"^{part}_Z{zone:02d}_\d+$" if small else rf"^{part}_\d+$"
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

        mesh = check_glb(problem, where, entry, out, budget, palette, mk)
        if mesh is None:
            continue
        size = mesh["size"]
        if abs(size[1] - height) > TOL:
            problem(where, f"height must be {height}, is {size[1]:.4f}")
        if part_check is not None:
            part_check(entry, mesh, problem, where)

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
            if set(box.get("tags", [])) - OBSTACLE_TAGS or "Obstacle" not in box.get("tags", []):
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
        rows.append((name, entry.get("seed"), mesh["triangles"], budget, [round(float(x), 3) for x in size], scale_text, len(boxes)))

    for part in sorted(spec):
        if counts.get(part, 0) != variants:
            problem(part, f"needs {variants} variants ({variants} seeds), has {counts.get(part, 0)}")
    return problems, rows
