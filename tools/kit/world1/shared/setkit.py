"""What every set of the world1 kit shares besides the mesh helpers (meshkit): the kit-wide
constants, the contact-box helpers, the build loop of a zone set and the generator command line.

A set is one folder next to this one (zone01, zone02, ..., stations) with its own generator,
parts.json and upload-list.json. Nothing in this folder holds a value of one zone or one set:
zone number, parts, sizes, seeds and shapes come in as arguments, so adding a zone never changes
a file here (issue #182).
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np

import meshkit as mk

KIT = "world1"
# shared/ -> world1/ -> kit/ -> tools/ -> repository root
REPO = Path(__file__).resolve().parents[4]
WORLD_RULES = REPO / "src" / "shared" / "Config" / "WorldRules.luau"
UNITS = "1 unit = 1 stud, Y up, front +Z, origin at the bottom centre"
CHARACTER = 5.00  # C, the character height every gallery compares with (issue #142, F14)
PALETTE_FILE = "world1_palette.png"  # the obstacle palette of meshkit, one texture for every zone set
FIXED, KNOCK = "fixed", "knock-over"


def r4(value: float) -> float:
    return float(round(float(value), 4))


def template_name(part: str, kind: str, variant: int, zone: int) -> str:
    # Knock-over parts exist in one size per zone (plan 4.1): <Part>_Z<NN>_<Variant>.
    return f"{part}_Z{zone:02d}_{variant}" if kind == KNOCK else f"{part}_{variant}"


def box_entry(name, lo, hi, primary, share=1.0, attributes=None):
    lo, hi = np.asarray(lo, dtype=np.float64), np.asarray(hi, dtype=np.float64)
    centre, size = (lo + hi) / 2, hi - lo
    size = np.array([size[0] * share, size[1], size[2] * share])
    return {
        "name": name,
        "primaryPart": primary,
        "size": [r4(size[0]), r4(size[1]), r4(size[2])],
        "position": [r4(centre[0]), r4(centre[1]), r4(centre[2])],
        "tags": ["Obstacle"],
        "attributes": attributes or {},
    }


def band_box(points, name, y0, y1, primary, share, attributes=None):
    """A contact box around the points between two heights; `share` narrows it on x and z."""
    band = points[(points[:, 1] >= y0 - 1e-6) & (points[:, 1] <= y1 + 1e-6)]
    lo, hi = band.min(axis=0), band.max(axis=0)
    lo[1], hi[1] = y0, y1
    return box_entry(name, lo, hi, primary, share, attributes)


def shells(mesh: mk.Mesh):
    """The connected pieces of a mesh, as arrays of vertex indices."""
    parent = list(range(len(mesh.vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for a, b, c in mesh.faces:
        for x, y in ((a, b), (b, c)):
            rx, ry = find(int(x)), find(int(y))
            if rx != ry:
                parent[max(rx, ry)] = min(rx, ry)
    groups = {}
    for v in range(len(mesh.vertices)):
        groups.setdefault(find(v), []).append(v)
    return [np.array(groups[k]) for k in sorted(groups)]


def mesh_bounds(positions):
    """meshSize and meshCentre of parts.json, from the baked vertex positions."""
    lo, hi = positions.min(axis=0), positions.max(axis=0)
    size = [r4(hi[0] - lo[0]), r4(hi[1] - lo[1]), r4(hi[2] - lo[2])]
    centre = [r4((hi[0] + lo[0]) / 2), r4((hi[1] + lo[1]) / 2), r4((hi[2] + lo[2]) / 2)]
    return size, centre


def build_zone_templates(out: Path, zone: int, parts, contact_boxes, extras=None):
    """Builds the obstacle templates of one zone set and writes their .glb files and the palette.

    parts: (part, role, kind, height, budget, scale range or None, builder, seeds) per part.
    contact_boxes(part, kind, height, mesh, meta, mapping) returns the template's boxes.
    extras(entry, meta, mapping) may add part-specific fields to the parts.json entry.
    Returns (palette bytes, templates). The order of the random draws is part of the mesh: the
    builder draws first, then the two gradient values.
    """
    (out / "glb").mkdir(parents=True, exist_ok=True)
    png = mk.palette_png_bytes()
    (out / PALETTE_FILE).write_bytes(png)
    templates = []
    for part, role, kind, height, budget, scale, builder, seeds in parts:
        for variant, seed in enumerate(seeds, start=1):
            rng = np.random.default_rng(seed)
            raw, meta = builder(rng)
            mesh, mapping = mk.normalise(raw, height)
            # Colour variation from the seed: each variant uses its own stretch of the gradients.
            low = 0.08 * rng.random()
            gradient = (low, 1.0 - 0.08 * rng.random())
            positions, normals, uvs, indices = mk.bake(mesh, gradient)
            name = template_name(part, kind, variant, zone)
            data = mk.write_glb(out / "glb" / f"{name}.glb", name, positions, normals, uvs, indices, png)
            mesh_size, mesh_centre = mesh_bounds(positions)
            entry = {
                "template": name,
                "part": part,
                "role": role,
                "kind": kind,
                "zone": zone,
                "variant": variant,
                "seed": seed,
                "mesh": f"glb/{name}.glb",
                "glbSha256": hashlib.sha256(data).hexdigest(),
                "triangles": int(len(indices)),
                "budget": budget,
                "height": height,
                "meshSize": mesh_size,
                "meshCentre": mesh_centre,
                "scaleMin": scale[0] if scale else None,
                "scaleMax": scale[1] if scale else None,
                "boxes": contact_boxes(part, kind, height, mesh, meta, mapping),
            }
            if extras is not None:
                extras(entry, meta, mapping)
            templates.append(entry)
    return png, templates


def texture_entry(file: str, size, png: bytes, bands) -> dict:
    return {"file": file, "size": list(size), "sha256": hashlib.sha256(png).hexdigest(), "bands": bands}


def generator_arguments(doc: str, set_dir: Path):
    """The command line of a set's generator: --out (outside the repo) and --parts."""
    parser = argparse.ArgumentParser(description=doc, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder for .glb and the palette (outside the repo)")
    parser.add_argument("--parts", default=str(set_dir / "parts.json"), help="where to write parts.json")
    args = parser.parse_args()
    out = Path(args.out).resolve()
    if REPO in out.parents or out == REPO:
        raise SystemExit("--out must be outside the repository: binary files go to Materiavis Files")
    return out, Path(args.parts)


def write_parts(path: Path, parts: dict, out: Path):
    """Writes a set's parts.json (LF, ASCII: the same bytes on every machine) and prints the list."""
    text = json.dumps(parts, indent=2, ensure_ascii=True) + "\n"
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    templates = parts["templates"]
    for entry in templates:
        print(
            f"{entry['template']:<18} seed {entry['seed']}  {entry['triangles']:>4} / {entry['budget']} tris"
            f"  size {entry['meshSize']}  boxes {len(entry['boxes'])}"
            + (f"  signs {entry['signs']}" if "signs" in entry else "")
        )
    meshes = sum(1 for entry in templates if entry["mesh"] is not None)
    print(f"wrote {len(templates)} templates ({meshes} meshes) of set {parts['set']} to {out}")
