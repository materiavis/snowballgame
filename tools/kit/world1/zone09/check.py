"""Mesh check of set zone09 of the world1 kit (issue #154).

    python tools/kit/world1/zone09/check.py --out <folder written by zone09/generate.py>

Checks every template in tools/kit/world1/zone09/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the contact boxes the kit
file will get (tags, KnockOverSize, scale range). Exits with 1 and lists every problem if one
fails. The checks every zone shares are in ../shared/meshcheck.py; here are only the sizes of
issue #154 (starting values, plan F17 / D2) and what single parts of this zone need.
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

ZONE = 9
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 11.52  # D(9): the ball in zone 9 grows from 4.61 to 11.52 (issue #154)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #154)
# Issue #154, section Parts: part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "RouteFlag": ("knock-over", 3.50, 400, None),
    "IceCone": ("knock-over", 2.50, 400, None),
    "IceLump": ("knock-over", 1.50, 400, None),
    "Serac": ("fixed", 15.00, 1200, (1.0, 1.3)),
    "GlacierTable": ("fixed", 8.00, 1200, (1.0, 1.3)),
}
# Ice is drawn in the snow band and is faceted (generate.py): share of its area that must be flat-shaded.
FACETED_SHARE = 0.4


def faceted_share(mesh):
    """Share of the triangle area whose three corners carry the same normal (flat-shaded)."""
    normals = mesh["normals"][mesh["faces"]]
    flat = (np.abs(normals - normals[:, :1]).max(axis=(1, 2)) < 1e-4)
    return float(mesh["area"][flat].sum() / mesh["area"].sum())


def check_part(entry, mesh, problem, where):
    part = entry.get("part")
    positions, bands = mesh["positions"], mesh["bands"]
    if part == "RouteFlag":
        check_flag(entry, mesh, problem, where)
    if part in ("IceCone", "IceLump", "Serac"):
        # Ice and snow only; the ice is cut (faceted), the snow is smooth.
        if set(np.unique(bands)) - {mk.SNOW}:
            problem(where, "ice parts use only the snow band (ice and snow)")
        if faceted_share(mesh) < FACETED_SHARE:
            problem(where, f"the ice must be faceted: flat-shaded share {faceted_share(mesh):.2f} < {FACETED_SHARE}")
    if part == "GlacierTable":
        rock = positions[bands == mk.ROCK]
        if len(rock) == 0:
            problem(where, "needs a rock slab")
            return
        height = entry["height"]
        slab = rock[rock[:, 1] > 0.4 * height]
        if len(slab) == 0 or slab[:, 1].min() < 0.45 * height:
            problem(where, "the rock slab must stand on the pedestal, above half the height")
            return
        boxes = {box["name"]: box for box in entry.get("boxes", [])}
        if "Slab" not in boxes or "Pedestal" not in boxes or not boxes["Slab"]["size"][0] > 1.5 * boxes["Pedestal"]["size"][0]:
            problem(where, "the slab box must be much wider than the pedestal box (a table)")


def check_flag(entry, mesh, problem, where):
    """A red flag at the top of a wooden pole, facing +Z (wide along X, thin along Z)."""
    positions, bands = mesh["positions"], mesh["bands"]
    red, wood = positions[bands == mk.RED], positions[bands == mk.WOOD]
    if len(red) == 0 or len(wood) == 0:
        problem(where, "needs a flag (red) and a wooden pole")
        return
    extent = red.max(axis=0) - red.min(axis=0)
    if not extent[0] > 3 * extent[2]:
        problem(where, "the flag must face +Z (wide along X, thin along Z)")
    if red[:, 1].min() < 0.6 * entry["height"]:
        problem(where, "the flag must sit at the top of the pole")
    if entry.get("flag") not in ("rectangle", "pennant"):
        problem(where, f"parts.json flag must be rectangle or pennant, is {entry.get('flag')}")


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    problems, rows = meshcheck.check_obstacle_set(parts, out, SPEC, ZONE, VARIANTS, check_part_with_normals(out))
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #154: a knock-over part is at most D(9) / 3 = 3.84 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    flags = {entry.get("flag") for entry in parts.get("templates", []) if entry.get("part") == "RouteFlag"}
    if flags != {"rectangle", "pennant"}:
        problems.append(f"RouteFlag: the two seeds show a rectangle and a pennant, show {sorted(map(str, flags))}")
    meshcheck.report(problems, rows)


def check_part_with_normals(out):
    """meshcheck hands no normals to a part check; the faceted ice needs them, so read them here."""

    def check(entry, mesh, problem, where):
        mesh = dict(mesh, normals=mk.read_glb(out / entry["mesh"])["normals"])
        check_part(entry, mesh, problem, where)

    return check


if __name__ == "__main__":
    main()
