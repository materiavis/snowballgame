"""Previews and gallery of set zone03 of the world1 kit (issue #145).

    python tools/kit/world1/zone03/render.py --out <same folder as zone03/generate.py --out>

Reads <out>/glb/*.glb and tools/kit/world1/zone03/parts.json. Writes
<out>/previews/<Template>.png (four views each) and <out>/gallery/*.png (templates next to the
reference sizes of the issue). Reference objects are plain grey/blue/tan stand-ins, not assets:
character 5 studs, ball at 40 % and 100 % of D(3) = 5.88 (2.35 and 5.88), one pet at 2.25 studs.
Fixed parts with a scale range at scale 1 and 1.3, knock-over parts next to the ball at both
sizes. Every part is labelled with its height in studs and in C, so the Look review can set the
final sizes (plan F17, D2). The renderer itself is ../shared/gallery.py.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import gallery  # noqa: E402

PET = 2.25  # issue #145, section Gallery (plan F16)
BALL_START_SHARE = 0.4  # the ball starts a zone at 40 % of D(z)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize
SCALES = (1.0, 1.3)  # fixed parts with a scale range are shown at both ends


def main():
    parts, out = gallery.render_arguments(__doc__, HERE)
    texture = Image.open(out / parts["texture"]["file"]).convert("RGB")
    items = {}
    for entry in parts["templates"]:
        item = gallery.load_item(out / entry["mesh"], texture=texture)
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

    def at(part, scale=1.0, turn=yaw):
        placed = []
        for name, it, e in of(part):
            h = e["height"] * scale
            label = f"{name} x{scale:g}\nh {h:.2f} = {h / c:.2f} C"
            if e["kind"] == "knock-over":
                label = f"{name}\nh {h:.2f} = {h / c:.2f} C\nball from {KNOCK_RATIO * h:.2f}"
            elif e["kind"] == "decoration":
                label = f"{name} (decoration)\nh {h:.2f} = {h / c:.2f} C"
            placed.append((it.placed(scale=scale, yaw=turn), label))
        return placed

    def ranged(part, turn=yaw):
        return [entry for scale in SCALES for entry in at(part, scale, turn)]

    note = "Front view, orthographic: heights are exact. Dashed lines mark multiples of the character height C = 5. Grey/blue/tan = size references only."
    start = "Sizes are starting values (plan F17, D2): the Look review sets the final size and role of every part."
    # Small parts stand between large ones, so their labels do not run into each other.
    small = at("HayBale") + at("WoodPile") + at("FencePiece", 1.0, 0.0)
    large = ranged("LargeWoodStack") + ranged("HayBarn")
    all_parts = [figure, ball_low, pet, ball_high]
    for index, entry in enumerate(large):
        all_parts += small[index : index + 1] + [entry]
    all_parts += small[len(large) :]
    gallery.gallery_sheet(
        out / "gallery" / "01_all_obstacles_sizes.png",
        "world1 zone 3 (Alphuette): all obstacles side by side; fixed parts with a scale range at scale 1 and 1.3 (AlpineHut: sheets 05-06)",
        all_parts,
        character=c,
        texture=texture,
        levels=(0.24, 0.3, 0.6, 1.0, 1.1, 1.43, 2.6, 3.38),
        width=5000,
        height=1150,
        gap=3.0,
        note=note + " " + start,
    )
    gallery.gallery_sheet(
        out / "gallery" / "02_knock_over.png",
        f"world1 zone 3: knock-over parts next to the ball at {low:.2f} and {d:.2f} (hay bale 0.24 C, wood pile 0.3 C)",
        refs + at("HayBale") + at("WoodPile"),
        character=c,
        texture=texture,
        levels=(0.24, 0.3, 1.0),
        width=2600,
        gap=1.2,
        note=note + f" A knock-over part falls when the ball is at least 3 x its height; the largest ball of the zone is {d:.2f}.",
    )
    gallery.gallery_sheet(
        out / "gallery" / "03_fence.png",
        "world1 zone 3: FencePiece (fixed, 0.6 C, no scale range), from the front and turned",
        refs + at("FencePiece", 1.0, 0.0) + at("FencePiece", 1.0, 35.0),
        character=c,
        texture=texture,
        levels=(0.6, 1.0),
        width=3200,
        height=900,
        note=note,
    )
    gallery.gallery_sheet(
        out / "gallery" / "04_barn_and_stack.png",
        "world1 zone 3: LargeWoodStack (1.1 C / 1.43 C) and HayBarn (2.6 C / 3.38 C) at scale 1 and 1.3",
        [figure, ball_low, ball_high] + ranged("LargeWoodStack") + ranged("HayBarn"),
        character=c,
        texture=texture,
        levels=(1.0, 1.1, 1.43, 2.6, 3.38),
        width=3600,
        height=1200,
        gap=1.4,
        note=note,
    )
    hut = items["AlpineHut_1"][1]
    roof, walls = hut["meshSize"], hut["boxes"][0]["size"]
    hut_note = f" Roof {roof[0]:.1f} x {roof[2]:.1f} studs, walls {walls[0]:.1f} x {walls[2]:.1f}."
    gallery.gallery_sheet(
        out / "gallery" / "05_alpine_hut.png",
        "world1 zone 3: AlpineHut (decoration, 4 C to the ridge, no scale range), from the front and turned",
        refs + at("AlpineHut", 1.0, 0.0) + at("AlpineHut", 1.0, 40.0),
        character=c,
        texture=texture,
        levels=(1.0, 2.0, 3.0, 4.0),
        width=3600,
        height=1300,
        gap=2.0,
        note=note + hut_note,
    )
    look = "Orthographic, camera pitch 25 deg (closer to the game camera). For the look; sizes are on sheets 01-05."
    gallery.gallery_sheet(
        out / "gallery" / "06_all_templates_look.png",
        "world1 zone 3: all 11 templates at scale 1 (look, camera from above)",
        refs + [(it.placed(yaw=yaw), name) for name, (it, e) in items.items()],
        character=c,
        texture=texture,
        width=4600,
        height=1400,
        pitch=25.0,
        gap=2.6,
        note=look,
    )
    low_parts = [(it.placed(yaw=yaw), name) for part in ("HayBale", "WoodPile", "FencePiece", "LargeWoodStack") for name, it, e in of(part)]
    gallery.gallery_sheet(
        out / "gallery" / "07_small_parts_look.png",
        "world1 zone 3: hay bale, wood pile, fence and wood stack at scale 1 (look, camera from above)",
        refs + low_parts,
        character=c,
        texture=texture,
        width=3600,
        height=1100,
        pitch=25.0,
        note=look,
    )
    panels = []
    for part in ("HayBale", "WoodPile"):
        for name, it, e in of(part):
            panels.append((f"{name}: 3/4 from above", [it], 30.0, 35.0))
    for name, it, e in of("FencePiece"):
        panels.append((f"{name}: 3/4 from above", [it], 25.0, 25.0))
    for name, it, e in of("LargeWoodStack"):
        panels.append((f"{name}: 3/4 from above", [it], 25.0, 30.0))
    for name, it, e in of("HayBarn"):
        panels.append((f"{name}: front (+Z) from above", [it], 20.0, 25.0))
        panels.append((f"{name}: back", [it], 20.0, 205.0))
    gallery.detail_sheet(
        out / "gallery" / "08_closeups.png",
        "world1 zone 3: close-ups of the obstacles",
        "Each panel is fitted to its part: sizes are not comparable here, see sheets 01-04.",
        panels,
        columns=4,
        tile=(760, 660),
    )
    (hut, hut_entry), = [(it, e) for _, it, e in of("AlpineHut")]
    door = hut_entry["door"]
    door_at = ((door["lo"][0] + door["hi"][0]) / 2, 5.0, door["hi"][2])
    gallery.detail_sheet(
        out / "gallery" / "09_alpine_hut_closeups.png",
        "AlpineHut_1 close-ups: front with door and balcony, both sides, back, roof from above",
        "Each panel is fitted to the hut or zooms in: sizes are on sheet 05.",
        [
            ("front (+Z), game-camera angle", [hut], 25.0, 20.0),
            ("door, windows and balcony", [hut], 12.0, 20.0, (door_at, 20.0)),
            ("right side (+X)", [hut], 20.0, -70.0),
            ("left side (-X) with chimney", [hut], 20.0, 70.0),
            ("back", [hut], 20.0, 200.0),
            ("roof from above", [hut], 60.0, 30.0),
        ],
        columns=3,
        tile=(1000, 760),
    )
    print(f"wrote previews and gallery to {out}")


if __name__ == "__main__":
    main()
