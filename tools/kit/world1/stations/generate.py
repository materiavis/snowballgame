"""Generator of set stations of the world1 kit: the station shells and the find point marker
(issue #144).

    python tools/kit/world1/stations/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb, <out>/world1_stations_palette.png and
tools/kit/world1/stations/parts.json. Every mesh comes from the fixed seed in stations.STATIONS:
running it twice gives identical files. The stations are the same in every zone, so they are a
set of their own and no zone set builds them (issue #182).
"""

from __future__ import annotations

import hashlib
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import meshkit as mk  # noqa: E402
import setkit as kit  # noqa: E402
import stationkit as sk  # noqa: E402
import stations as st  # noqa: E402

SET = "stations"
STATION_TEXTURE = "world1_stations_palette.png"


def station_box(name, lo, hi, tags, options, primary, mapping):
    lo, hi = mapping([lo])[0], mapping([hi])[0]
    centre, size = (lo + hi) / 2, hi - lo
    entry = {
        "name": name,
        "primaryPart": primary,
        "size": [kit.r4(size[0]), kit.r4(size[1]), kit.r4(size[2])],
        "position": [kit.r4(centre[0]), kit.r4(centre[1]), kit.r4(centre[2])],
        "tags": list(tags),
        "attributes": {},
    }
    entry.update(options)
    return entry


def build_stations(out: Path, png: bytes):
    """Templates of issue #144: one variant each, no scale range, tags on the Model or on
    invisible parts and attachments, never on the mesh."""
    (out / "glb").mkdir(parents=True, exist_ok=True)
    templates = []
    for part, role, size, budget, model_tags, builder, seed, transparency in st.STATIONS:
        name = f"{part}_1"
        entry = {
            "template": name,
            "part": part,
            "role": role,
            "kind": "station" if builder else "marker",
            "issue": 144,
            "zone": None,
            "variant": 1,
            "seed": seed,
            "mesh": None,
            "texture": None,
            "glbSha256": None,
            "triangles": 0,
            "budget": budget,
            "size": list(size),
            "height": size[1],
            "meshSize": None,
            "meshCentre": None,
            "meshTransparency": transparency,
            "scaleMin": None,
            "scaleMax": None,
            "modelTags": list(model_tags),
            "streamingMode": "Atomic" if model_tags else None,
        }
        if builder is None:
            meta = st.marker_meta()

            def mapping(points):
                return np.asarray(points, dtype=np.float64)

        else:
            rng = np.random.default_rng(seed)
            raw, meta = builder(rng)
            # The bulbs of the string of lights come last: they glow in the texture (core value
            # per vertex) instead of being shaded like the rest.
            bulbs, bulb_core = meta["lights"].mesh()
            core = np.concatenate([np.full(len(raw.vertices), np.nan), bulb_core])
            mesh, mapping = sk.fit(raw.add(bulbs), size)
            low = 0.08 * rng.random()
            gradient = (low, 1.0 - 0.08 * rng.random())
            positions, normals, uvs, indices = sk.bake(mesh, core, gradient)
            data = mk.write_glb(out / "glb" / f"{name}.glb", name, positions, normals, uvs, indices, png, "world1_stations_palette")
            mesh_size, mesh_centre = kit.mesh_bounds(positions)
            entry.update(
                {
                    "mesh": f"glb/{name}.glb",
                    "texture": STATION_TEXTURE,
                    "glbSha256": hashlib.sha256(data).hexdigest(),
                    "triangles": int(len(indices)),
                    "meshSize": mesh_size,
                    "meshCentre": mesh_centre,
                }
            )
            groups = dict(meta["groups"])
            groups["bulbs"] = bulbs.triangle_count
            entry["bulbs"] = meta["lights"].count
            entry["triangleGroups"] = groups
        boxes = [station_box(n, lo, hi, tags, options, i == 0, mapping) for i, (n, lo, hi, tags, options) in enumerate(meta["boxes"])]
        by_name = {b["name"]: b for b in boxes}
        attachments = []
        for a_name, box_name, point, tags in meta["attachments"]:
            world = mapping([point])[0]
            local = world - np.array(by_name[box_name]["position"])
            attachments.append(
                {
                    "name": a_name,
                    "box": box_name,
                    "position": [kit.r4(local[0]), kit.r4(local[1]), kit.r4(local[2])],
                    "worldPosition": [kit.r4(world[0]), kit.r4(world[1]), kit.r4(world[2])],
                    "tags": list(tags),
                }
            )
        entry["boxes"] = boxes
        entry["attachments"] = attachments
        templates.append(entry)
    return templates


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    out.mkdir(parents=True, exist_ok=True)
    png = sk.palette_png_bytes()
    (out / STATION_TEXTURE).write_bytes(png)
    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [144],
        "units": kit.UNITS,
        "character": kit.CHARACTER,
        "texture": kit.texture_entry(STATION_TEXTURE, (sk.TEX_W, sk.TEX_H), png, sk.MATERIAL_NAMES),
        "templates": build_stations(out, png),
    }
    kit.write_parts(parts_path, parts, out)


if __name__ == "__main__":
    main()
