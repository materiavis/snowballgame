"""Mesh check of set zone02 of the world1 kit (issue #143).

    python tools/kit/world1/zone02/check.py --out <folder written by zone02/generate.py>

Checks every template in tools/kit/world1/zone02/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the contact boxes the kit
file will get (tags, KnockOverSize, scale range). Exits with 1 and lists every problem if one
fails. The checks every zone shares are in ../shared/meshcheck.py; here are only the sizes of
issue #143 (starting values, plan F17 / D2) and what single parts of this zone need.
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import meshcheck  # noqa: E402
import meshkit as mk  # noqa: E402
from meshcheck import TOL  # noqa: E402

ZONE = 2
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 4.94  # D(2): the ball in zone 2 grows from 1.98 to 4.94 (issue #143)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #143)
# Issue #143, section Parts: part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "TreeStump": ("knock-over", 1.40, 400, None),
    "FallenBranch": ("knock-over", 1.00, 400, None),
    "Latschenbusch": ("fixed", 3.00, 400, (1.0, 1.3)),
    "FirGroup": ("fixed", 7.69, 1200, (1.0, 1.3)),
    "HuntingStand": ("fixed", 9.00, 1200, (1.0, 1.3)),
}
# Issue #143, the sizes besides the height. "About" is checked with these tolerances.
BRANCH_LENGTH = (5.0, 0.25)  # FallenBranch: about 1 C long
BUSH_WIDTH_SHARE = (1.5, 0.1)  # Latschenbusch: about 1.5 x as wide as high
GROUP_FOOTPRINT_SHARE = (1.3, 0.2)  # FirGroup: footprint about 1.3 x height square
GROUP_FIRS = (3, 4)  # FirGroup: 3-4 firs in one Model


def pieces(faces) -> int:
    """How many connected pieces these triangles form."""
    parent = {}

    def find(a):
        parent.setdefault(a, a)
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for a, b, c in faces:
        for x, y in ((int(a), int(b)), (int(b), int(c))):
            rx, ry = find(x), find(y)
            if rx != ry:
                parent[max(rx, ry)] = min(rx, ry)
    return len({find(v) for v in parent})


def check_part(entry, mesh, problem, where):
    part = entry.get("part")
    size, positions, bands = mesh["size"], mesh["positions"], mesh["bands"]
    height = entry["height"]
    present = set(int(b) for b in np.unique(bands))
    if part == "TreeStump":
        # A cut stump with a snow cap: bark, the light cut face, and snow on the very top.
        if not {mk.TRUNK, mk.WOOD, mk.SNOW} <= present:
            problem(where, "needs bark (trunk), a cut face (wood) and a snow cap")
        elif positions[bands == mk.SNOW][:, 1].max() < height - TOL:
            problem(where, "the snow cap must be the top of the stump")
    if part == "FallenBranch":
        want, tolerance = BRANCH_LENGTH
        if abs(size[0] - want) > tolerance:
            problem(where, f"must be about {want} long along X, is {size[0]:.3f}")
        # Flat and wide, lying along X (front +Z shows its long side).
        if not (size[2] > size[1] and size[0] > 1.5 * size[2]):
            problem(where, f"must be flat and wide and lie along X, is {size.round(3)}")
        if not {mk.TRUNK, mk.WOOD, mk.FIR} <= present:
            problem(where, "needs a stem (trunk), a fresh break (wood) and needles (fir)")
    if part == "Latschenbusch":
        want, tolerance = BUSH_WIDTH_SHARE
        if abs(size[0] / height - want) > tolerance or size[2] > size[0] + TOL:
            problem(where, f"must be about {want} x as wide as high, is {size[0] / height:.2f} x (depth {size[2] / height:.2f} x)")
    if part == "FirGroup":
        check_fir_group(entry, mesh, problem, where)
    if part == "HuntingStand":
        check_hunting_stand(entry, mesh, problem, where)


def check_fir_group(entry, mesh, problem, where):
    size, positions, bands, faces = mesh["size"], mesh["positions"], mesh["bands"], mesh["faces"]
    height = entry["height"]
    want, tolerance = GROUP_FOOTPRINT_SHARE
    for axis, name in ((0, "wide"), (2, "deep")):
        if abs(size[axis] / height - want) > tolerance:
            problem(where, f"footprint must be about {want} x the height on each side, is {size[axis] / height:.2f} x {name}")
    firs = entry.get("firs") or []
    if not GROUP_FIRS[0] <= len(firs) <= GROUP_FIRS[1]:
        problem(where, f"needs {GROUP_FIRS[0]} to {GROUP_FIRS[1]} firs, parts.json lists {len(firs)}")
        return
    # Measured on the mesh: every fir has one trunk, and a trunk is one closed piece.
    trunks = pieces(faces[bands[faces[:, 0]] == mk.TRUNK])
    if trunks != len(firs):
        problem(where, f"the mesh has {trunks} trunks, parts.json lists {len(firs)} firs")
    heights = [fir["height"] for fir in firs]
    if abs(heights[0] - height) > TOL or max(heights[1:]) >= heights[0]:
        problem(where, f"the first fir must be the tallest and as high as the part ({height}), heights are {heights}")
    # Front +Z: the tallest fir stands at the back, so the smaller ones show in front of it.
    if not firs[0]["position"][1] < min(fir["position"][1] for fir in firs[1:]):
        problem(where, "the tallest fir must stand behind the others (front +Z)")
    for fir in firs:
        x, z = fir["position"]
        near = positions[(np.abs(positions[:, 0] - x) < 0.5) & (np.abs(positions[:, 2] - z) < 0.5)]
        if len(near) == 0 or abs(near[:, 1].max() - fir["height"]) > 0.05:
            problem(where, f"no fir of height {fir['height']} stands at {fir['position']}")
    # Each fir stands in a contact box (two close firs may share one).
    for fir in firs:
        x, z = fir["position"]
        inside = [b for b in entry.get("boxes", []) if abs(x - b["position"][0]) <= b["size"][0] / 2 and abs(z - b["position"][2]) <= b["size"][2] / 2]
        if not inside:
            problem(where, f"the fir at {fir['position']} stands in no contact box")


def check_hunting_stand(entry, mesh, problem, where):
    positions = mesh["positions"]
    platform, ladder = entry.get("platform"), entry.get("ladder") or {}
    if not isinstance(platform, (int, float)) or not isinstance(ladder.get("front"), (int, float)):
        problem(where, "parts.json needs the platform height and the ladder (front, x)")
        return
    if not 0.3 * entry["height"] < platform < 0.7 * entry["height"]:
        problem(where, f"the platform at {platform} must be raised: between 0.3 and 0.7 of the height")
    # Front +Z, measured on the mesh: below the platform only the ladder reaches the very front.
    below = positions[positions[:, 1] < platform - 0.6]
    front, back = below[:, 2].max(), below[:, 2].min()
    if abs(front - ladder["front"]) > 0.05:
        problem(where, f"the ladder's foot must be the front of the stand: mesh {front:.3f}, parts.json {ladder['front']}")
    if not front > 0 > back:
        problem(where, "the stand must reach to the front and to the back of its origin")
    boxes = {box["name"]: box for box in entry.get("boxes", [])}
    if set(boxes) != {"Foot", "Cabin", "Ladder"}:
        problem(where, f"needs the boxes Foot, Cabin and Ladder, has {sorted(boxes)}")
        return
    foot, cabin, rungs = boxes["Foot"], boxes["Cabin"], boxes["Ladder"]
    if not rungs["position"][2] > foot["position"][2] + foot["size"][2] / 4:
        problem(where, "the Ladder box must stand in front (+Z) of the legs")
    if abs((foot["position"][1] + foot["size"][1] / 2) - (cabin["position"][1] - cabin["size"][1] / 2)) > TOL:
        problem(where, "the Cabin box must sit on the Foot box (legs below, platform and cabin above)")
    if abs(cabin["position"][1] + cabin["size"][1] / 2 - entry["height"]) > TOL:
        problem(where, "the Cabin box must reach the top of the roof")


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    problems, rows = meshcheck.check_obstacle_set(parts, out, SPEC, ZONE, VARIANTS, check_part)
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #143: a knock-over part is at most D(2) / 3 = 1.65 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
