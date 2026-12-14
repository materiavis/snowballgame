"""Previews and gallery of set stations of the world1 kit (issue #144).

    python tools/kit/world1/stations/render.py --out <same folder as stations/generate.py --out>

Reads <out>/glb/*.glb and tools/kit/world1/stations/parts.json. Writes
<out>/previews/<Template>.png (four views each) and <out>/gallery/*.png: the stations next to the
reference sizes of the issue. Reference objects are plain grey/blue stand-ins, not assets:
character 5 studs, the ball at 100 % of D(1) and D(10) and one pet 2.25 studs high. The sheets of
the round after the Look review of 2026-12-12 are named r2_*.png. The renderer itself is
../shared/gallery.py.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import gallery  # noqa: E402

# Issue #144, section Gallery: the stations next to the character and the ball at 100 % of D(z)
# for zone 1 and zone 10 (concept 7.3: D(1) = 4.00, D(10) = 12.50).
BALL_Z01, BALL_Z10 = 4.00, 12.50
ROUND = "r2_"  # gallery sheets of the round after the Look review of 2026-12-12
EGG_OUTLINE = (2.5, 3.5, 2.5)  # Egg1_1 of kit `eggs` (#174): width x height x depth
PET_HEIGHT = 2.25


def render_stations(parts, out: Path):
    """Previews and gallery sheets of the issue #144 templates (stations and the marker)."""
    c = parts["character"]
    station_tex = Image.open(out / parts["texture"]["file"]).convert("RGB")
    entries = parts["templates"]
    items = {}
    for entry in entries:
        if entry["mesh"] is None:
            continue
        alpha = 1.0 - (entry.get("meshTransparency") or 0.0)
        item = gallery.load_item(out / entry["mesh"], texture=station_tex, alpha=alpha)
        items[entry["part"]] = (item, entry)
        w, h, d = entry["size"]
        info = f"seed {entry['seed']}   {entry['triangles']}/{entry['budget']} tris   {w:g} x {d:g} x {h:g} studs (W x D x H)"
        gallery.preview(out / "previews" / f"{entry['template']}.png", entry["template"], item, info, station_tex)

    figure = (gallery.character(c), f"character\nC = {c:.1f}")
    ball_colour = (200, 214, 255)
    ball_1 = (gallery.sphere(BALL_Z01 / 2, ball_colour), f"ball 100 % Z01\nD = {BALL_Z01:.2f}")
    ball_10 = (gallery.sphere(BALL_Z10 / 2, ball_colour), f"ball 100 % Z10\nD = {BALL_Z10:.2f}")
    pet_ref = (gallery.pet(PET_HEIGHT), f"pet\n{PET_HEIGHT:g}")
    refs = [figure, ball_1, ball_10, pet_ref]

    def label(part, extra=""):
        _, e = items[part]
        w, h, d = e["size"]
        return f"{e['template']}\n{w:g} x {d:g} x {h:g}{extra}"

    scale, scale_entry = items["Scale"]
    stand, _ = items["UpgradeStand"]
    egg, egg_entry = items["EggStation"]
    barrier, _ = items["Barrier"]
    seat = next(a for a in egg_entry["attachments"] if a["name"] == "EggSeat")["worldPosition"]
    anchor = next(a for a in egg_entry["attachments"] if a["name"] == "LabelAnchor")["worldPosition"]
    outline = gallery.outline_item(EGG_OUTLINE, (120, 60, 170)).placed(offset=seat)
    egg_group = [egg, outline]
    ew, eh, ed = EGG_OUTLINE
    egg_label = f"EggStation_1\n4 x 4 x 2.5\noutline: Egg1 (#174)\n{ew:g} x {ed:g} x {eh:g} on EggSeat\n(y {seat[1]:g}, top {seat[1] + eh:g})\nLabelAnchor y {anchor[1]:g}"

    marker = next(e for e in entries if e["part"] == "FindPointMarker")
    foot = next(b for b in marker["boxes"] if b["primaryPart"])
    marker_item = (gallery.box_item(foot["size"], (250, 204, 60)), "FindPointMarker_1\nfoot 1 x 1 x 0.2\n(invisible in game)")
    note = "Front view, orthographic: heights are exact. Dashed lines mark multiples of the character height C = 5. Grey/blue/tan = size references only. Purple outline = the egg of kit eggs (#174), not part of this kit."
    gallery.gallery_sheet(
        out / "gallery" / f"{ROUND}07_stations_sizes.png",
        "world1 stations (#144, after the Look review): next to the character, the ball at 100 % of D(z) for zone 1 and zone 10, and a pet",
        refs + [(scale, label("Scale", "\ncanes 10 high")), (stand, label("UpgradeStand")), (egg_group, egg_label), marker_item],
        character=c,
        levels=(0.3, 0.5, 1.0, 2.0),
        width=2800,
        height=1100,
        note=note,
        gap=3.0,
    )
    gallery.gallery_sheet(
        out / "gallery" / f"{ROUND}08_barrier_full.png",
        "world1 Barrier_1 (#144): 150 x 2 x 20, half transparent (MeshPart Transparency 0.5), whole width",
        refs + [(barrier, label("Barrier"))],
        character=c,
        levels=(1.0, 4.0),
        width=3200,
        height=760,
        note=note,
    )
    centre = barrier.cropped(-32.0, 32.0)
    gallery.gallery_sheet(
        out / "gallery" / f"{ROUND}08b_barrier_centre.png",
        "world1 Barrier_1: middle part (x from -32 to 32) with the padlock, next to the references, half transparent as in the game",
        refs + [(centre, "Barrier_1, middle\n(cut at x = +-32)")],
        character=c,
        levels=(1.0, 2.0, 4.0),
        width=2800,
        height=1000,
        note=note,
    )
    look_yaw = 25.0
    look = [
        (scale.placed(yaw=look_yaw), "Scale_1"),
        (stand.placed(yaw=look_yaw), "UpgradeStand_1"),
        ([it.placed(yaw=look_yaw) for it in egg_group], "EggStation_1\n+ outline Egg1 (#174)"),
    ]
    look_note = "Orthographic, camera pitch 28 deg (close to the game camera). For the look; sizes are on sheets 07 and 08."
    gallery.gallery_sheet(
        out / "gallery" / f"{ROUND}09_stations_look_game_camera.png",
        "world1 stations (#144): look from the game-camera angle (from above)",
        refs + look,
        character=c,
        width=3000,
        height=1300,
        pitch=28.0,
        note=look_note,
        gap=2.0,
    )
    gallery.gallery_sheet(
        out / "gallery" / f"{ROUND}09b_barrier_look_game_camera.png",
        "world1 Barrier_1 (#144), middle part: look from the game-camera angle, half transparent as in the game",
        [figure, ball_10, pet_ref, (centre.placed(yaw=10.0), "Barrier_1 (middle, cut at x = +-32)")],
        character=c,
        width=3000,
        height=1300,
        pitch=28.0,
        note=look_note,
        gap=2.0,
    )

    # Close-ups: every detail the Look review asks for must be recognisable here.
    gallery.detail_sheet(
        out / "gallery" / f"{ROUND}10_scale_closeups.png",
        "Scale_1 close-ups: kitchen scale in metallic grey on short feet, snow, four candy canes with strings of lights",
        f"seed {scale_entry['seed']}, {scale_entry['triangles']} triangles. Bulbs: red, gold, blue, warm white in turn; the glow is in the texture.",
        [
            ("whole scale, from above", [scale], 30.0, 30.0),
            ("candy cane with the string of lights wound around it", [scale], 12.0, 35.0, ((7.0, 5.2, 7.0), 15.0)),
            ("dial at the back, facing the front (+Z)", [scale], 10.0, 12.0, ((0.0, 4.2, -7.5), 9.0)),
            ("low view: short feet, the plate is a step of 0.5", [scale], 5.0, 25.0, ((6.0, 0.9, 6.0), 7.0)),
        ],
        columns=2,
        tile=(1100, 820),
    )
    gallery.detail_sheet(
        out / "gallery" / f"{ROUND}11_upgradestand_closeups.png",
        "UpgradeStand_1 close-ups: Christmas market hut with snow cap, icicles, lights on the roof edge, counter props, gold arrow sign",
        "On the counter from left to right: shovel, pair of gloves, sled.",
        [
            ("front (+Z)", [stand], 10.0, 0.0),
            ("from above, turned", [stand], 30.0, 35.0),
            ("roof edge: bulbs and icicles", [stand], 6.0, 25.0, ((2.6, 5.9, 2.7), 5.5)),
            ("counter from above: shovel, gloves, sled", [stand], 30.0, 0.0, ((0.0, 4.4, 1.8), 9.0)),
            ("arrow sign in glowing gold on the ridge", [stand], 10.0, 15.0, ((0.0, 8.7, 0.0), 6.0)),
            ("back (-Z)", [stand], 12.0, 180.0),
        ],
        columns=3,
        tile=(900, 760),
    )
    trio = []
    for k in (-1, 0, 1):
        trio += [it.placed(offset=(4.0 * k, 0.0, 0.0)) for it in egg_group]
    person = gallery.character(c).placed(offset=(-9.5, 0.0, 0.0))
    gallery.detail_sheet(
        out / "gallery" / f"{ROUND}12_eggstation_closeups.png",
        "EggStation_1 close-ups: base 1.5 + nest 1.0 with a string of lights; no egg in the mesh (purple outline = Egg1 of #174 on EggSeat)",
        "Mesh 4 x 4 x 2.5 with the bulbs. The nest hollow is 2.6 wide; EggSeat is its floor.",
        [
            ("with the egg outline, from above", egg_group, 28.0, 25.0),
            ("mesh only, from above", [egg], 32.0, 25.0),
            ("top view: the hollow for the egg", [egg], 89.0, 0.0),
            ("front, with the egg outline", egg_group, 4.0, 0.0),
        ],
        columns=4,
        tile=(700, 760),
    )
    gallery.detail_sheet(
        out / "gallery" / f"{ROUND}13_eggstations_3_side_by_side.png",
        "Three EggStation_1 side by side (4 studs apart, touching), each with the outline of Egg1 (#174), next to the character",
        "The later update places up to 5 eggs side by side, each on its own base: the units stand next to each other without overlap.",
        [
            ("front", [person] + trio, 4.0, 0.0),
            ("game-camera angle", [person] + trio, 28.0, 20.0),
        ],
        columns=2,
        tile=(1300, 760),
    )
    solid = barrier.opaque()
    lock, rail, ice = ((0.0, 10.5, 0.0), 22.0), ((16.0, 16.6, 0.0), 22.0), ((-30.0, 10.0, 0.0), 38.0)
    gallery.detail_sheet(
        out / "gallery" / f"{ROUND}14_barrier_closeups.png",
        "Barrier_1 close-ups: ice crystals of different heights, snowflakes in the glowing curtain, lights and icicles on the rail, gold padlock",
        "Upper row: half transparent as in the game (Transparency 0.5). Lower row: the same views drawn opaque, to judge the shapes.",
        [
            ("padlock in the middle", [barrier], 6.0, 12.0, lock),
            ("rail: string of lights, icicles, snow", [barrier], 10.0, 14.0, rail),
            ("ice crystals and snowflakes", [barrier], 6.0, 10.0, ice),
            ("padlock (opaque)", [solid], 6.0, 12.0, lock),
            ("rail (opaque)", [solid], 10.0, 14.0, rail),
            ("ice crystals and snowflakes (opaque)", [solid], 6.0, 10.0, ice),
        ],
        columns=3,
        tile=(1000, 700),
    )


def main():
    parts, out = gallery.render_arguments(__doc__, HERE)
    render_stations(parts, out)
    print(f"wrote station previews and gallery to {out}")


if __name__ == "__main__":
    main()
