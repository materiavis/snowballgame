"""Mesh and template check of the world1 stations (issue #144). Called by check.py.

Checks every issue-#144 template in parts.json against its .glb and against issue #144: size,
triangle budget, origin, front +Z, UVs, the station palette, tags and on which object they sit
(cross-checked with TagKinds in src/shared/Config/WorldRules.luau), the invisible parts, the
attachments, no scale range and no design values.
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

# Issue #144, section Parts (sizes: owner decision 2026-12-08). size = (x, y, z) =
# (width, height, depth); model tags on the Model; tags on invisible parts; tags on attachments.
SPEC = {
    "Scale": {
        "size": (16.0, 20.0, 16.0),
        "bodyHeight": 10.0,
        "budget": 3000,
        "modelTags": [],
        "partTags": {"ScalePlate": (14.0, 4.0, 14.0)},
        "attachmentTags": {"ScaleAnchor"},
        "label": False,
        "transparency": None,
    },
    "UpgradeStand": {"size": (10.0, 10.0, 6.0), "budget": 3000, "modelTags": ["UpgradeStand"], "label": True, "transparency": None},
    "EggStation": {"size": (10.0, 12.0, 10.0), "budget": 3000, "modelTags": ["EggStation"], "label": True, "transparency": None},
    "Barrier": {"size": (150.0, 20.0, 2.0), "budget": 3000, "modelTags": ["Barrier"], "label": True, "transparency": 0.5},
    "FindPointMarker": {"size": (1.0, 0.2, 1.0), "budget": 0, "modelTags": [], "attachmentTags": {"FindPoint"}, "label": False, "transparency": None},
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
    if entry["part"] == "Scale":
        # Platform body up to 10; only the landmark (arch and balance) rises above it.
        body = spec["bodyHeight"]
        high = positions[:, 1] > body + TOL
        arch = np.abs(positions[:, 2]) <= 1.5  # the arch stands across the middle of the plate
        if (high & ~arch).any():
            problem(where, f"only the landmark may rise above the body height {body}")
        if hi[1] < 18.0:
            problem(where, "the landmark must reach about 20 studs")
    tri = positions[faces]
    face_n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(face_n, axis=1)
    face_band = bands[faces[:, 0]]
    red = face_band == sk.RED
    if not red.any():
        problem(where, "stations carry the Swiss red accent")
    # Front +Z: the stand's counter with its red panel and the awning are at the front; the
    # scale's dial stands at the back and faces the front. (Egg station and barrier are symmetric.)
    centres = tri.mean(axis=1)
    if entry["part"] == "UpgradeStand" and red.any() and np.average(centres[red, 2], weights=area[red]) <= 0:
        problem(where, "the red counter panel and awning must be at the front (+Z)")
    white = face_band == sk.WHITE
    if entry["part"] == "Scale" and white.any() and np.average(centres[white, 2], weights=area[white]) >= 0:
        problem(where, "the dial must stand at the back and face the front (+Z)")
    if entry["part"] == "Barrier" and not (face_band == sk.GLOW).any():
        problem(where, "the barrier gate glows (glow colour in the mesh)")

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
    if want_tags - found:
        problem(where, f"missing attachment tags {sorted(want_tags - found)}")
    if labels != (1 if spec["label"] else 0):
        problem(where, f"needs {1 if spec['label'] else 0} LabelAnchor, has {labels}")
    if entry["part"] == "FindPointMarker":
        point = next((a for a in attachments if "FindPoint" in a.get("tags", [])), None)
        if point and abs(point["worldPosition"][1]) > TOL:
            problem(where, "the find point lies on the ground (y = 0)")
