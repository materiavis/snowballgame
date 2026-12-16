"""Mesh check of set zone08 of the world1 kit (issue #153).

    python tools/kit/world1/zone08/check.py --out <folder written by zone08/generate.py>

Checks every template in tools/kit/world1/zone08/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the contact boxes the kit
file will get (tags, KnockOverSize, scale range). Exits with 1 and lists every problem if one
fails. The checks every zone shares are in ../shared/meshcheck.py; here are only the sizes of
issue #153 (starting values, plan F17 / D2) and what single parts of this zone need.
"""

from __future__ import annotations

import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
# The shared code of the kit is no package on purpose: every set starts as a plain script.
sys.path.insert(0, str(HERE.parent / "shared"))

import meshcheck  # noqa: E402
import meshkit as mk  # noqa: E402
from meshcheck import TOL  # noqa: E402

ZONE = 8
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 10.58  # D(8): the ball in zone 8 grows from 4.23 to 10.58 (issue #153)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #153)
# Issue #153, section Parts: part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "IceShards": ("knock-over", 2.50, 400, None),
    "MoraineStone": ("knock-over", 2.00, 400, None),
    "SurveyPole": ("knock-over", 3.00, 400, None),
    "IceBlock": ("fixed", 8.00, 1200, (1.0, 1.3)),
    "ErraticBoulder": ("fixed", 10.00, 1200, (1.0, 1.3)),
}
# Share of the surface in one palette band: ice (snow band) or rock, so a part reads as what it is.
MAIN_BAND = {
    "IceShards": (mk.SNOW, 0.85),
    "MoraineStone": (mk.ROCK, 0.50),
    "IceBlock": (mk.SNOW, 0.85),
    "ErraticBoulder": (mk.ROCK, 0.40),
}


def surface_share(mesh, band):
    faces = mesh["bands"][mesh["faces"][:, 0]]
    return float(mesh["area"][faces == band].sum() / mesh["area"].sum())


def check_part(entry, mesh, problem, where):
    part = entry.get("part")
    size = mesh["size"]
    if part in MAIN_BAND:
        band, least = MAIN_BAND[part]
        share = surface_share(mesh, band)
        if share < least:
            problem(where, f"only {share:.2f} of the surface is {mk.MATERIAL_NAMES[band]}, needs {least}")
    if part in ("IceBlock", "ErraticBoulder"):
        # Front +Z: the wide side of the large parts looks to the front. Measured on the mesh and
        # on the foot box, which covers the solid part only (a wide drift must not hide a deep rock).
        foot = entry["boxes"][0]["size"]
        if not (size[0] >= size[2] and foot[0] >= foot[2]):
            problem(where, f"the wide side must look to the front (+Z): mesh {size.round(2)}, foot box {foot}")
    if part == "IceBlock" and surface_share(mesh, mk.ROCK) <= 0.0:
        problem(where, "needs stones frozen into the ice (rock)")
    if part == "SurveyPole":
        check_pole(entry, mesh, problem, where)


def check_pole(entry, mesh, problem, where):
    """A red and white striped pole up to the top, readable from the front."""
    positions, bands = mesh["positions"], mesh["bands"]
    red = positions[bands == mk.RED]
    if len(red) == 0 or not (bands == mk.SNOW).any():
        problem(where, "needs red and white stripes")
        return
    height = entry["height"]
    if red[:, 1].max() < 0.8 * height or red[:, 1].min() > 0.3 * height:
        problem(where, f"red stripes must run up the pole, reach {red[:, 1].min():.2f}..{red[:, 1].max():.2f}")
    box = entry["boxes"][0]
    if max(box["size"][0], box["size"][2]) > 0.6 * height:
        problem(where, f"the pole's box must stay around pole and flag, is {box['size']}")


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    problems, rows = meshcheck.check_obstacle_set(parts, out, SPEC, ZONE, VARIANTS, check_part)
    if abs(parts.get("ballMaxD", 0) - BALL_MAX) > TOL:
        problems.append(f"parts.json: ballMaxD must be {BALL_MAX}")
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #153: a knock-over part is at most D(8) / 3 = 3.53 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
