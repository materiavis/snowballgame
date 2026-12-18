"""Previews and gallery of set zone06 of the world1 kit (issue #146).

    python tools/kit/world1/zone06/render.py --out <same folder as zone06/generate.py --out>

Reads <out>/glb/*.glb and tools/kit/world1/zone06/parts.json. Writes
<out>/previews/<Template>.png (four views each) and <out>/gallery/*.png (templates next to the
reference sizes of the issue). Reference objects are plain grey/blue/tan stand-ins, not assets:
character 5 studs, ball at 40 % and 100 % of D(6) = 8.70 (3.48 and 8.70), one pet at 2.25 studs.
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

PET = 2.25  # issue #146, section Gallery (plan F16)
BALL_START_SHARE = 0.4  # the ball starts a zone at 40 % of D(z)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize
SCALES = (1.0, 1.3)  # fixed parts with a scale range are shown at both ends
NOTE = "Front view, orthographic: heights are exact. Dashed lines mark multiples of the character height C = 5. Grey/blue/tan = size references only."
START = "Sizes are starting values (plan F17, D2): the Look review sets the final size and role of every part."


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

    def at(part, scale=1.0, turn=yaw, view="", knock=False):
        """The templates of a part, turned and scaled, with their label. `knock` adds the ball
        size a knock-over part falls at."""
        placed = []
        for name, it, e in of(part):
            h = e["height"] * scale
            label = f"{name} x{scale:g}{view}\nh {h:.2f} = {h / c:.2f} C"
            if e["scaleMin"] is None:
                label = f"{name}{view}\nh {h:.2f} = {h / c:.2f} C"
            if knock:
                label += f", ball from {KNOCK_RATIO * h:.2f}"
            placed.append((it.placed(scale=scale, yaw=turn), label))
        return placed

    def ranged(part, turn=yaw):
        return [entry for scale in SCALES for entry in at(part, scale, turn)]

    def side(part, scale):
        """From the side: the front (+Z) points to the right, the label gives the length."""
        placed = []
        for name, it, e in of(part):
            h, length = e["height"] * scale, e["meshSize"][2] * scale
            label = f"{name} x{scale:g}, side\nh {h:.2f} = {h / c:.2f} C, long {length:.2f} = {length / c:.2f} C"
            placed.append((it.placed(scale=scale, yaw=90.0), label))
        return placed

    # Small parts stand together: between the machines their labels would lie on the machines.
    small = at("SkiPole") + at("SnowHeap") + at("SkisInSnow")
    large = ranged("SnowCannon") + ranged("SnowGroomer", 35.0) + at("LiftMast")
    all_parts = [figure, ball_low, pet, ball_high] + small + large
    gallery.gallery_sheet(
        out / "gallery" / "01_all_parts_sizes.png",
        "world1 zone 6 (Skipiste): all parts side by side; fixed parts with a scale range at scale 1 and 1.3",
        all_parts,
        character=c,
        texture=texture,
        levels=(0.5, 1.0, 1.5, 2.0, 2.6, 4.0),
        width=4000,
        height=940,
        gap=2.4,
        note=NOTE + " " + START,
    )
    gallery.gallery_sheet(
        out / "gallery" / "02_knock_over.png",
        f"world1 zone 6: knock-over parts next to the ball at {low:.2f} and {d:.2f} (pole 0.56 C, snow heap 0.4 C)",
        [figure, ball_low, ball_high, pet] + at("SkiPole", knock=True) + at("SnowHeap", knock=True),
        character=c,
        texture=texture,
        levels=(0.4, 0.56, 1.0),
        gap=1.8,
        note=NOTE + f" A knock-over part falls when the ball is at least 3 x its height; the largest ball of the zone is {d:.2f}.",
    )
    gallery.gallery_sheet(
        out / "gallery" / "03_skis.png",
        "world1 zone 6: SkisInSnow (0.9 C, fixed, no scale range)",
        [figure, ball_low, pet] + at("SkisInSnow", turn=0.0, view=", front") + at("SkisInSnow", turn=60.0, view=", turned 60 deg"),
        character=c,
        texture=texture,
        levels=(0.9, 1.0),
        width=1900,
        note=NOTE + " Each pair from the front and turned by 60 deg.",
    )
    gallery.gallery_sheet(
        out / "gallery" / "04_snow_cannon.png",
        "world1 zone 6: SnowCannon at scale 1 and 1.3 (2 C and 2.6 C), and each from the side at scale 1",
        [figure, ball_low, ball_high] + ranged("SnowCannon") + at("SnowCannon", turn=90.0, view=", side"),
        character=c,
        texture=texture,
        levels=(1.0, 2.0, 2.6),
        width=3000,
        note=NOTE + " Side view: the front (+Z) points to the right.",
    )
    gallery.gallery_sheet(
        out / "gallery" / "05_snow_groomer.png",
        "world1 zone 6: SnowGroomer from the front and from the side, at scale 1 and 1.3 (1.5 C and 1.95 C high, 2.6 C and 3.38 C long)",
        [figure, ball_low, ball_high] + at("SnowGroomer", turn=0.0, view=", front") + side("SnowGroomer", 1.0) + side("SnowGroomer", 1.3),
        character=c,
        texture=texture,
        levels=(1.0, 1.5, 1.95),
        width=4000,
        height=820,
        gap=1.8,
        note=NOTE + " Side view: the front (+Z, the blade) points to the right.",
    )
    gallery.gallery_sheet(
        out / "gallery" / "06_lift_mast.png",
        "world1 zone 6: LiftMast (4 C, decoration, no scale range) from the front, turned and from the side",
        refs + at("LiftMast", turn=0.0, view=", front") + at("LiftMast", turn=35.0, view=", turned 35 deg") + at("LiftMast", turn=90.0, view=", side"),
        character=c,
        texture=texture,
        levels=(1.0, 2.0, 3.0, 4.0),
        width=2200,
        height=1300,
        gap=1.8,
        note=NOTE + " The rope would run along Z (front to back); the mast carries no rope and no chair.",
    )
    overview = [(it.placed(yaw=25.0), name) for name, (it, e) in items.items()]
    gallery.gallery_sheet(
        out / "gallery" / "07_all_templates_look.png",
        "world1 zone 6: all 11 templates at scale 1 (look, camera from above)",
        refs + overview,
        character=c,
        texture=texture,
        width=4000,
        height=1250,
        pitch=25.0,
        gap=1.4,
        note="Orthographic, camera pitch 25 deg (closer to the game camera). For the look; sizes are on sheets 01-06.",
    )

    def textured(group):
        return [gallery.Item(i.positions, i.indices, i.normals, i.uvs, texture=texture) for i in group]

    panels = []
    for part in ("SkiPole", "SnowHeap", "SkisInSnow"):
        for name, it, e in of(part):
            panels.append((f"{name}: 3/4 from above", textured([it]), 28.0, 30.0))
    panels = panels[:2] + [(f"{name}: front", textured([it]), 5.0, 0.0) for name, it, e in of("SkiPole")] + panels[2:]
    gallery.detail_sheet(
        out / "gallery" / "08_closeups_small_parts.png",
        "world1 zone 6: close-ups of the small parts",
        "Each panel is fitted to its part: sizes are not comparable here, see sheets 01-03.",
        panels,
        columns=4,
        tile=(700, 640),
    )
    panels = []
    for name, it, e in of("SnowCannon"):
        panels.append((f"{name}: front, from above", textured([it]), 22.0, 30.0))
        panels.append((f"{name}: back", textured([it]), 22.0, 210.0))
    for name, it, e in of("SnowGroomer"):
        panels.append((f"{name}: front, from above", textured([it]), 28.0, 35.0))
        panels.append((f"{name}: back, from above", textured([it]), 28.0, 215.0))
    for name, it, e in of("SnowGroomer"):
        panels.append((f"{name}: side (+X), the front is on the left", textured([it]), 6.0, -90.0))
        panels.append((f"{name}: top", textured([it]), 89.0, 0.0))
    for name, it, e in of("LiftMast"):
        head = 0.85 * e["height"]
        panels.append((f"{name}: whole mast, from above", textured([it]), 20.0, 30.0))
        panels.append((f"{name}: head from the front", textured([it]), 8.0, 20.0, ((0.0, head, 0.0), 12.0)))
        panels.append((f"{name}: head from behind (walkway and rail)", textured([it]), 20.0, 200.0, ((0.0, head, 0.0), 12.0)))
        panels.append((f"{name}: foot (footing, crash pad, ladder)", textured([it]), 15.0, 30.0, ((0.0, 0.15 * e["height"], 0.0), 9.0)))
    gallery.detail_sheet(
        out / "gallery" / "09_closeups_machines.png",
        "world1 zone 6: close-ups of the snow cannon, the snow groomer and the lift mast",
        "Each panel is fitted to its part: sizes are not comparable here, see sheets 01 and 04-06.",
        panels,
        columns=4,
        tile=(760, 660),
    )
    print(f"wrote previews and gallery to {out}")


if __name__ == "__main__":
    main()
