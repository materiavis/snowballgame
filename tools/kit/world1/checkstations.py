"""Mesh and template check of the world1 stations (issue #144). Called by check.py.

Checks every issue-#144 template in parts.json against its .glb and against issue #144: size,
triangle budget, origin, front +Z, UVs, the station palette, tags and on which object they sit
(cross-checked with TagKinds in src/shared/Config/WorldRules.luau), the invisible parts, the
attachments, no scale range and no design values.

The Look review of 2026-12-12 on issue #144 adds: a string of lights in the four bulb colours on
every station; the scale is about 10 high with nothing above it, its deck is a step of at most
0.5 and the zone-10 ball (12.5) fits between the four cane pillars; the egg station is
4 x 4 x 2.5, has no egg, a nest hollow at least 2.5 wide, an untagged EggSeat and the LabelAnchor
at y 7.
"""

from __future__ import annotations

import hashlib
import re
from pathlib import Path

import numpy as np
from PIL import Image

import meshkit as mk
import stationkit as sk

HERE = Path(__file__).resolve().parent
RULES = HERE.parent.parent.parent / "src" / "shared" / "Config" / "WorldRules.luau"
TOL = 1e-3

# Issue #144, section Parts, with the sizes of the Look review of 2026-12-12 (Scale, EggStation)
# and the owner decision of 2026-12-08 (UpgradeStand, Barrier). size = (x, y, z) =
# (width, height, depth); model tags on the Model; tags on invisible parts; tags on attachments;
# "attachments" = every attachment the template has, by name.
SPEC = {
    "Scale": {
        "size": (16.0, 10.0, 16.0),
        "budget": 3000,
        "modelTags": [],
        "partTags": {"ScalePlate": (14.0, 4.0, 14.0)},
        "attachmentTags": {"ScaleAnchor"},
        "attachments": {"ScaleAnchor"},
        "label": False,
        "transparency": None,
    },
    "UpgradeStand": {"size": (10.0, 10.0, 6.0), "budget": 3000, "modelTags": ["UpgradeStand"], "attachments": {"LabelAnchor"}, "label": True, "transparency": None},
    "EggStation": {
        "size": (4.0, 2.5, 4.0),
        "budget": 3000,
        "modelTags": ["EggStation"],
        "attachments": {"LabelAnchor", "EggSeat"},
        "label": True,
        "labelY": 7.0,
        "transparency": None,
    },
    "Barrier": {"size": (150.0, 20.0, 2.0), "budget": 3000, "modelTags": ["Barrier"], "attachments": {"LabelAnchor"}, "label": True, "transparency": 0.5},
    "FindPointMarker": {"size": (1.0, 0.2, 1.0), "budget": 0, "modelTags": [], "attachmentTags": {"FindPoint"}, "attachments": {"FindPoint"}, "label": False, "transparency": None},
}
# Look review 2026-12-12.
DECK_STEP_MAX = 0.5  # the step a ball rolls up onto the scale
BALL_Z10 = 12.5  # must fit between the cane pillars and on the plate
BALL_MARGIN = 0.25  # room on each side of that ball
EGG_BASE, EGG_NEST = 1.5, 1.0  # heights of the base and of the nest on it
EGG_WIDTH, EGG_HEIGHT, EGG_TOP_MAX = 2.5, 3.5, 6.0  # Egg1_1 of kit `eggs` (#174); not built here
BULB_BANDS = (sk.BULB_RED, sk.BULB_GOLD, sk.BULB_BLUE, sk.BULB_WHITE)
# Colours a station must show (palette bands), per part: the details the Look review lists.
MUST_SHOW = {
    "Scale": {"metallic grey": sk.METAL, "snow": sk.SNOW, "candy-cane red": sk.RED, "candy-cane white": sk.WHITE},
    "UpgradeStand": {"snow": sk.SNOW, "icicles": sk.ICE, "glowing gold arrow": sk.GLOWGOLD, "shovel blade": sk.BLUE, "gloves": sk.GREEN, "roof": sk.ROOF},
    "EggStation": {"nest": sk.STRAW, "snow": sk.SNOW},
    "Barrier": {"glowing curtain": sk.GLOW, "snowflakes": sk.FLAKE, "ice crystals and icicles": sk.ICE, "gold padlock": sk.GOLD, "rail white": sk.WHITE},
}
# Kinds the issue gives for each tag. Must agree with TagKinds in the world rules.
ISSUE_KINDS = {"ScaleAnchor": "Point", "ScalePlate": "Part", "UpgradeStand": "Group", "EggStation": "Group", "Barrier": "Group", "FindPoint": "Point"}


