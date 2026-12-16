"""Mesh check of set zone07 of the world1 kit (issue #152).

    python tools/kit/world1/zone07/check.py --out <folder written by zone07/generate.py>

Checks every template in tools/kit/world1/zone07/parts.json against its .glb: triangle budget,
origin at the bottom centre, size, front +Z, UVs, texture, normals, and the contact boxes the kit
file will get (tags, KnockOverSize, scale range). Exits with 1 and lists every problem if one
fails. The checks every zone shares are in ../shared/meshcheck.py; here are only the sizes of
issue #152 (starting values, plan F17 / D2) and what single parts of this zone need.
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

ZONE = 7
VARIANTS = 2  # 2 seeds per obstacle (plan F13)
BALL_MAX = 9.64  # D(7): the ball in zone 7 grows from 3.86 to 9.64 (issue #152)
KNOCK_RATIO = 3  # the ball knocks a part over from 3 x KnockOverSize (issue #152)
# Issue #152, section Parts: part -> (kind, height, budget, scale range or None).
# Knock-over parts carry KnockOverSize = their height; fixed parts carry none.
SPEC = {
    "AvalancheSnowball": ("knock-over", 2.50, 400, None),
    "AvalancheSign": ("fixed", 4.00, 400, None),
    "SnappedFir": ("knock-over", 3.00, 400, None),
    "AvalancheBarrier": ("fixed", 10.00, 1200, (1.0, 1.3)),
    "AvalancheDebris": ("fixed", 7.50, 1200, (1.0, 1.3)),
}


def check_part(entry, mesh, problem, where):
    part = entry.get("part")
    size = mesh["size"]
    if part == "AvalancheSign":
        check_sign(entry, mesh, problem, where)
    if part == "AvalancheBarrier":
        # Front +Z: the wooden beams run along X and sit in front of the posts they hang on.
        beams = mesh["positions"][mesh["bands"] == mk.WOOD]
        posts = mesh["positions"][mesh["bands"] == mk.TRUNK]
        if len(beams) == 0 or len(posts) == 0:
            problem(where, "needs beams (wood) and posts (trunk)")
            return
        extent = beams.max(axis=0) - beams.min(axis=0)
        if not (extent[0] > 2 * extent[2] and size[0] > size[2]):
            problem(where, "the barrier's beams must run along X (front +Z)")
        if not beams[:, 2].mean() > posts[:, 2].mean():
            problem(where, "the beams must sit on the front (+Z) of the posts")


def check_sign(entry, mesh, problem, where):
    """A board on a post, facing +Z: measured on the red rim of the board and the wooden post."""
    positions, bands = mesh["positions"], mesh["bands"]
    red, wood = positions[bands == mk.RED], positions[bands == mk.WOOD]
    if len(red) == 0 or len(wood) == 0:
        problem(where, "needs a board (red rim) and a wooden post")
        return
    extent = red.max(axis=0) - red.min(axis=0)
    if not extent[0] > 3 * extent[2]:
        problem(where, "the board must face +Z (wide along X, thin along Z)")
    if not red[:, 2].mean() > wood[:, 2].mean():
        problem(where, "the board must sit on the front (+Z) of the post")
    board, post = entry.get("board") or {}, entry.get("post") or {}
    numbers = [board.get("bottom"), board.get("top"), post.get("from"), post.get("to")]
    if any(not isinstance(n, (int, float)) for n in numbers):
        problem(where, "parts.json needs post (from, to) and board (bottom, top)")
        return
    if red[:, 1].min() < board["bottom"] - TOL or red[:, 1].max() > board["top"] + TOL:
        problem(where, f"the board reaches {red[:, 1].min():.3f}..{red[:, 1].max():.3f}, outside {board['bottom']}..{board['top']}")
    if post["from"] != 0.0 or not 0.0 < post["to"] < board["top"] <= entry["height"] + TOL:
        problem(where, f"post {post} and board {board} must stack inside the height {entry['height']}")


def main():
    parts, out = meshcheck.check_arguments(__doc__, HERE)
    problems, rows = meshcheck.check_obstacle_set(parts, out, SPEC, ZONE, VARIANTS, check_part)
    for part, (kind, height, _, _) in SPEC.items():
        # Issue #152: a knock-over part is at most D(7) / 3 = 3.21 high, or the ball never knocks it over.
        if kind == "knock-over" and KNOCK_RATIO * height > BALL_MAX + TOL:
            problems.append(f"{part}: KnockOverSize {height} is never reached by a ball of {BALL_MAX}")
    meshcheck.report(problems, rows)


if __name__ == "__main__":
    main()
