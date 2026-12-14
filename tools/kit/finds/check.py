"""Mesh check of the finds kit (issue #179).

    python tools/kit/finds/check.py --out <folder written by generate.py>

Checks every template in tools/kit/finds/parts.json against its .glb: triangle budget, size,
origin at the bottom centre, front +Z, UVs, texture, normals, and that the part list carries
nothing the issue does not give (no tags, attributes or scale range; PineCone not built).
Exits with 1 and lists every problem if one fails.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

import meshkit as mk

HERE = Path(__file__).resolve().parent
TOL = 1e-3
BUDGET = 400
LARGEST = 2.5
# Issue #179, section Parts: part -> size (width x height x depth) in studs at scale 1.
SPEC = {
    "ChocolateBar": (1.7, 2.5, 0.6),
    "Edelweiss": (2.5, 2.5, 0.8),
    "RockCrystal": (1.8, 2.5, 1.8),
    "GoldenCowbell": (2.0, 2.5, 1.5),
    "YetiFootprint": (2.0, 2.5, 0.6),
}
NOT_READY = {"PineCone"}  # issue #179: not built before the owner decision
# Parts with a front: the palette band that must sit on the +Z side (buds, pressed print).
FRONT_BAND = {"Edelweiss": mk.GOLD, "YetiFootprint": mk.ICE}


def check(parts: dict, out: Path) -> tuple[list[str], list[tuple]]:
    problems: list[str] = []
    rows = []

    def problem(where: str, text: str):
        problems.append(f"{where}: {text}")

    texture = parts.get("texture", {})
    palette_path = out / texture.get("file", mk.PALETTE_FILE)
    palette = palette_path.read_bytes() if palette_path.is_file() else None
    if palette is None:
        problem("texture", f"{palette_path} is missing")
    else:
        if hashlib.sha256(palette).hexdigest() != texture.get("sha256"):
            problem("texture", "palette sha256 differs from parts.json")
        with Image.open(palette_path) as image:
            if image.size != (256, 128) or tuple(texture.get("size", ())) != (256, 128):
                problem("texture", f"palette must be 256 x 128, is {image.size}")
        if palette != mk.palette_png_bytes():
            problem("texture", "palette file is not the one the generator makes")

    names, seeds, built = set(), set(), set()
    for entry in parts.get("templates", []):
        name, part = entry.get("template", "?"), entry.get("part")
        where = name
        if name in names:
            problem(where, "template name used twice")
        names.add(name)
        seed = entry.get("seed")
        if not isinstance(seed, int) or isinstance(seed, bool) or seed in seeds:
            problem(where, f"seed must be a unique whole number, is {seed}")
        seeds.add(seed)
        if part in NOT_READY:
            problem(where, f"{part} is Not ready in issue #179 and must not be built")
            continue
        if part not in SPEC:
            problem(where, f"part {part} is not in issue #179")
            continue
        built.add(part)
        want = np.array(SPEC[part])
        if name != f"{part}_1" or entry.get("variant") != 1:
            problem(where, f"the issue gives one variant: the template must be {part}_1")
        if entry.get("budget") != BUDGET:
            problem(where, f"budget must be {BUDGET}, is {entry.get('budget')}")
        if list(entry.get("size", [])) != list(SPEC[part]):
            problem(where, f"size must be {SPEC[part]}, is {entry.get('size')}")
        if entry.get("scaleMin") is not None or entry.get("scaleMax") is not None:
            problem(where, "finds get no scale range")
        if entry.get("tags") or entry.get("attributes"):
            problem(where, "finds carry no tags and no attributes")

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
        if triangles > BUDGET:
            problem(where, f"{triangles} triangles is over the budget of {BUDGET}")

        # One mesh, stored as it stands (Y up, front +Z as generated).
        if len(document.get("nodes", [])) != 1 or len(document.get("meshes", [])) != 1:
            problem(where, "glb must hold exactly one node with one mesh")
        if len(document["meshes"][0].get("primitives", [])) != 1:
            problem(where, "the mesh must have one primitive")
        for key in ("matrix", "rotation", "translation", "scale"):
            if key in document["nodes"][0]:
                problem(where, f"node has a {key}; the mesh must be stored as it stands")

        # Origin at the bottom centre, size as in the issue, largest dimension 2.5 studs.
        lo, hi = positions.min(axis=0), positions.max(axis=0)
        size = hi - lo
        if abs(lo[1]) > TOL:
            problem(where, f"bottom must be at y = 0, is {lo[1]:.4f}")
        if abs((lo[0] + hi[0]) / 2) > TOL or abs((lo[2] + hi[2]) / 2) > TOL:
            problem(where, f"bounding box must be centred on x and z, centre is {((lo + hi) / 2).round(4)}")
        if np.abs(size - want).max() > TOL:
            problem(where, f"size must be {SPEC[part]} (width x height x depth), is {size.round(4)}")
        if abs(size.max() - LARGEST) > TOL:
            problem(where, f"largest dimension must be {LARGEST}, is {size.max():.4f}")
        if np.abs(size - np.array(entry.get("meshSize", [0, 0, 0]))).max() > TOL:
            problem(where, f"meshSize in parts.json {entry.get('meshSize')} differs from the glb {size.round(4)}")

        # Faces: no degenerate triangles, facing outward, unit normals.
        tri = positions[faces]
        cross = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        area = np.linalg.norm(cross, axis=1) / 2
        if (area < 1e-8).any():
            problem(where, f"has {(area < 1e-8).sum()} degenerate triangles")
        centred = tri - (lo + hi) / 2
        if np.einsum("ij,ij->i", centred[:, 0], np.cross(centred[:, 1], centred[:, 2])).sum() <= 0:
            problem(where, "faces point inward (negative volume)")
        if np.abs(np.linalg.norm(normals, axis=1) - 1).max() > 1e-3:
            problem(where, "normals are not unit length")

        # UVs inside the palette, every triangle inside one colour band.
        if uvs.min() < 0 or uvs.max() > 1:
            problem(where, "UVs outside 0..1")
        bands = mk.band_of_uv(uvs)
        if (bands[faces].min(axis=1) != bands[faces].max(axis=1)).any():
            problem(where, "a triangle spans two palette bands")
        if bands.max() >= len(mk.MATERIAL_NAMES):
            problem(where, "UV in an unused palette band")

        # Front +Z: the size check fixes width on X and depth on Z; parts with a front must
        # also carry their front colour (buds, print) on the +Z side.
        band = FRONT_BAND.get(part)
        if band is not None:
            face_band = bands[faces[:, 0]]
            chosen = face_band == band
            if not chosen.any():
                problem(where, f"front colour '{mk.MATERIAL_NAMES[band]}' is missing")
            else:
                mean_z = float((tri[chosen].mean(axis=1)[:, 2] * area[chosen]).sum() / area[chosen].sum())
                if mean_z <= 0.05:
                    problem(where, f"the front must face +Z (front colour sits at z = {mean_z:.3f})")

        # Texture: the one palette, embedded, one material.
        if len(document.get("materials", [])) != 1 or len(document.get("images", [])) != 1:
            problem(where, "glb must have one material and one image (the palette)")
        if palette is not None and glb["png"] != palette:
            problem(where, "embedded texture is not the kit palette")
        rows.append((name, seed, triangles, [round(float(x), 3) for x in size]))

    missing = sorted(set(SPEC) - built)
    if missing:
        problem("parts.json", f"templates missing: {missing}")
    listed = {item.get("part") for item in parts.get("notBuilt", [])}
    if listed != NOT_READY:
        problem("parts.json", f"notBuilt must list exactly {sorted(NOT_READY)}, lists {sorted(listed)}")
    for extra in sorted(out.glob("glb/*.glb")):
        if extra.stem not in names:
            problem(extra.name, "glb in the output folder that is not in parts.json")
    return problems, rows


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder written by generate.py")
    parser.add_argument("--parts", default=str(HERE / "parts.json"))
    args = parser.parse_args()
    parts = json.loads(Path(args.parts).read_text(encoding="utf-8"))
    problems, rows = check(parts, Path(args.out))
    print(f"{'template':<16} {'seed':>6} {'tris':>5} {'budget':>6}  size (x, y, z)")
    for name, seed, tris, size in rows:
        print(f"{name:<16} {seed:>6} {tris:>5} {BUDGET:>6}  {size}")
    if problems:
        print(f"\nFAIL: {len(problems)} problem(s)")
        for text in problems:
            print(f"  {text}")
        sys.exit(1)
    print(f"\nPASS: {len(rows)} templates, PineCone not built (Not ready)")


if __name__ == "__main__":
    main()
