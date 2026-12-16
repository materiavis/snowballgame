"""Mesh check of the eggs kit (issues #174 Egg1 and #177 Egg2).

    python tools/kit/eggs/check.py --out <folder written by generate.py>

Reads every exported .glb with trimesh (an independent reader, not the writer of this kit) and
checks it against tools/kit/eggs/parts.json and its issue: triangle budget, origin at the bottom
centre, size, egg shape, front +Z, UVs, texture, normals and winding, that the template
carries no scale range, tag or attribute, and that its only invisible part is the foot. Exits with 1 and lists every problem if one fails.
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
import trimesh
from PIL import Image

HERE = Path(__file__).resolve().parent
TOL = 1e-3
TEX_W, TEX_H, BAND_ROWS, BAND_PAD = 256, 128, 16, 2
# Section Parts of the issues: template -> (size w x h x d, triangle budget, palette band of
# the front mark, its name). Egg1 (#174): a red dot, band 2 ("dot"). Egg2 (#177): a white
# flake, band 0 ("shell", of which Egg2 only uses the white end, for its flakes).
SPEC = {
    "Egg1_1": ((2.5, 3.5, 2.5), 1200, 2, "red front dot"),
    "Egg2_1": ((2.5, 3.5, 2.5), 1200, 0, "white front flake"),
}


def embedded_png(data: bytes) -> bytes:
    json_len = struct.unpack_from("<I", data, 12)[0]
    document = json.loads(data[20 : 20 + json_len])
    blob = data[20 + json_len + 8 :]
    view = document["bufferViews"][document["images"][0]["bufferView"]]
    return blob[view.get("byteOffset", 0) : view.get("byteOffset", 0) + view["byteLength"]]


def check(parts: dict, out: Path) -> tuple[list[str], list[str]]:
    problems: list[str] = []
    rows: list[str] = []

    texture = parts["texture"]
    palette_path = out / texture["file"]
    if not palette_path.exists():
        problems.append(f"texture: {palette_path} missing")
        palette_bytes = b""
    else:
        palette_bytes = palette_path.read_bytes()
        if hashlib.sha256(palette_bytes).hexdigest() != texture["sha256"]:
            problems.append("texture: sha256 differs from parts.json")
        image = Image.open(io.BytesIO(palette_bytes))
        if image.format != "PNG" or image.size != (TEX_W, TEX_H):
            problems.append(f"texture: must be a {TEX_W} x {TEX_H} PNG, is {image.format} {image.size}")

    names = [entry["template"] for entry in parts["templates"]]
    if sorted(names) != sorted(SPEC):
        problems.append(f"templates {names} do not match the issue {sorted(SPEC)}")

    for entry in parts["templates"]:
        name = entry["template"]

        def problem(text: str, name=name):
            problems.append(f"{name}: {text}")

        if name not in SPEC:
            continue
        size, budget, front_band, front_name = SPEC[name]
        if not isinstance(entry.get("seed"), int):
            problem("no fixed integer seed in parts.json")
        if entry.get("scaleMin") is not None or entry.get("scaleMax") is not None:
            problem("the issue gives no scale range")
        if entry.get("tags") or entry.get("attributes"):
            problem("the issue gives no tags and no attributes")
        if entry.get("budget") != budget:
            problem(f"budget in parts.json {entry.get('budget')} is not the issue's {budget}")

        # The foot: the only invisible part (decision on #174: no collision part on the egg). An
        # untagged plate that does not collide, centred, underside at y = 0, footprint of the issue.
        boxes = entry.get("boxes", [])
        if len(boxes) != 1 or boxes[0].get("name") != "Foot" or boxes[0].get("primaryPart") is not True:
            problem("exactly one box expected, the foot marked primaryPart")
        else:
            foot = boxes[0]
            foot_size, foot_position = foot.get("size", []), foot.get("position", [])
            if foot.get("collide") is not False:
                problem("the foot must not collide (the egg station carries the collision)")
            if foot.get("tags") or foot.get("attributes"):
                problem("the foot carries no tags and no attributes")
            if len(foot_size) != 3 or len(foot_position) != 3 or min(foot_size) <= 0.0:
                problem("the foot needs a positive size [x, y, z] and a position [x, y, z]")
            else:
                if abs(foot_position[1] - foot_size[1] / 2.0) > TOL:
                    problem("the underside of the foot must be at y = 0")
                if abs(foot_position[0]) > TOL or abs(foot_position[2]) > TOL:
                    problem("the foot must be centred under the egg")
                if abs(foot_size[0] - size[0]) > TOL or abs(foot_size[2] - size[2]) > TOL:
                    problem(f"foot footprint {foot_size[0]} x {foot_size[2]}, issue {size[0]} x {size[2]}")

        path = out / entry["mesh"]
        if not path.exists():
            problem(f"{path} missing")
            continue
        data = path.read_bytes()
        if hashlib.sha256(data).hexdigest() != entry["glbSha256"]:
            problem("glb sha256 differs from parts.json")
        if embedded_png(data) != palette_bytes:
            problem("the texture in the glb is not the kit palette")

        scene = trimesh.load(path, process=False)
        geometries = list(scene.geometry.values()) if isinstance(scene, trimesh.Scene) else [scene]
        if len(geometries) != 1:
            problem(f"one mesh expected, found {len(geometries)}")
            continue
        mesh = geometries[0]
        positions = np.asarray(mesh.vertices, dtype=np.float64)
        faces = np.asarray(mesh.faces, dtype=np.int64)

        # Triangles.
        triangles = len(faces)
        if triangles > budget:
            problem(f"{triangles} triangles, budget {budget}")
        if triangles != entry["triangles"]:
            problem(f"{triangles} triangles in the glb, {entry['triangles']} in parts.json")

        # Origin at the bottom centre and size.
        lo, hi = positions.min(axis=0), positions.max(axis=0)
        if abs(lo[1]) > TOL:
            problem(f"bottom at y = {lo[1]:.4f}, must be 0")
        centre = (lo + hi) / 2.0
        if abs(centre[0]) > TOL or abs(centre[2]) > TOL:
            problem(f"not centred on the origin: x {centre[0]:.4f}, z {centre[2]:.4f}")
        measured = hi - lo
        if np.any(np.abs(measured - np.array(size)) > TOL):
            problem(f"size {np.round(measured, 4).tolist()}, issue {list(size)}")
        if np.any(np.abs(measured - np.array(entry["meshSize"])) > TOL):
            problem("meshSize in parts.json differs from the glb")

        # Egg shape: widest below the middle, slimmer at the top.
        radial = np.hypot(positions[:, 0], positions[:, 2])
        widest_y = positions[np.argmax(radial), 1]
        if widest_y >= size[1] / 2.0:
            problem(f"widest at y = {widest_y:.3f}, an egg is wider below the middle ({size[1] / 2.0})")

        # UVs: inside [0, 1], every triangle inside one palette band, inside its padded rows.
        uv = np.asarray(mesh.visual.uv, dtype=np.float64).copy()
        uv[:, 1] = 1.0 - uv[:, 1]  # trimesh flips V on load; back to glTF image rows
        if len(uv) != len(positions):
            problem("UV count differs from the vertex count")
            continue
        if uv.min() < 0.0 or uv.max() > 1.0:
            problem("UVs outside 0..1")
        rows_px = uv[:, 1] * TEX_H
        band = np.floor(rows_px / BAND_ROWS).astype(int)
        inside = rows_px - band * BAND_ROWS
        if np.any(inside < BAND_PAD) or np.any(inside > BAND_ROWS - BAND_PAD):
            problem("UV rows leave the inner rows of their palette band (bleeding)")
        cols_px = uv[:, 0] * TEX_W
        if cols_px.min() < 0.5 - TOL or cols_px.max() > TEX_W - 0.5 + TOL:
            problem("UV columns leave the texel centres")
        face_bands = band[faces]
        if np.any(face_bands.min(axis=1) != face_bands.max(axis=1)):
            problem("a triangle spans two palette bands (colours would smear)")

        # Normals unit length and on the side of the face; winding outward.
        normals = np.asarray(mesh.vertex_normals, dtype=np.float64)
        if np.any(np.abs(np.linalg.norm(normals, axis=1) - 1.0) > 1e-3):
            problem("normals are not unit length")
        tri = positions[faces]
        face_normals = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        agree = np.einsum("ij,ij->i", face_normals, normals[faces].mean(axis=1))
        if np.any(agree <= 0.0):
            problem(f"{int(np.sum(agree <= 0))} triangles wind against their normals")
        volume = float(np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() / 6.0)
        if volume <= 0.0:
            problem(f"signed volume {volume:.3f}: faces point inwards")

        # Front +Z: the front mark of the template (a dot or a flake) centred on +Z (x = 0).
        marks = np.unique(faces[face_bands[:, 0] == front_band])
        front = marks[(positions[marks, 2] > 0.5) & (np.abs(positions[marks, 0]) < 0.4)]
        if len(front) == 0:
            problem(f"no {front_name} on +Z")
        else:
            dot_centre = positions[front].mean(axis=0)
            if abs(dot_centre[0]) > 0.02 or dot_centre[2] <= 0.0:
                problem(f"{front_name} not centred on +Z: x {dot_centre[0]:.3f}, z {dot_centre[2]:.3f}")

        rows.append(
            f"{name}: seed {entry['seed']}, {triangles} / {budget} triangles, "
            f"size {np.round(measured, 4).tolist()}, widest at y {widest_y:.3f}, volume {volume:.3f}"
        )
    return problems, rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    parts = json.loads((HERE / "parts.json").read_text(encoding="utf-8"))
    problems, rows = check(parts, args.out)
    for row in rows:
        print(row)
    if problems:
        print(f"FAIL: {len(problems)} problem(s)")
        for text in problems:
            print(f"  - {text}")
        sys.exit(1)
    print("PASS")


if __name__ == "__main__":
    main()
