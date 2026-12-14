"""Mesh check of set zone01 of the world1 kit (issue #142, F14).

    python tools/kit/world1/zone01/check.py --out <folder written by zone01/generate.py>

Checks every template in tools/kit/world1/zone01/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the contact boxes the kit
file will get (tags, KnockOverSize, scale range). Exits with 1 and lists every problem if one
fails. The checks every zone shares are in ../shared/meshcheck.py; here are only the sizes of
issue #142 and what the signpost needs.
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

ZONE = 1
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
# Issue #142, section Parts (F14): part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "Taennchen": ("fixed", 4.00, 400, (1.0, 1.3)),
    "LargeFir": ("fixed", 7.69, 1200, (1.0, 1.3)),
    "SmallRock": ("fixed", 2.00, 400, (1.0, 1.3)),
    "RockBlock": ("fixed", 5.76, 1200, (1.0, 1.3)),
    "Signpost": ("fixed", 4.00, 400, None),
    "Pebble": ("knock-over", 0.93, 200, None),
    "PineCone": ("knock-over", 0.50, 200, None),
}
# Signpost: post from 0 to 2.50, the signs between 2.50 and 4.00, one sign size.
SIGN_ZONE = (2.50, 4.00)


def check_part(entry, mesh, problem, where):
    if entry.get("part") != "Signpost":
        return
    # Front +Z: the signpost boards face the front, so the post is wider along X than deep.
    size = mesh["size"]
    if not size[0] > 2 * size[2]:
        problem(where, "signpost boards must face +Z (wide along X, thin along Z)")
    check_signpost(entry, mesh["positions"], mesh["uvs"], problem, where)


def check_signpost(entry, positions, uvs, problem, where):
    """Post 0..2.50, signs inside 2.50..4.00, one sign size (from parts.json and the mesh)."""
    post = entry.get("post", {})
    if (post.get("from"), post.get("to")) != (0.0, SIGN_ZONE[0]):
        problem(where, f"post must run from 0 to {SIGN_ZONE[0]}, is {post}")
    sign = entry.get("sign") or {}
    if any(not isinstance(sign.get(k), (int, float)) or sign[k] <= 0 for k in ("length", "height", "depth")):
        problem(where, "parts.json needs the one sign size (length, height, depth)")
    signs = entry.get("signs", [])
    if not 1 <= len(signs) <= 3:
        problem(where, f"needs 1 to 3 signs, has {len(signs)}")
    for i, s in enumerate(signs):
        if s["bottom"] < SIGN_ZONE[0] - TOL or s["top"] > SIGN_ZONE[1] + TOL:
            problem(where, f"sign {i + 1} spans {s['bottom']}..{s['top']}, must stay inside {SIGN_ZONE[0]}..{SIGN_ZONE[1]}")
    spans = [round(s["top"] - s["bottom"], 1) for s in signs]
    if len(set(spans)) > 1:
        problem(where, f"signs differ in height {spans}; there is one sign size")
    # Measured on the mesh: the red arrow tips only sit on signs, so they must be in the zone.
    red = mk.band_of_uv(uvs) == mk.RED
    if red.any():
        ys = positions[red][:, 1]
        if ys.min() < SIGN_ZONE[0] - TOL or ys.max() > SIGN_ZONE[1] + TOL:
            problem(where, f"sign tips reach {ys.min():.3f}..{ys.max():.3f}, outside {SIGN_ZONE[0]}..{SIGN_ZONE[1]}")
    else:
        problem(where, "no sign found on the mesh (red arrow tips)")


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    problems, rows = meshcheck.check_obstacle_set(parts, out, SPEC, ZONE, VARIANTS, check_part)
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
