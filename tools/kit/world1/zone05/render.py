"""Previews and gallery of set zone05 of the world1 kit (issue #151).

    python tools/kit/world1/zone05/render.py --out <same folder as zone05/generate.py --out>

Reads <out>/glb/*.glb and tools/kit/world1/zone05/parts.json. Writes
<out>/previews/<Template>.png (four views each) and <out>/gallery/*.png (templates next to the
reference sizes of the issue). Reference objects are plain grey/blue/tan stand-ins, not assets:
character 5 studs, ball at 40 % and 100 % of D(5) = 7.76 (3.10 and 7.76), one pet at 2.25 studs.
Every part is labelled with its height in studs and in C, so the Look review can set the final
sizes (plan F17, D2). The renderer itself is ../shared/gallery.py.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import gallery  # noqa: E402

PET = 2.25  # issue #151, section Gallery (plan F16)
BALL_START_SHARE = 0.4  # the ball starts a zone at 40 % of D(z)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize
SCALES = (1.0, 1.3)  # fixed parts with a scale range are shown at both ends
KNOCK_PARTS = ("ScreePile", "RockSpike", "EdelweissTuft")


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
    low = BALL_START_SHARE * d
    ball_colour = (200, 214, 255)
    figure = (gallery.character(c), f"character\nC = {c:.1f}")
    ball_low = (gallery.sphere(low / 2, ball_colour), f"ball 40 %\n{low:.2f}")
    ball_high = (gallery.sphere(d / 2, ball_colour), f"ball 100 %\n{d:.2f}")
    pet = (gallery.pet(PET), f"pet\n{PET:.2f}")
    refs = [figure, ball_low, ball_high, pet]
    yaw = 20.0

    def of(part):
        return [(name, it, e) for name, (it, e) in items.items() if e["part"] == part]

    def at(part, scale, turn=yaw, short=False, suffix=""):
        placed = []
        for name, it, e in of(part):
            h = e["height"] * scale
            label = f"{name} x{scale:g}{suffix}\nh {h:.2f} = {h / c:.2f} C"
            if e["kind"] == "knock-over":
                label = f"{name}\nh {h:.2f} = {h / c:.2f} C" + ("" if short else f", ball from {KNOCK_RATIO * h:.2f}")
            placed.append((it.placed(scale=scale, yaw=turn), label))
        return placed

    def ranged(part, turn=yaw):
        return [entry for scale in SCALES for entry in at(part, scale, turn)]

    def textured(it):
        return gallery.Item(it.positions, it.indices, it.normals, it.uvs, texture=texture)

    note = "Front view, orthographic: heights are exact. Dashed lines mark multiples of the character height C = 5. Grey/blue/tan = size references only."
    start = "Sizes are starting values (plan F17, D2): the Look review sets the final size and role of every part."
    # Narrow parts stand between wide ones, so their labels do not run into each other.
    narrow = [entry for part in KNOCK_PARTS for entry in at(part, 1.0, short=True)]
    wide = ranged("RockGroup", 0.0) + ranged("RockNeedle")
    all_parts = [figure, ball_low, pet, ball_high]
    for index, entry in enumerate(wide):
        all_parts += narrow[index : index + 1] + [entry]
    gallery.gallery_sheet(
        out / "gallery" / "01_all_parts_sizes.png",
        "world1 zone 5 (Felsgrat): all parts side by side; fixed parts with a scale range at scale 1 and 1.3",
        all_parts,
        character=c,
        texture=texture,
        levels=(0.1, 0.3, 0.5, 1.0, 1.1, 1.43, 2.0, 2.6),
        width=4400,
        height=1100,
        gap=1.4,
        note=note + " " + start,
    )
    gallery.gallery_sheet(
        out / "gallery" / "02_knock_over.png",
        f"world1 zone 5: knock-over parts next to the ball at {low:.2f} and {d:.2f} (scree pile 0.3 C, rock spike 0.5 C, edelweiss tuft 0.1 C)",
        [figure, pet, ball_low, ball_high] + [entry for part in KNOCK_PARTS for entry in at(part, 1.0)],
        character=c,
        texture=texture,
        levels=(0.1, 0.3, 0.5, 1.0),
        width=3000,
        gap=1.6,
        note=note + f" A knock-over part falls when the ball is at least 3 x its height; the largest ball of the zone is {d:.2f}.",
    )
    gallery.gallery_sheet(
        out / "gallery" / "03_rock_group.png",
        "world1 zone 5: RockGroup at scale 1 and 1.3 (1.1 C and 1.43 C, footprint about 1.25 x 1 x height), front (+Z)",
        [figure, ball_low, ball_high, pet] + ranged("RockGroup", 0.0),
        character=c,
        texture=texture,
        levels=(1.0, 1.1, 1.43),
        width=3000,
        note=note,
    )
    gallery.gallery_sheet(
        out / "gallery" / "04_rock_needle.png",
        "world1 zone 5: RockNeedle at scale 1 and 1.3 (2 C and 2.6 C), front (+Z) and turned by 90 deg",
        [figure, ball_low, ball_high, pet] + at("RockNeedle", 1.0, 0.0) + at("RockNeedle", 1.0, 90.0, suffix=" turned") + at("RockNeedle", 1.3, 0.0),
        character=c,
        texture=texture,
        levels=(1.0, 2.0, 2.6),
        width=3000,
        note=note,
    )
    overview = [(it.placed(yaw=yaw), name) for name, (it, e) in items.items()]
    gallery.gallery_sheet(
        out / "gallery" / "05_all_templates_look.png",
        "world1 zone 5: all 10 templates at scale 1 (look, camera from above)",
        refs + overview,
        character=c,
        texture=texture,
        width=3400,
        height=1100,
        pitch=25.0,
        note="Orthographic, camera pitch 25 deg (closer to the game camera). For the look; sizes are on sheets 01-04.",
    )
    small = [(it.placed(yaw=yaw), name) for part in KNOCK_PARTS for name, it, e in of(part)]
    gallery.gallery_sheet(
        out / "gallery" / "06_knock_over_look.png",
        f"world1 zone 5: the knock-over parts next to the ball at {low:.2f} and the pet (look, camera from above)",
        [ball_low, pet] + small,
        character=c,
        texture=texture,
        width=3000,
        height=1000,
        pitch=25.0,
        gap=0.8,
        note="Orthographic, camera pitch 25 deg. The edelweiss tuft is 0.5 studs high: this is how small it is beside the ball the zone starts with.",
    )
    panels = []
    for part in ("EdelweissTuft", "ScreePile", "RockSpike"):
        for name, it, e in of(part):
            panels.append((f"{name}: 3/4 from above", [textured(it)], 30.0, 35.0))
    for name, it, e in of("EdelweissTuft"):
        panels.append((f"{name}: from the front (+Z)", [textured(it)], 8.0, 0.0))
    for name, it, e in of("RockGroup"):
        panels.append((f"{name}: 3/4 from above", [textured(it)], 30.0, 35.0))
        panels.append((f"{name}: from above (front is at the bottom)", [textured(it)], 80.0, 0.0))
    for name, it, e in of("RockNeedle"):
        panels.append((f"{name}: 3/4 from above", [textured(it)], 25.0, 35.0))
        panels.append((f"{name}: from behind, 3/4 from above", [textured(it)], 25.0, 215.0))
    gallery.detail_sheet(
        out / "gallery" / "07_closeups.png",
        "world1 zone 5: close-ups",
        "Each panel is fitted to its part: sizes are not comparable here, see sheets 01-04.",
        panels,
        columns=4,
        tile=(700, 640),
    )
    print(f"wrote previews and gallery to {out}")


if __name__ == "__main__":
    main()
