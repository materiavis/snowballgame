"""Generator of set deco01 of the world1 kit: decoration templates and the round floor of the
village square (issue #193).

    python tools/kit/world1/deco01/generate.py --out <folder outside the repo>

Writes <out>/glb/SquareFloor_1.glb, <out>/world1_palette.png, tools/kit/world1/deco01/parts.json
and tools/kit/world1/deco01/upload-list.json.

- Copied templates (Deco...): no new mesh. They are read from tools/kit/world1/zone01/parts.json
  and written under their new names with the same mesh, size, scale range, boxes and seed; only
  the tags and attributes of the boxes are dropped, so they are decoration, not obstacles.
- Their upload entries are read from tools/kit/world1/zone01/upload-list.json and written into
  this set's upload list under the new names (owner decision, Marco, 2026-12-15, for this set
  only). No ID is typed here. Every other entry of this set's list (SquareFloor_1, filled by a
  human after the upload, Gate 2) is kept as it is.
- SquareFloor_1: the one new mesh, from its own seed (floor.py).

Nothing in zone01 is imported or changed. Running it twice gives identical files.
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))
sys.path.insert(0, str(HERE))

import floor  # noqa: E402
import meshkit as mk  # noqa: E402
import setkit as kit  # noqa: E402

SET = "deco01"
SOURCE_SET = "zone01"
SOURCE_DIR = HERE.parent / SOURCE_SET
UPLOAD_FILE = "upload-list.json"
ROLE = "decoration (edge of the zone and around the village square), not an obstacle"
DECO_KIND = "decoration"

# Issue #193, section Parts: the copied templates, in the order of the issue's table.
COPIES = [
    ("DecoTaennchen_1", "Taennchen_1"),
    ("DecoTaennchen_2", "Taennchen_2"),
    ("DecoLargeFir_1", "LargeFir_1"),
    ("DecoLargeFir_2", "LargeFir_2"),
    ("DecoSmallRock_1", "SmallRock_1"),
    ("DecoSmallRock_2", "SmallRock_2"),
    ("DecoRockBlock_1", "RockBlock_1"),
    ("DecoRockBlock_2", "RockBlock_2"),
]
# Not ready: the large firs are copied only after #170 (lights on LargeFir) is merged and its
# lit meshes are uploaded (Gate 2 of #170). Until then they are left out, so no unlit copy can
# reach the kit. Empty this when #170 is in zone01, then generate again.
NOT_READY = {
    "DecoLargeFir_1": "waits for #170 (lit LargeFir_1) merged and uploaded",
    "DecoLargeFir_2": "waits for #170 (lit LargeFir_2) merged and uploaded",
}

FLOOR_NAME = "SquareFloor_1"
FLOOR_SCALE_MIN = 0.74
FLOOR_ROLE = "look-only ground of the village square, under the three stations; not an obstacle, not a station"


def read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, value):
    """LF, ASCII, two spaces: the same bytes on every machine."""
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(json.dumps(value, indent=2, ensure_ascii=True) + "\n")


def copy_entry(name: str, source: dict) -> dict:
    """The source template under its new name. Every value that makes the look, the size and
    the collision stays; the boxes lose their tags and attributes (decoration, not obstacle)."""
    part = name.rsplit("_", 1)[0]
    boxes = []
    for box in source["boxes"]:
        copy = dict(box)
        copy["tags"] = []
        copy["attributes"] = {}
        boxes.append(copy)
    entry = {
        "template": name,
        "part": part,
        "role": f"{ROLE}; copy of {SOURCE_SET} {source['template']}",
        "kind": DECO_KIND,
        "source": {"set": SOURCE_SET, "template": source["template"]},
    }
    for key, value in source.items():
        if key not in ("template", "part", "role", "kind", "boxes"):
            entry[key] = value
    entry["boxes"] = boxes
    return entry


def floor_entry(out: Path, png: bytes) -> dict:
    mesh, tone, slabs = floor.build(floor.SEED)
    positions, normals, uvs, indices = floor.bake(mesh, tone)
    data = mk.write_glb(out / "glb" / f"{FLOOR_NAME}.glb", FLOOR_NAME, positions, normals, uvs, indices, png)
    mesh_size, mesh_centre = kit.mesh_bounds(positions)
    return {
        "template": FLOOR_NAME,
        "part": "SquareFloor",
        "role": FLOOR_ROLE,
        "kind": "floor",
        "zone": None,
        "variant": 1,
        "seed": floor.SEED,
        "mesh": f"glb/{FLOOR_NAME}.glb",
        "glbSha256": hashlib.sha256(data).hexdigest(),
        "triangles": int(len(indices)),
        "budget": floor.BUDGET,
        "height": floor.HEIGHT,
        "diameter": floor.DIAMETER,
        "meshSize": mesh_size,
        "meshCentre": mesh_centre,
        # Zone 1 places the floor at scale 0.74 (74 studs, ends at the scale's outer corners; owner
        # decision Marco 2026-12-16, #245). Scaling the uploaded mesh needs no new mesh or upload.
        "scaleMin": FLOOR_SCALE_MIN,
        "scaleMax": 1.0,
        # The slab pattern is colour only (no height difference): joints in rings and rays.
        "slabs": len(slabs),
        "jointRings": [floor.CENTRE_R] + [radius for radius, _, _, _ in floor.RINGS[:-1]],
        "jointRingSegments": [floor.CENTRE_SEGMENTS] + [count for _, count, _, _ in floor.RINGS[:-1]],
        "jointWidth": kit.r4(2 * floor.JOINT),
        # Look only: the ball and the character roll and walk on the snow ground below (owner
        # decision, Marco, 2026-12-15). CanQuery and CanTouch are off too, so the ball's ground
        # ray (RespectCanCollide off) passes through the foot to the snow ground and the ball
        # keeps growing on the square.
        "boxes": [
            {
                "name": "Foot",
                "primaryPart": True,
                "size": [floor.DIAMETER, floor.HEIGHT, floor.DIAMETER],
                "position": [0.0, kit.r4(floor.HEIGHT / 2), 0.0],
                "tags": [],
                "attributes": {},
                "canCollide": False,
                "canQuery": False,
                "canTouch": False,
            }
        ],
    }


def upload_list(path: Path, source_uploads: dict, ready: list[tuple[str, str]]) -> dict:
    """The copied entries from the source list, then every other entry already in this set's
    list (filled by a human) unchanged."""
    existing = read_json(path) if path.is_file() else {}
    copied = {name for name, _ in COPIES}
    result = {}
    for name, source in ready:
        if source not in source_uploads:
            raise SystemExit(f"{SOURCE_SET}/{UPLOAD_FILE} has no entry {source} to copy for {name}")
        result[name] = dict(source_uploads[source])
    for name, value in existing.items():
        if name not in copied:
            result[name] = value
    return result


def main():
    out, parts_path = kit.generator_arguments(__doc__, HERE)
    (out / "glb").mkdir(parents=True, exist_ok=True)
    png = mk.palette_png_bytes()
    (out / kit.PALETTE_FILE).write_bytes(png)

    source_parts = {entry["template"]: entry for entry in read_json(SOURCE_DIR / "parts.json")["templates"]}
    source_uploads = read_json(SOURCE_DIR / UPLOAD_FILE)
    ready = [(name, source) for name, source in COPIES if name not in NOT_READY]
    templates = []
    for name, source in ready:
        if source not in source_parts:
            raise SystemExit(f"{SOURCE_SET}/parts.json has no template {source} to copy for {name}")
        templates.append(copy_entry(name, source_parts[source]))
    templates.append(floor_entry(out, png))

    parts = {
        "kit": kit.KIT,
        "set": SET,
        "issues": [193],
        "units": kit.UNITS,
        "character": kit.CHARACTER,
        "texture": kit.texture_entry(kit.PALETTE_FILE, (mk.TEX_W, mk.TEX_H), png, mk.MATERIAL_NAMES),
        "notReady": [{"template": name, "source": source, "reason": NOT_READY[name]} for name, source in COPIES if name in NOT_READY],
        "templates": templates,
    }
    upload_path = HERE / UPLOAD_FILE
    uploads = upload_list(upload_path, source_uploads, ready)
    kit.write_parts(parts_path, parts, out)
    write_json(upload_path, uploads)
    print(f"wrote {upload_path.name}: {len(ready)} copied entries from {SOURCE_SET}, {len(uploads) - len(ready)} other")
    for item in parts["notReady"]:
        print(f"NOT READY: {item['template']} ({item['reason']})")


if __name__ == "__main__":
    main()
