"""Previews and gallery of set zone04 of the world1 kit (issue #150).

    python tools/kit/world1/zone04/render.py --out <same folder as zone04/generate.py --out>

Reads <out>/glb/*.glb and tools/kit/world1/zone04/parts.json. Writes
<out>/previews/<Template>.png (four views each) and <out>/gallery/*.png (templates next to the
reference sizes of the issue). Reference objects are plain grey/blue/tan stand-ins, not assets:
character 5 studs, ball at 40 % and 100 % of D(4) = 6.82 (2.73 and 6.82), one pet at 2.25 studs.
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
import meshkit as mk  # noqa: E402

PET = 2.25  # issue #150, section Gallery (plan F16)
BALL_START_SHARE = 0.4  # the ball starts a zone at 40 % of D(z)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize
SCALES = (1.0, 1.3)  # fixed parts with a scale range are shown at both ends
KNOCK_PARTS = ("ReedTuft", "IceChunk", "ShoreStones")
BOX_COLOUR = (226, 60, 120)  # outlines of the contact boxes on sheet 08: a stand-in, not an asset


def in_band(item, band, other):
    """The same mesh with the faces of one palette band moved to another band: what a part
    would look like in another colour of the shared palette, without building it again."""
    uvs = item.uvs.copy()
    rows = mk.band_of_uv(uvs) == band
    uvs[rows, 1] += (other - band) * mk.BAND_ROWS / mk.TEX_H
    return gallery.Item(item.positions, item.indices, item.normals, uvs, texture=item.texture)


def box_outlines(entry):
    """The contact boxes of a template as outlines, where the kit file will put them."""
    outlines = []
    thickness = 0.012 * max(entry["meshSize"])  # the same line width in every panel
    for box in entry["boxes"]:
        x, y, z = box["position"]
        outlines.append(gallery.outline_item(box["size"], BOX_COLOUR, thickness=thickness).placed(offset=(x, y - box["size"][1] / 2, z)))
    return outlines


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

    def at(part, scale, turn=yaw, short=False):
        placed = []
        for name, it, e in of(part):
            h = e["height"] * scale
            label = f"{name} x{scale:g}\nh {h:.2f} = {h / c:.2f} C"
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
    # Small parts stand between large ones, so their labels do not run into each other.
    small = [entry for part in KNOCK_PARTS for entry in at(part, 1.0, short=True)]
    large = ranged("Larch") + ranged("IceFloe", 0.0)
    all_parts = [figure, ball_low, pet, ball_high]
    for index, entry in enumerate(large):
        all_parts += small[index : index + 1] + [entry]
    all_parts += small[len(large) :]
    gallery.gallery_sheet(
        out / "gallery" / "01_all_parts_sizes.png",
        "world1 zone 4 (Bergsee): all parts side by side; fixed parts with a scale range at scale 1 and 1.3",
        all_parts,
        character=c,
        texture=texture,
        levels=(0.2, 0.4, 1.0, 1.2, 1.54, 2.0),
        width=4000,
        height=1100,
        gap=1.5,
        note=note + " " + start,
    )
    gallery.gallery_sheet(
        out / "gallery" / "02_knock_over.png",
        f"world1 zone 4: knock-over parts next to the ball at {low:.2f} and {d:.2f} (reed tuft 0.4 C, ice chunk 0.2 C, shore stones 0.25 C)",
        [figure, ball_low, ball_high, pet] + [entry for part in KNOCK_PARTS for entry in at(part, 1.0)],
        character=c,
        texture=texture,
        levels=(0.2, 0.25, 0.4, 1.0),
        width=3000,
        gap=1.4,
        note=note + f" A knock-over part falls when the ball is at least 3 x its height; the largest ball of the zone is {d:.2f}.",
    )
    gallery.gallery_sheet(
        out / "gallery" / "03_larch.png",
        "world1 zone 4: Larch at scale 1 and 1.3 (1.54 C and 2 C, the heights of the tall firs of zone 1)",
        [figure, ball_low, ball_high, pet] + ranged("Larch"),
        character=c,
        texture=texture,
        levels=(1.0, 1.54, 2.0),
        width=2800,
        gap=1.4,
        note=note,
    )
    gallery.gallery_sheet(
        out / "gallery" / "04_ice_floe.png",
        "world1 zone 4: IceFloe at scale 1 and 1.3 (1.2 C and 1.56 C), front (+Z), and from the side (turned by 90 deg)",
        [figure, ball_low, ball_high] + ranged("IceFloe", 0.0) + at("IceFloe", 1.0, 90.0),
        character=c,
        texture=texture,
        levels=(1.0, 1.2, 1.56),
        width=3600,
        gap=1.4,
        note=note + " The wide side is the front.",
    )
    overview = [(it.placed(yaw=yaw), name) for name, (it, e) in items.items()]
    gallery.gallery_sheet(
        out / "gallery" / "05_all_templates_look.png",
        "world1 zone 4: all 10 templates at scale 1 (look, camera from above)",
        refs + overview,
        character=c,
        texture=texture,
        width=3600,
        height=1100,
        pitch=25.0,
        gap=1.4,
        note="Orthographic, camera pitch 25 deg (closer to the game camera). For the look; sizes are on sheets 01-04.",
    )
    panels = []
    for part in KNOCK_PARTS:
        for name, it, e in of(part):
            panels.append((f"{name}: 3/4 from above", [textured(it)], 30.0, 35.0))
    for name, it, e in of("ReedTuft"):
        panels.append((f"{name}: from the front (+Z)", [textured(it)], 5.0, 0.0))
    for name, it, e in of("Larch"):
        panels.append((f"{name}: from the front (+Z)", [textured(it)], 5.0, 0.0))
        panels.append((f"{name}: 3/4 from above", [textured(it)], 30.0, 35.0))
        panels.append((f"{name}: from above", [textured(it)], 80.0, 0.0))
    for name, it, e in of("IceFloe"):
        panels.append((f"{name}: 3/4 from above", [textured(it)], 25.0, 35.0))
        panels.append((f"{name}: from behind, 3/4", [textured(it)], 25.0, 215.0))
        panels.append((f"{name}: from above (front is at the bottom)", [textured(it)], 80.0, 0.0))
    gallery.detail_sheet(
        out / "gallery" / "06_closeups.png",
        "world1 zone 4: close-ups",
        "Each panel is fitted to its part: sizes are not comparable here, see sheets 01-04. Ice is the snow band of the shared palette, faceted; snow is smooth.",
        panels,
        columns=4,
        tile=(700, 640),
    )
    # The palette has no larch gold: the needles are built in the fir band. The wood band is the
    # nearest to a larch in autumn; shown here so the Look review can choose (PR, open questions).
    needles = []
    for name, it, e in of("Larch"):
        needles.append(([textured(it).placed(yaw=yaw)], f"{name}\nas built: fir band"))
        needles.append(([in_band(textured(it), mk.FIR, mk.WOOD).placed(yaw=yaw)], f"{name}\noption: wood band"))
    gallery.gallery_sheet(
        out / "gallery" / "07_larch_needle_colours.png",
        "world1 zone 4: Larch, needles as built (fir band) and as an option (wood band, golden brown)",
        [figure] + needles,
        character=c,
        texture=texture,
        width=2600,
        height=1100,
        pitch=20.0,
        gap=1.6,
        note="Same meshes, only the palette band of the needles differs. The shared palette has no larch gold; a real gold needs a new band (own issue).",
    )
    panels = []
    for name, (it, e) in items.items():
        panels.append((f"{name}: {len(e['boxes'])} box(es) " + ", ".join(box["name"] for box in e["boxes"]), [textured(it)] + box_outlines(e), 25.0, 35.0))
    gallery.detail_sheet(
        out / "gallery" / "08_contact_boxes.png",
        "world1 zone 4: contact boxes (invisible parts with the Obstacle tag), drawn as pink outlines",
        "The boxes cover the solid part only; drifts, chips and a plate lying at the foot of the floe are no wall. Each panel is fitted to its part.",
        panels,
        columns=5,
        tile=(700, 640),
    )
    print(f"wrote previews and gallery to {out}")


if __name__ == "__main__":
    main()
