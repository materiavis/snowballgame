"""Mesh check of set zone10 of the world1 kit (issue #155).

    python tools/kit/world1/zone10/check.py --out <folder written by zone10/generate.py>

Checks every template in tools/kit/world1/zone10/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the boxes, tags and
attachments the kit file will get. Exits with 1 and lists every problem if one fails. The checks
every zone shares are in ../shared/meshcheck.py; here are only the sizes of issue #155 (starting
values, plan F17 / D2), the summit cross (decoration) and the world gate (station).
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import gatepalette as gp  # noqa: E402
import meshcheck  # noqa: E402
import meshkit as mk  # noqa: E402
from meshcheck import TOL  # noqa: E402
from setkit import WORLD_RULES  # noqa: E402

ZONE = 10
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 12.46  # D(10): the ball in zone 10 grows from 4.98 to 12.46 (issue #155)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #155)
# Issue #155, section Parts: part -> (kind, height, budget, scale range or None).
SPEC = {
    "Cairn": ("knock-over", 2.75, 400, None),
    "RimeRock": ("knock-over", 3.00, 400, None),
    "SummitBookBox": ("knock-over", 3.50, 400, None),
    "SummitCrag": ("fixed", 12.00, 1200, (1.0, 1.3)),
    "RimeTower": ("fixed", 15.00, 1200, (1.0, 1.3)),
}
# Decoration: one variant, no scale range, one colliding box without tag (issue #155).
CROSS = ("SummitCross", 12.50, 1200)
# Station shell: one variant, no scale range, size like the barrier (issue #155, plan F16).
GATE = ("WorldGate", (150.0, 20.0, 2.0), 3000, "WorldGate", 0.5)
LABEL_ABOVE = 1.0


def world_rules():
    """The tag kind of WorldGate and the streaming mode of groups, read from the world rules."""
    text = WORLD_RULES.read_text(encoding="utf-8")
    kind = re.search(r'\bWorldGate\s*=\s*"(\w+)"', text)
    mode = re.search(r'GroupStreamingMode\s*=\s*"(\w+)"', text)
    return (kind.group(1) if kind else None), (mode.group(1) if mode else None)


def check_part(entry, mesh, problem, where):
    """Front +Z of the summit book box: the cross sits on the front of the box."""
    if entry.get("part") != "SummitBookBox":
        return
    positions, bands = mesh["positions"], mesh["bands"]
    # The white cross is the snow below the lid (the lid and its snow are the top 0.45).
    head = (positions[:, 1] > 0.6 * entry["height"]) & (positions[:, 1] < entry["height"] - 0.45)
    cross = positions[head & (bands == mk.SNOW)]
    body = positions[head & ((bands == mk.RED) | (bands == mk.ROCK))]
    if len(cross) == 0 or len(body) == 0:
        problem(where, "needs a box (red or grey) with a white cross")
        return
    middle = (body[:, 2].min() + body[:, 2].max()) / 2
    if not cross[:, 2].min() > middle + 0.15:
        problem(where, "the cross must sit on the front (+Z) of the box")


def no_obstacle(problem, where, entry):
    for box in entry.get("boxes", []):
        if "Obstacle" in box.get("tags", []) or box.get("attributes"):
            problem(f"{where}.{box.get('name')}", "no Obstacle tag and no attributes here")


def check_cross(parts, out, palette, problem, rows):
    part, height, budget = CROSS
    entries = [e for e in parts["templates"] if e.get("part") == part]
    if len(entries) != 1:
        problem(part, f"needs 1 variant, has {len(entries)}")
        return
    entry = entries[0]
    where = entry.get("template", "?")
    if where != f"{part}_1" or entry.get("kind") != "decoration" or entry.get("zone") != ZONE:
        problem(where, f"must be {part}_1, kind decoration, zone {ZONE}")
    if entry.get("budget") != budget or entry.get("height") != height:
        problem(where, f"budget must be {budget} and height {height}")
    if entry.get("scaleMin") is not None or entry.get("scaleMax") is not None:
        problem(where, "the summit cross gets no scale range")
    mesh = meshcheck.check_glb(problem, where, entry, out, budget, palette, mk)
    if mesh is None:
        return
    if abs(mesh["size"][1] - height) > TOL:
        problem(where, f"height must be {height}, is {mesh['size'][1]:.4f}")
    # Front +Z: the arms run along X, the joint plate sits on the front of the timbers.
    wood = mesh["positions"][mesh["bands"] == mk.WOOD]
    plate = mesh["positions"][mesh["bands"] == mk.TRUNK]
    if len(wood) == 0 or len(plate) == 0:
        problem(where, "needs timbers (wood) and a joint plate (trunk)")
    else:
        extent = wood.max(axis=0) - wood.min(axis=0)
        if not extent[0] > 3 * extent[2]:
            problem(where, "the arms must run along X (the cross faces +Z)")
        if not plate[:, 2].min() > wood[:, 2].max() - TOL:
            problem(where, "the joint plate must sit on the front (+Z) of the timbers")
    boxes = entry.get("boxes", [])
    if len(boxes) != 1 or not boxes[0].get("primaryPart"):
        problem(where, "needs exactly one box, the foot (PrimaryPart)")
    else:
        box = boxes[0]
        size, pos = np.array(box["size"]), np.array(box["position"])
        if box.get("tags") or box.get("canCollide") is False:
            problem(where, "the box is colliding and carries no tag (no size loss, F7)")
        if abs(pos[1] - size[1] / 2) > TOL or pos[1] + size[1] / 2 > height + TOL or (size <= 0).any():
            problem(where, "the box must stand on the ground, inside the height")
    no_obstacle(problem, where, entry)
    rows.append((where, entry.get("seed"), mesh["triangles"], budget, [round(float(x), 3) for x in mesh["size"]], "none", len(boxes)))


def check_gate(parts, out, problem, rows):
    part, size, budget, tag, transparency = GATE
    entries = [e for e in parts["templates"] if e.get("part") == part]
    if len(entries) != 1:
        problem(part, f"needs 1 variant, has {len(entries)}")
        return
    entry = entries[0]
    where = entry.get("template", "?")
    texture = parts.get("gateTexture", {})
    palette = meshcheck.check_palette(problem, out, texture, gp)
    if entry.get("texture") != texture.get("file"):
        problem(where, "the gate uses the gate palette of this set")
    if where != f"{part}_1" or entry.get("kind") != "station" or entry.get("zone") != ZONE:
        problem(where, f"must be {part}_1, kind station, zone {ZONE}")
    if entry.get("budget") != budget or list(entry.get("size") or []) != list(size):
        problem(where, f"budget must be {budget} and size {list(size)}")
    if entry.get("scaleMin") is not None or entry.get("scaleMax") is not None:
        problem(where, "a station gets no scale range")
    if entry.get("meshTransparency") != transparency:
        problem(where, f"half transparent like the barrier: meshTransparency {transparency}")
    kind, mode = world_rules()
    if kind != "Group":
        problem(where, f"the world rules must list {tag} as a Group tag, list {kind}")
    if entry.get("modelTags") != [tag] or entry.get("streamingMode") != mode:
        problem(where, f"modelTags must be ['{tag}'] and streamingMode {mode}")
    mesh = meshcheck.check_glb(problem, where, entry, out, budget, palette, gp)
    if mesh is None:
        return
    if np.abs(mesh["size"] - np.array(size)).max() > TOL:
        problem(where, f"mesh must be exactly {list(size)}, is {mesh['size'].round(4)}")
    if not (mesh["bands"] == gp.GLOW).any():
        problem(where, "the gate must glow (glow band of the gate palette)")
    boxes = entry.get("boxes", [])
    if len(boxes) != 1 or not boxes[0].get("primaryPart"):
        problem(where, "needs exactly one blocking box, the foot (PrimaryPart)")
        return
    foot = boxes[0]
    if np.abs(np.array(foot["size"]) - np.array(size)).max() > TOL or np.abs(np.array(foot["position"]) - np.array([0, size[1] / 2, 0])).max() > TOL:
        problem(where, f"the blocking box must fill the gate: {list(size)} standing on the ground")
    if foot.get("canCollide") is not True or foot.get("tags"):
        problem(where, "the blocking box collides and carries no tag (the tag is on the Model)")
    no_obstacle(problem, where, entry)
    anchors = [a for a in entry.get("attachments", []) if a.get("name") == "LabelAnchor"]
    if len(anchors) != 1 or anchors[0].get("box") != foot["name"] or anchors[0].get("tags"):
        problem(where, "needs one LabelAnchor without tags in the foot")
    elif abs(anchors[0]["worldPosition"][1] - (size[1] + LABEL_ABOVE)) > TOL:
        problem(where, f"LabelAnchor must be {LABEL_ABOVE} above the top")
    rows.append((where, entry.get("seed"), mesh["triangles"], budget, [round(float(x), 3) for x in mesh["size"]], "none", len(boxes)))


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    obstacles = dict(parts)
    obstacles["templates"] = [e for e in parts.get("templates", []) if e.get("part") in SPEC]
    problems, rows = meshcheck.check_obstacle_set(obstacles, out, SPEC, ZONE, VARIANTS, check_part)

    def problem(where, text):
        problems.append(f"{where}: {text}")

    known = set(SPEC) | {CROSS[0], GATE[0]}
    for entry in parts.get("templates", []):
        if entry.get("part") not in known:
            problem(entry.get("template", "?"), "part is not in issue #155")
    palette = (out / parts["texture"]["file"]).read_bytes() if (out / parts["texture"]["file"]).is_file() else None
    check_cross(parts, out, palette, problem, rows)
    check_gate(parts, out, problem, rows)
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #155: a knock-over part is at most D(10) / 3 = 4.15 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    seeds = [e.get("seed") for e in parts.get("templates", [])]
    if len(seeds) != len(set(seeds)):
        problems.append("parts.json: every template needs its own seed")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
