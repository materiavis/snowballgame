"""Previews and gallery of set zone01 of the world1 kit (issue #142).

    python tools/kit/world1/zone01/render.py --out <same folder as zone01/generate.py --out>

Reads <out>/glb/*.glb and tools/kit/world1/zone01/parts.json. Writes
<out>/previews/<Template>.png (four views each) and <out>/gallery/*.png (templates next to the
reference sizes of the issue). Reference objects are plain grey/blue stand-ins, not assets:
character 5 studs, ball at 40 % and 100 % of D(1) = 4.00, a pet at 2.7 and 3.9 studs. The
renderer itself is ../shared/gallery.py.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import gallery  # noqa: E402

TRANSITION_HEIGHT = 7.41  # H(2), plan section 3: large parts may stand in zone 2 at least this high


def main():
    parts, out = gallery.render_arguments(__doc__, HERE)
    texture = Image.open(out / parts["texture"]["file"]).convert("RGB")
    items = {}
    for entry in parts["templates"]:
        item = gallery.load_item(out / entry["mesh"])
        items[entry["template"]] = (item, entry)
        info = f"seed {entry['seed']}   {entry['triangles']}/{entry['budget']} tris   size {entry['meshSize']} studs"
        gallery.preview(out / "previews" / f"{entry['template']}.png", entry["template"], item, info, texture)

    c = parts["character"]
    d = parts["ballMaxD"]
    ball_colour = (200, 214, 255)
    figure = (gallery.character(c), f"character\nC = {c:.1f}")
    ball_low = (gallery.sphere(0.4 * d / 2, ball_colour), f"ball 40 %\n{0.4 * d:.1f}")
    ball_high = (gallery.sphere(d / 2, ball_colour), f"ball 100 %\n{d:.1f}")
    pets = [(gallery.pet(2.7), "pet\n2.7"), (gallery.pet(3.9), "pet\n3.9")]
    refs = [figure, ball_low, ball_high] + pets
    yaw = 20.0

    def of(part):
        return [(name, it, e) for name, (it, e) in items.items() if e["part"] == part]

    def at(part, scale, suffix=""):
        placed = []
        for name, it, e in of(part):
            h = e["height"] * scale
            placed.append((it.placed(scale=scale, yaw=yaw), f"{name} x{scale:g}{suffix}\nh {h:.2f} = {h / c:.2f} C"))
        return placed

    note = "Front view, orthographic: heights are exact. Dashed lines mark multiples of the character height C = 5. Grey/blue/tan = size references only."
    gallery.gallery_sheet(
        out / "gallery" / "01_firs.png",
        "world1 zone 1: firs at scale 1 and 1.3 (smallest 0.8 C, largest at most 2 C)",
        [figure, ball_high] + at("Taennchen", 1.0) + at("Taennchen", 1.3) + at("LargeFir", 1.0) + at("LargeFir", 1.3),
        character=c,
        texture=texture,
        levels=(0.8, 1.0, 1.5, 2.0),
        note=note,
    )
    rock_transition = TRANSITION_HEIGHT / of("RockBlock")[0][2]["height"]
    rock_transition = math.ceil(rock_transition * 100) / 100  # issue #142: RockBlock scale >= 1.29
    gallery.gallery_sheet(
        out / "gallery" / "02_small_rocks.png",
        "world1 zone 1: SmallRock at scale 1 and 1.3 (smallest stone 0.4 C)",
        [figure, ball_low, ball_high] + at("SmallRock", 1.0) + at("SmallRock", 1.3),
        character=c,
        texture=texture,
        levels=(0.4, 1.0),
        width=1800,
        note=note,
    )
    gallery.gallery_sheet(
        out / "gallery" / "02b_rock_blocks.png",
        "world1 zone 1: RockBlock at scale 1 and 1.3 (largest stone at most 1.5 C)",
        [figure, ball_high] + at("RockBlock", 1.0) + at("RockBlock", 1.3),
        character=c,
        texture=texture,
        levels=(1.0, 1.5),
        note=note,
    )
    gallery.gallery_sheet(
        out / "gallery" / "03_signposts.png",
        "world1 zone 1: signposts (0.8 C; post 0 to 0.5 C, signs 0.5 to 0.8 C, one sign size)",
        [figure] + pets + at("Signpost", 1.0),
        character=c,
        texture=texture,
        levels=(0.5, 0.8, 1.0),
        width=1800,
        note=note,
    )
    gallery.gallery_sheet(
        out / "gallery" / "04_knock_over.png",
        "world1 zone 1: knock-over parts next to the ball at 1.6 and 4.0 (pebble 0.2 C, pine cone 0.1 C)",
        [figure, ball_low, ball_high] + at("Pebble", 1.0) + at("PineCone", 1.0),
        character=c,
        texture=texture,
        levels=(0.1, 0.2, 1.0),
        gap=0.6,
        width=1800,
        note=note,
    )
    gallery.gallery_sheet(
        out / "gallery" / "05_large_transition.png",
        "world1: LargeFir and RockBlock at the zone-2 transition height 7.41",
        [figure, ball_high]
        + at("LargeFir", 1.0, " (7.69 >= 7.41 already at scale 1)")
        + at("RockBlock", rock_transition, " (zone 2)"),
        character=c,
        texture=texture,
        levels=(1.0, 1.5),
        width=1800,
        note="Front view. LargeFir cannot go below scale 1 (7.69), so scale 1 already meets the 7.41 transition. RockBlock needs scale "
        + f"{rock_transition:g}.",
    )
    overview = [(it.placed(yaw=yaw), name) for name, (it, e) in items.items()]
    gallery.gallery_sheet(
        out / "gallery" / "06_all_templates_look.png",
        "world1 zone 1: all 14 templates at scale 1 (look, camera from above)",
        refs + overview,
        character=c,
        texture=texture,
        width=2600,
        pitch=25.0,
        note="Orthographic, camera pitch 25 deg (closer to the game camera). For the look; sizes are on sheets 01-05.",
    )
    print(f"wrote previews and gallery to {out}")


if __name__ == "__main__":
    main()