def tag_kinds() -> dict:
    text = RULES.read_text(encoding="utf-8")
    block = re.search(r"TagKinds = table\.freeze\(\{(.*?)\}\)", text, re.S)
    return dict(re.findall(r"(\w+) = \"(Point|Part|Group)\"", block.group(1))) if block else {}


def check_stations(parts: dict, out: Path):
    problems: list[str] = []
    rows = []

    def problem(where: str, text: str):
        problems.append(f"{where}: {text}")

    kinds = tag_kinds()
    for tag, kind in ISSUE_KINDS.items():
        if kinds.get(tag) != kind:
            problem("WorldRules", f"issue #144 puts {tag} on a {kind}, TagKinds says {kinds.get(tag)}")

    texture = parts.get("stationTexture", {})
    palette_path = out / texture.get("file", "world1_stations_palette.png")
    palette = palette_path.read_bytes() if palette_path.is_file() else None
    if palette is None:
        problem("stationTexture", f"{palette_path} is missing")
    else:
        if hashlib.sha256(palette).hexdigest() != texture.get("sha256"):
            problem("stationTexture", "palette sha256 differs from parts.json")
        with Image.open(palette_path) as image:
            if image.size != (sk.TEX_W, sk.TEX_H):
                problem("stationTexture", f"palette must be {sk.TEX_W} x {sk.TEX_H}, is {image.size}")
        if palette != sk.palette_png_bytes():
            problem("stationTexture", "palette file is not the one the generator makes")

    counts = {}
    for entry in parts.get("templates", []):
        if entry.get("issue") != 144:
            # Rarity colours only on stations: the zone-1 parts use the other palette.
            if entry.get("texture") not in (None, parts.get("texture", {}).get("file")):
                problem(entry.get("template", "?"), "zone parts must use the batch-1 palette")
            continue
        name, part = entry.get("template", "?"), entry.get("part")
        where = name
        counts[part] = counts.get(part, 0) + 1
        if part not in SPEC:
            problem(where, f"part {part} is not in issue #144")
            continue
        spec = SPEC[part]
        if name != f"{part}_1":
            problem(where, f"name must be {part}_1 (one variant)")
        if entry.get("budget") != spec["budget"]:
            problem(where, f"budget must be {spec['budget']}")
        if list(entry.get("size", [])) != list(spec["size"]):
            problem(where, f"size must be {spec['size']}, is {entry.get('size')}")
        if entry.get("scaleMin") is not None or entry.get("scaleMax") is not None:
            problem(where, "stations get no scale range (issue #144)")
        if entry.get("modelTags") != spec["modelTags"]:
            problem(where, f"model tags must be {spec['modelTags']}, are {entry.get('modelTags')}")
        group = any(ISSUE_KINDS.get(t) == "Group" for t in entry.get("modelTags", []))
        if entry.get("streamingMode") != ("Atomic" if group else None):
            problem(where, "a tagged station needs streamingMode Atomic, an untagged Model none")
        if entry.get("meshTransparency") != spec["transparency"]:
            problem(where, f"mesh transparency must be {spec['transparency']}")

        triangles = 0
        if part == "FindPointMarker":
            if entry.get("mesh") is not None or entry.get("triangles") != 0:
                problem(where, "the marker has no mesh")
            seed_text = "-"
        else:
            seed = entry.get("seed")
            if not isinstance(seed, int):
                problem(where, "needs a fixed whole-number seed")
            seed_text = seed
            triangles = check_mesh(entry, spec, out, palette, problem, where)

        check_parts(entry, spec, problem, where)
        w, h, d = spec["size"]
        rows.append((name, seed_text, triangles, spec["budget"], [w, h, d], "none", len(entry.get("boxes", []))))

    for part in SPEC:
        if counts.get(part, 0) != 1:
            problem(part, f"needs exactly 1 variant, has {counts.get(part, 0)}")
    return problems, rows


