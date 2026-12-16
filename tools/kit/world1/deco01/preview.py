"""Preview of the village square: SquareFloor_1 with the three stations standing on it
(issue #193, Look review round 2). For the owner's first look, before the gallery review.

    python tools/kit/world1/deco01/preview.py --out <folder of deco01/generate.py> --stations <folder of stations/generate.py>

Reads <out>/glb/SquareFloor_1.glb and the station meshes <stations>/glb/*.glb with their own
palette. It only reads them: every station .glb must have the sha256 that
tools/kit/world1/stations/parts.json records, so the picture shows the meshes of the kit and
nothing else. Writes <out>/preview/*.png.

Where the stations stand: kit plan D3 (docs/kits/welt1-plan.md), relative to the middle of the
square, each with its front to the middle. A template is placed as the world-builder does it
(tools/world/Builder.luau: turned by `rotation` degrees about Y, then moved), and the mesh
stands in its template as the generator built it (front +Z): the kit turns each mesh back by
the half turn Roblox's importer adds (plan D4, #192), so mesh and boxes agree. The floor lies
unturned (rotation 0). Character (5 studs) and ball (4 studs) are plain stand-ins, the ground is
the flat colour of the snow ground of zone 1; Roblox's own lighting is not simulated.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))
sys.path.insert(0, str(HERE))

import gallery  # noqa: E402
import meshkit as mk  # noqa: E402
import render as sheets  # noqa: E402

STATION_PARTS = HERE.parent / "stations" / "parts.json"
# Plan D3: template, (x, z) from the middle of the square, rotation in degrees.
STATIONS = [
    ("Scale_1", (0.0, -28.0), 0.0),
    ("UpgradeStand_1", (-24.0, 14.0), 120.0),
    ("EggStation_1", (24.0, 14.0), 240.0),
]
FLOOR_ROTATION = 0.0


def station_items(folder: Path) -> list:
    """The three station meshes, placed as in zone 1. Stops when a mesh is not the kit's."""
    parts = json.loads(STATION_PARTS.read_text(encoding="utf-8"))
    entries = {entry["template"]: entry for entry in parts["templates"]}
    palette = folder / parts["texture"]["file"]
    if hashlib.sha256(palette.read_bytes()).hexdigest() != parts["texture"]["sha256"]:
        raise SystemExit(f"{palette} is not the station palette of stations/parts.json")
    texture = Image.open(palette).convert("RGB")
    items = []
    for name, (x, z), rotation in STATIONS:
        entry = entries[name]
        path = folder / entry["mesh"]
        if hashlib.sha256(path.read_bytes()).hexdigest() != entry["glbSha256"]:
            raise SystemExit(f"{path} is not the mesh of stations/parts.json (sha256 differs)")
        # Front to the middle of the square: the template's front is +Z, turned like the
        # world-builder turns it (CFrame.Angles(0, rotation, 0) is the matrix mk.rot_y).
        front = mk.rot_y(rotation) @ np.array([0.0, 0.0, 1.0])
        to_middle = -np.array([x, 0.0, z]) / np.hypot(x, z)
        if front @ to_middle < 0.999:
            raise SystemExit(f"{name}: rotation {rotation} does not turn its front to the middle of the square")
        item = gallery.load_item(path, texture=texture, alpha=1.0 - (entry.get("meshTransparency") or 0.0))
        items.append(item.placed(yaw=rotation, offset=(x, 0.0, z)))
    return items


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, help="folder written by deco01/generate.py")
    parser.add_argument("--stations", required=True, help="folder written by stations/generate.py (read only)")
    parser.add_argument("--parts", default=str(HERE / "parts.json"))
    args = parser.parse_args()
    out = Path(args.out).resolve()
    parts = json.loads(Path(args.parts).read_text(encoding="utf-8"))
    (out / "preview").mkdir(exist_ok=True)

    texture = Image.open(out / parts["texture"]["file"]).convert("RGB")
    entry = next(e for e in parts["templates"] if e["template"] == sheets.FLOOR)
    floor = sheets.floor_item(out, entry, texture).placed(yaw=FLOOR_ROTATION)
    stations = station_items(Path(args.stations).resolve())
    size = entry["meshSize"]
    where = "Plan D3, fronts to the middle: Scale_1 (0, -28), UpgradeStand_1 (-24, 14), EggStation_1 (24, 14)"
    stand_ins = "Grey figure = character 5 studs, blue ball = 4 studs (stand-ins)."

    def save(image, name, title, note):
        sheets.captioned(image, title, note).save(out / "preview" / name, format="PNG", optimize=False, compress_level=9)

    # 1: from above, front (+Z, the side of the start) at the bottom.
    scene = [sheets.ground_item(64.0), floor] + stations + sheets.references((0.0, 0.0, 4.0))
    image, _, _ = gallery.render(scene, 1800, 1800, pitch=90.0, pixels_per_stud=1800 / 124, centre=(0.0, 0.0), texture=texture)
    save(
        image,
        "01_square_top.png",
        f"Village square preview: {sheets.FLOOR} ({size[0]:g} studs across) with the three stations, from above",
        f"Top view, +Z (start side) at the bottom. {where}. {stand_ins}",
    )

    # 2 and 3: the normal game camera (13 studs up, 19 behind the character, field of view 70).
    w, h = 2000, 1250
    small = sheets.subdivided(floor, sheets.PERSPECTIVE_EDGE)
    views = [
        ("02_square_game_camera.png", "walking up to the square from the start side", 59.0, 22.0),
        ("03_square_game_camera_on_plate.png", "standing on the plate, between the middle and the front edge", 30.0, -10.0),
    ]
    for name, text, figure_z, target_z in views:
        eye, target = (0.0, 13.0, figure_z + 19.0), (0.0, 0.0, target_z)
        scene = (
            # Only what lies in front of the camera: the plate reaches behind it in the second view.
            [sheets.ground_item(190.0, near_z=eye[2] - 6.0), small.clipped((-1e9, -1e9, -1e9), (1e9, 1e9, eye[2] - 6.0))]
            + stations
            + [gallery.character(5.0).placed(offset=(-1.5, 0.0, figure_z)), gallery.sphere(sheets.BALL / 2, sheets.BALL_COLOUR).placed(offset=(-1.5, 0.0, figure_z - 5.5))]
        )
        image, _, _ = gallery.render(sheets.perspective(scene, eye, target, w, h), w, h, pitch=0.0, pixels_per_stud=1.0, centre=(0.0, 0.0), texture=texture)
        save(
            image,
            name,
            f"Village square preview: {sheets.FLOOR} with the three stations, game camera, {text}",
            f"Perspective, field of view 70 deg, camera 13 studs up and 19 behind the character. Left: UpgradeStand_1, back: Scale_1, right: EggStation_1. {stand_ins}",
        )
    print(f"wrote 3 preview sheets to {out / 'preview'}")


if __name__ == "__main__":
    main()
