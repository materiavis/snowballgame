"""Previews and gallery of set zone10 of the world1 kit (issue #155).

    python tools/kit/world1/zone10/render.py --out <same folder as zone10/generate.py --out>

Reads <out>/glb/*.glb and tools/kit/world1/zone10/parts.json. Writes
<out>/previews/<Template>.png (four views each) and <out>/gallery/*.png (templates next to the
reference sizes of the issue). Reference objects are plain grey/blue/tan stand-ins, not assets:
character 5 studs, ball at 40 % and 100 % of D(10) = 12.46 (4.98 and 12.46), one pet at 2.25
studs. Fixed parts with a scale range at scale 1 and 1.3. Every part is labelled with its height
in studs and in C, so the Look review can set the final sizes (plan F17, D2). The WorldGate is
drawn half transparent as in the game (MeshPart Transparency 0.5) and, on the close-ups, also
opaque. The renderer itself is ../shared/gallery.py.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import gallery  # noqa: E402

PET = 2.25  # issue #155, section Gallery (plan F16)
BALL_START_SHARE = 0.4  # the ball starts a zone at 40 % of D(z)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize
SCALES = (1.0, 1.3)  # fixed parts with a scale range are shown at both ends


def main():
    parts, out = gallery.render_arguments(__doc__, HERE)
    texture = Image.open(out / parts["texture"]["file"]).convert("RGB")
    gate_texture = Image.open(out / parts["gateTexture"]["file"]).convert("RGB")
    items = {}
    for entry in parts["templates"]:
        own = gate_texture if entry.get("texture") == parts["gateTexture"]["file"] else texture
        alpha = 1.0 - (entry.get("meshTransparency") or 0.0)
        item = gallery.load_item(out / entry["mesh"], texture=own, alpha=alpha)
        items[entry["template"]] = (item, entry)
        info = f"seed {entry['seed']}   {entry['triangles']}/{entry['budget']} tris   size {entry['meshSize']} studs"
        gallery.preview(out / "previews" / f"{entry['template']}.png", entry["template"], item.opaque(), info, own)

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

    def at(part, scale, turn=yaw):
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
    small = at("Cairn", 1.0) + at("RimeRock", 1.0) + at("SummitBookBox", 1.0)
    large = ranged("SummitCrag") + ranged("RimeTower") + at("SummitCross", 1.0, 0.0)
    all_parts = [figure, ball_low, pet, ball_high]
    for index, entry in enumerate(large):
        all_parts += small[index : index + 1] + [entry]
    all_parts += small[len(large) :]
    gallery.gallery_sheet(
        out / "gallery" / "01_all_parts_sizes.png",
        "world1 zone 10 (Gipfel): all parts side by side; fixed parts with a scale range at scale 1 and 1.3 (WorldGate: sheets 05-06)",
        all_parts,
        character=c,
        texture=texture,
        levels=(0.55, 0.7, 1.0, 2.0, 2.4, 3.0, 3.9),
        width=3800,
        height=1300,
        gap=1.6,
        note=note + " " + start,
    )
    gallery.gallery_sheet(
        out / "gallery" / "02_knock_over.png",
        f"world1 zone 10: knock-over parts next to the ball at {low:.2f} and {d:.2f} (cairn 0.55 C, rime rock 0.6 C, summit book box 0.7 C)",
        refs + at("Cairn", 1.0) + at("RimeRock", 1.0) + at("SummitBookBox", 1.0, 0.0),
        character=c,
        texture=texture,
        levels=(0.55, 0.6, 0.7, 1.0),
        width=3000,
        note=note + f" A knock-over part falls when the ball is at least 3 x its height; the largest ball of the zone is {d:.2f}.",
    )
    gallery.gallery_sheet(
        out / "gallery" / "03_crag_and_tower.png",
        "world1 zone 10: SummitCrag (2.4 C / 3.12 C) and RimeTower (3 C / 3.9 C) at scale 1 and 1.3",
        [figure, ball_low, ball_high] + ranged("SummitCrag") + ranged("RimeTower"),
        character=c,
        texture=texture,
        levels=(1.0, 2.4, 3.0, 3.12, 3.9),
        width=3200,
        height=1200,
        note=note,
    )
    gallery.gallery_sheet(
        out / "gallery" / "04_summit_cross.png",
        "world1 zone 10: SummitCross (decoration, 2.5 C, no scale range), from the front and turned",
        [figure, ball_low, ball_high, pet] + at("SummitCross", 1.0, 0.0) + at("SummitCross", 1.0, 40.0),
        character=c,
        texture=texture,
        levels=(1.0, 2.0, 2.5),
        width=2400,
        height=1100,
        note=note,
    )
    (gate, gate_entry), = [(it, e) for _, it, e in of("WorldGate")]
    w, h, dd = gate_entry["size"]
    gate_label = f"WorldGate_1\n{w:g} x {dd:g} x {h:g} (W x D x H)"
    gallery.gallery_sheet(
        out / "gallery" / "05_world_gate_full.png",
        "world1 zone 10: WorldGate_1, 150 x 2 x 20 like the barrier, half transparent (MeshPart Transparency 0.5), whole width",
        refs + [(gate, gate_label)],
        character=c,
        levels=(1.0, 4.0),
        width=3400,
        height=800,
        note=note + " The sign 'New world coming soon' is code, not mesh.",
    )
    centre = gate.cropped(-32.0, 32.0)
    gallery.gallery_sheet(
        out / "gallery" / "05b_world_gate_centre.png",
        "world1 zone 10: WorldGate_1, middle part (x from -32 to 32) with the gate, next to the references, half transparent as in the game",
        refs + [(centre, "WorldGate_1, middle\n(cut at x = +-32)")],
        character=c,
        levels=(1.0, 2.0, 3.4, 4.0),
        width=3000,
        height=1100,
        note=note + " Opening 21 wide, 17 high in the middle.",
    )
    look_note = "Orthographic, camera pitch 28 deg (close to the game camera). For the look; sizes are on the front-view sheets."
    gallery.gallery_sheet(
        out / "gallery" / "06_world_gate_look_game_camera.png",
        "world1 zone 10: WorldGate_1, middle part, from the game-camera angle, half transparent as in the game",
        [figure, ball_high, pet, (centre.placed(yaw=10.0), "WorldGate_1 (middle, cut at x = +-32)")],
        character=c,
        width=3000,
        height=1300,
        pitch=28.0,
        note=look_note,
        gap=2.0,
    )
    overview = [(it.placed(yaw=yaw), name) for name, (it, e) in items.items() if e["part"] != "WorldGate"]
    gallery.gallery_sheet(
        out / "gallery" / "07_all_templates_look.png",
        "world1 zone 10: all 11 obstacle and decoration templates at scale 1 (look, camera from above)",
        refs + overview,
        character=c,
        texture=texture,
        width=3800,
        height=1300,
        pitch=25.0,
        note="Orthographic, camera pitch 25 deg (closer to the game camera). For the look; sizes are on sheets 01-04.",
    )
    panels = []
    for name, it, e in of("SummitBookBox"):
        panels.append((f"{name}: box from the front (+Z)", [it], 8.0, 0.0, ((0.0, 3.0, 0.0), 2.4)))
    for part in ("Cairn", "RimeRock"):
        for name, it, e in of(part):
            panels.append((f"{name}: 3/4 from above", [it], 30.0, 35.0))
    for name, it, e in of("SummitCross"):
        panels.append((f"{name}: arms with snow and rime", [it], 10.0, 25.0, ((0.0, 9.6, 0.0), 6.5)))
        panels.append((f"{name}: from the side (+X)", [it], 6.0, -90.0))
    for part in ("SummitCrag", "RimeTower"):
        for name, it, e in of(part):
            panels.append((f"{name}: 3/4 from above", [it], 30.0, 35.0))
    gallery.detail_sheet(
        out / "gallery" / "08_closeups.png",
        "world1 zone 10: close-ups (summit book box front, cairn, rime rock, summit cross, crag, tower)",
        "Each panel is fitted to its part: sizes are not comparable here, see sheets 01-04.",
        panels,
        columns=4,
        tile=(760, 660),
    )
    solid = gate.opaque()
    arch, side_part, foot = ((0.0, 10.0, 0.0), 32.0), ((-40.0, 7.0, 0.0), 34.0), ((14.0, 4.0, 0.0), 14.0)
    gallery.detail_sheet(
        out / "gallery" / "09_world_gate_closeups.png",
        "WorldGate_1 close-ups: ice arch with gold keystone and star, glowing portal with a swirl, curtain with ice crystals and snowflakes",
        "Upper row: half transparent as in the game (Transparency 0.5). Lower row: the same views drawn opaque, to judge the shapes.",
        [
            ("gate in the middle", [gate], 6.0, 10.0, arch),
            ("curtain and ice crystals", [gate], 6.0, 10.0, side_part),
            ("pillar foot with drift", [gate], 12.0, 30.0, foot),
            ("gate (opaque)", [solid], 6.0, 10.0, arch),
            ("curtain and ice crystals (opaque)", [solid], 6.0, 10.0, side_part),
            ("pillar foot (opaque)", [solid], 12.0, 30.0, foot),
        ],
        columns=3,
        tile=(1000, 700),
    )
    print(f"wrote previews and gallery to {out}")


if __name__ == "__main__":
    main()