def check_mesh(entry, spec, out, palette, problem, where) -> int:
    path = out / (entry.get("mesh") or "")
    if not path.is_file():
        problem(where, f"{path} is missing")
        return 0
    if hashlib.sha256(path.read_bytes()).hexdigest() != entry.get("glbSha256"):
        problem(where, "glb sha256 differs from parts.json (generate again)")
    glb = mk.read_glb(path)
    document = glb["document"]
    positions, normals, uvs, faces = glb["positions"], glb["normals"], glb["uvs"], glb["indices"]
    triangles = len(faces)
    if triangles != entry.get("triangles"):
        problem(where, f"glb has {triangles} triangles, parts.json says {entry.get('triangles')}")
    if triangles > spec["budget"]:
        problem(where, f"{triangles} triangles is over the budget of {spec['budget']}")
    if len(document.get("nodes", [])) != 1 or len(document.get("meshes", [])) != 1:
        problem(where, "glb must hold exactly one node with one mesh")
    for key in ("matrix", "rotation", "translation", "scale"):
        if key in document["nodes"][0]:
            problem(where, f"node has a {key}; the mesh must be stored as it stands")

    lo, hi = positions.min(axis=0), positions.max(axis=0)
    size = hi - lo
    if abs(lo[1]) > TOL:
        problem(where, f"bottom must be at y = 0, is {lo[1]:.4f}")
    if abs((lo[0] + hi[0]) / 2) > TOL or abs((lo[2] + hi[2]) / 2) > TOL:
        problem(where, "bounding box must be centred on x and z")
    if np.abs(size - np.array(spec["size"])).max() > TOL:
        problem(where, f"mesh size {size.round(4)} must be {spec['size']}")
    if np.abs(size - np.array(entry.get("meshSize") or [0, 0, 0])).max() > TOL:
        problem(where, "meshSize in parts.json differs from the glb")

    bands = sk.band_of_uv(uvs)
    tri = positions[faces]
    face_n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(face_n, axis=1)
    face_band = bands[faces[:, 0]]
    centres = tri.mean(axis=1)
    red = face_band == sk.RED
    if not red.any():
        problem(where, "stations carry the Swiss red accent")
    for what, band in MUST_SHOW.get(entry["part"], {}).items():
        if not (face_band == band).any():
            problem(where, f"the mesh shows no {what}")

    # String of lights: bulbs in all four colours, about equally many, and they glow in the
    # texture (their own palette bands), so nothing else may use those bands.
    bulb_faces = np.isin(face_band, BULB_BANDS)
    bulbs = entry.get("bulbs") or 0
    if bulbs < 8:
        problem(where, f"needs a string of lights (at least 8 bulbs), has {bulbs}")
    per_colour = [int((face_band == band).sum()) for band in BULB_BANDS]
    if min(per_colour) == 0:
        problem(where, "the bulbs must alternate red, gold, blue and warm white (a colour is missing)")
    elif bulbs and max(per_colour) - min(per_colour) > per_colour[0] / max(1, bulbs // 4):
        problem(where, f"the four bulb colours must alternate evenly, triangle counts are {per_colour}")
    if int(bulb_faces.sum()) != (entry.get("triangleGroups") or {}).get("bulbs"):
        problem(where, "triangles in the bulb bands differ from triangleGroups.bulbs in parts.json")
    if sum((entry.get("triangleGroups") or {}).values()) != triangles:
        problem(where, "triangleGroups in parts.json do not add up to the triangle count")

    # Front +Z: the stand's counter with its red panel is at the front; the scale's dial stands
    # at the back and faces the front. (Egg station and barrier are symmetric.)
    if entry["part"] == "UpgradeStand" and red.any() and np.average(centres[red, 2], weights=area[red]) <= 0:
        problem(where, "the red counter panel must be at the front (+Z)")
    if entry["part"] == "Scale":
        check_scale_mesh(positions, face_band, centres, area, problem, where)
    if entry["part"] == "EggStation":
        check_egg_mesh(entry, positions, problem, where)

    if (area < 1e-10).any():
        problem(where, "has degenerate triangles")
    volume = np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() / 6
    if volume <= 0:
        problem(where, "faces point inward (negative volume)")
    if np.abs(np.linalg.norm(normals, axis=1) - 1).max() > 1e-3:
        problem(where, "normals are not unit length")
    if uvs.min() < 0 or uvs.max() > 1:
        problem(where, "UVs outside 0..1")
    if (bands[faces].min(axis=1) != bands[faces].max(axis=1)).any():
        problem(where, "a triangle spans two palette bands")
    if bands.max() >= len(sk.MATERIAL_NAMES):
        problem(where, "UV in an unused palette band")
    if len(document.get("materials", [])) != 1 or len(document.get("images", [])) != 1:
        problem(where, "glb must have one material and one image (the station palette)")
    if palette is not None and glb["png"] != palette:
        problem(where, "embedded texture is not the station palette")
    return triangles


def check_scale_mesh(positions, face_band, centres, area, problem, where):
    """Look review 2026-12-12: a kitchen scale about 10 high, raised on short feet, with a deck a
    ball can roll onto and room for the zone-10 ball between the four candy canes."""
    face = face_band == sk.FLAKE  # the white dial face
    if not face.any() or np.average(centres[face, 2], weights=area[face]) >= 0:
        problem(where, "the dial must stand at the back and face the front (+Z)")
    # The deck: nothing but snow rises above the step height where the ball rolls.
    x, y, z = positions[:, 0], positions[:, 1], positions[:, 2]
    middle = (np.abs(x) < 5.5) & (np.abs(z) < 5.5)
    if middle.any() and y[middle].max() > DECK_STEP_MAX + 0.5:
        problem(where, "something stands in the middle of the plate")
    radius = BALL_Z10 / 2 + BALL_MARGIN
    ball_y = DECK_STEP_MAX + BALL_Z10 / 2
    above = y > 1.0  # the ball rolls over the deck and its snow
    dial = (np.abs(x) < 3.5) & (z < -6.4)  # the dial closes the back on purpose
    lift = (y - ball_y) ** 2
    front = above & ~dial & (z > -6.4) & (x**2 + lift < radius**2)
    if front.any():
        problem(where, f"the zone-10 ball ({BALL_Z10}) plus {BALL_MARGIN} does not pass between the front pillars")
    side = above & ~dial & (z**2 + lift < radius**2)
    if side.any():
        problem(where, f"the zone-10 ball ({BALL_Z10}) plus {BALL_MARGIN} does not pass between the side pillars")
    # Short feet: the body does not lie flat on the ground.
    low = positions[y < 0.05]
    if len(low) and (np.abs(low[:, 0]).max() > 7.9 or np.abs(low[:, 2]).max() > 7.9):
        problem(where, "the scale must stand on short feet, not flat on the ground")


def check_egg_mesh(entry, positions, problem, where):
    """Look review 2026-12-12: base and nest only, a hollow for the egg of kit `eggs`."""
    seat = next((a for a in entry.get("attachments", []) if a.get("name") == "EggSeat"), None)
    if seat is None:
        return  # reported by check_parts
    seat_y = seat["worldPosition"][1]
    radius = np.hypot(positions[:, 0], positions[:, 2])
    inside = positions[(positions[:, 1] > seat_y + 0.02)]
    hollow = 2 * np.hypot(inside[:, 0], inside[:, 2]).min() if len(inside) else 0.0
    if hollow < EGG_WIDTH:
        problem(where, f"the nest hollow must fit an egg {EGG_WIDTH} wide, is {hollow:.3f} wide above EggSeat")
    floor = positions[(radius < EGG_WIDTH / 2)]
    if not len(floor) or abs(floor[:, 1].max() - seat_y) > 0.02:
        problem(where, "EggSeat must lie on the floor of the nest hollow")


def check_parts(entry, spec, problem, where):
    """Invisible parts and attachments the kit file gets."""
    boxes = entry.get("boxes", [])
    if not boxes or not boxes[0].get("primaryPart") or sum(1 for b in boxes if b.get("primaryPart")) != 1:
        problem(where, "exactly one box, the first, is the PrimaryPart (foot)")
        return
    foot = boxes[0]
    if abs(foot["position"][1] - foot["size"][1] / 2) > TOL:
        problem(where, "the foot's underside must be on the ground (y = 0)")
    if foot.get("tags"):
        problem(where, "the foot carries no tag")
    part_tags = spec.get("partTags", {})
    seen = {}
    names = set()
    for box in boxes:
        bwhere = f"{where}.{box.get('name')}"
        if box.get("name") in names:
            problem(bwhere, "box name used twice")
        names.add(box.get("name"))
        size, pos = np.array(box["size"]), np.array(box["position"])
        if (size <= 0).any():
            problem(bwhere, "box size must be positive")
        if box.get("attributes"):
            problem(bwhere, "no attributes on parts (no prices, odds or names in a kit)")
        tags = box.get("tags", [])
        for tag in tags:
            if tag not in part_tags:
                problem(bwhere, f"tag {tag} does not belong on a part of {entry['part']}")
            seen[tag] = seen.get(tag, 0) + 1
        if tags:
            if box.get("canCollide") is not False:
                problem(bwhere, "the tagged sell volume is non-colliding")
            want = part_tags.get(tags[0])
            if want and np.abs(size - np.array(want)).max() > TOL:
                problem(bwhere, f"size must be {want}, is {box['size']}")
        elif entry["part"] == "FindPointMarker":
            if box.get("canCollide") is not False or box.get("canQuery") is not False or box.get("canTouch") is not False:
                problem(bwhere, "the marker foot is non-colliding")
            if np.abs(size - np.array(spec["size"])).max() > TOL:
                problem(bwhere, f"foot must be {spec['size']}")
        elif box.get("canCollide") is not True:
            problem(bwhere, "collision boxes collide")
        top = pos[1] + size[1] / 2
        if pos[1] - size[1] / 2 < -TOL or top > spec["size"][1] + TOL:
            problem(bwhere, "box must stand between the ground and the top of the template")
    for tag in part_tags:
        if seen.get(tag) != 1:
            problem(where, f"needs exactly one part tagged {tag}")
    if entry["part"] == "Scale":
        plate = next((b for b in boxes if "ScalePlate" in b.get("tags", [])), None)
        if plate and abs((plate["position"][1] - plate["size"][1] / 2) - foot["size"][1]) > TOL:
            problem(where, "the ScalePlate stands on top of the platform")
        if foot["size"][1] > DECK_STEP_MAX + TOL:
            problem(where, f"the deck is a step of at most {DECK_STEP_MAX}, is {foot['size'][1]}")
        canes = [b for b in boxes if b["name"].startswith("Cane")]
        if len(canes) != 4 or {(np.sign(b["position"][0]), np.sign(b["position"][2])) for b in canes} != {(1, 1), (1, -1), (-1, 1), (-1, -1)}:
            problem(where, "needs four cane pillar boxes, one at each corner")
        for b in canes:
            inner = min(abs(b["position"][0]) - b["size"][0] / 2, abs(b["position"][2]) - b["size"][2] / 2)
            if 2 * inner < BALL_Z10 + 2 * BALL_MARGIN - TOL:
                problem(f"{where}.{b['name']}", f"clearance between the cane pillars is {2 * inner:.3f}, must be at least {BALL_Z10 + 2 * BALL_MARGIN}")
            if b["position"][1] + b["size"][1] / 2 < spec["size"][1] - 1.0:
                problem(f"{where}.{b['name']}", "a cane pillar is about 10 studs high")
        if {b["name"] for b in boxes} - {"Foot", "Dial", "ScalePlate"} - {b["name"] for b in canes}:
            problem(where, "leftover parts: the scale has the foot, the dial, four canes and the ScalePlate")
    if entry["part"] == "EggStation":
        names = {b["name"] for b in boxes}
        if names != {"Foot", "Nest"}:
            problem(where, f"parts must be Foot (base) and Nest, are {sorted(names)} (no egg, roof or posts)")
        if abs(foot["size"][1] - EGG_BASE) > TOL:
            problem(where, f"the base is {EGG_BASE} high")
        nest = next((b for b in boxes if b["name"] == "Nest"), None)
        if nest and (abs(nest["size"][1] - EGG_NEST) > TOL or abs(nest["position"][1] - nest["size"][1] / 2 - EGG_BASE) > TOL):
            problem(where, f"the nest is {EGG_NEST} high and lies on the base")
    if entry["part"] == "Barrier" and not (foot.get("canCollide") and np.abs(np.array(foot["size"]) - np.array(spec["size"])).max() <= TOL):
        problem(where, "the barrier's blocking part covers the whole gate and collides")

    attachments = entry.get("attachments", [])
    want_tags = spec.get("attachmentTags", set())
    by_name = {b["name"]: b for b in boxes}
    found = set()
    labels = 0
    for a in attachments:
        awhere = f"{where}.{a.get('name')}"
        box = by_name.get(a.get("box"))
        if box is None:
            problem(awhere, "attachment must sit in one of the template's parts")
            continue
        world = np.array(box["position"]) + np.array(a["position"])
        if np.abs(world - np.array(a["worldPosition"])).max() > TOL:
            problem(awhere, "position and worldPosition disagree")
        for tag in a.get("tags", []):
            if tag not in want_tags:
                problem(awhere, f"tag {tag} does not belong on an attachment of {entry['part']}")
            found.add(tag)
        if a["name"] == "LabelAnchor":
            labels += 1
            if a.get("tags"):
                problem(awhere, "LabelAnchor is found by name and carries no tag")
            if world[1] < spec["size"][1] - TOL:
                problem(awhere, "LabelAnchor sits above the station")
            if "labelY" in spec and (abs(world[1] - spec["labelY"]) > TOL or abs(world[0]) > TOL or abs(world[2]) > TOL):
                problem(awhere, f"LabelAnchor sits above the egg, at y {spec['labelY']}")
        if a["name"] == "EggSeat":
            if a.get("tags"):
                problem(awhere, "EggSeat is found by name and carries no tag")
            if abs(world[0]) > TOL or abs(world[2]) > TOL:
                problem(awhere, "EggSeat is in the middle of the nest")
            if not EGG_BASE - TOL <= world[1] <= EGG_BASE + EGG_NEST + TOL:
                problem(awhere, "EggSeat lies in the nest")
            if world[1] + EGG_HEIGHT > EGG_TOP_MAX + TOL:
                problem(awhere, f"the top of the egg ({EGG_HEIGHT} high) must be at most y {EGG_TOP_MAX}")
    names = [a.get("name") for a in attachments]
    if sorted(names) != sorted(spec.get("attachments", set())):
        problem(where, f"attachments must be {sorted(spec.get('attachments', set()))}, are {sorted(names)}")
    if want_tags - found:
        problem(where, f"missing attachment tags {sorted(want_tags - found)}")
    if labels != (1 if spec["label"] else 0):
        problem(where, f"needs {1 if spec['label'] else 0} LabelAnchor, has {labels}")
    if entry["part"] == "FindPointMarker":
        point = next((a for a in attachments if "FindPoint" in a.get("tags", [])), None)
        if point and abs(point["worldPosition"][1]) > TOL:
            problem(where, "the find point lies on the ground (y = 0)")
