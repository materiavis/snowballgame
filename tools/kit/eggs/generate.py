"""Generator of the eggs kit (issues #174 Egg1 and #177 Egg2: meshes, and the foot the kit file needs).

    python tools/kit/eggs/generate.py --out <folder outside the repo>

Writes <out>/glb/<Template>.glb and <out>/eggs_palette.png, and rewrites
tools/kit/eggs/parts.json. Same seed, same files: the only randomness is
np.random.default_rng(seed) of each template, and every number in parts.json is rounded.

Egg1 (issue #174, section Parts and Spielraum): a lathe egg 2.5 x 3.5 x 2.5 studs, slightly
wider below the middle. The pattern is geometry with one palette swatch per triangle:
a zigzag ridge band (ice blue gradient) around the middle, red dots above it, light sparkle
points on the top. Shading is baked into the palette by the vertex UVs; it only depends on the
height and how much a surface faces up, because the world-builder may turn the template.

Egg2 (issue #177, section Parts and Spielraum): the same lathe egg, same size and same palette
file. Ice-blue shell (the palette band Egg1 uses for its ridge), one plain red band around the
widest part and white six-pointed flakes above and below it. No colour is new: eggs_palette.png
is uploaded for Egg1 and stays byte-identical.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

import numpy as np

import eggmesh as em

HERE = Path(__file__).resolve().parent
ROUND = 4

# Issue #174, section Parts. Template -> spec. Seeds are fixed here and recorded in parts.json.
TEMPLATES = [
    {
        "template": "Egg1_1",
        "part": "Egg1",
        "variant": 1,
        "seed": 17401,
        "role": "prop (the egg model of egg 1, Alpen, zone 1)",
        "size": [2.5, 3.5, 2.5],
        "budget": 1200,
    },
    # Issue #177, section Parts.
    {
        "template": "Egg2_1",
        "part": "Egg2",
        "variant": 1,
        "seed": 17701,
        "role": "prop (the egg model of egg 2, Alpen, zone 5)",
        "size": [2.5, 3.5, 2.5],
        "budget": 1200,
    },
]

# Shape and pattern of Egg1 (Spielraum of issue #174: band height, dots, segments, rings).
SEGMENTS = 32  # multiple of 4: vertices sit on +-X and +-Z, so the box is exact
BULGE = 0.2  # widest ring below the middle (classic egg)
BOTTOM_PHI_DEG = [11.0, 22.0, 33.0, 45.0, 57.0, 68.0]
TOP_PHI_DEG = [118.0, 130.0, 142.0, 155.0, 167.0]
# Ridge band: three zigzag rings (lower edge, middle, upper edge), all with the same teeth.
RIDGE_Y = [1.70, 1.96, 2.22]
RIDGE_T = [0.0, 0.5, 1.0]
RIDGE_AMPLITUDE = 0.16
TEETH = SEGMENTS // 4  # 8 teeth around: big shapes, no fine lines
# Dots: one fixed on the front (+Z, it marks the front), the rest from the seed.
DOT_COUNT = 5
DOT_SEGMENTS = 12
FRONT_DOT = {"theta": 0.0, "y": 2.62, "radius": 0.27}
DOT_RADIUS = (0.22, 0.27)
DOT_Y = (2.55, 2.90)
DOT_GAP = 0.08  # clearance above the upper ridge edge
DOT_LIFT = (0.035, 0.028, -0.03)  # centre, inner ring, rim (rim sinks under the shell)
SPARKLE_COUNT = 5
SPARKLE_SEGMENTS = 6
SPARKLE_RADIUS = (0.11, 0.14)
SPARKLE_Y = (2.98, 3.24)
SPARKLE_LIFT = (0.02, -0.025)
# The foot (PrimaryPart of the template): an invisible plate under the egg with the footprint of
# the issue's size. Its underside is y = 0, where the egg touches the ground. It is no collision
# part (decision on #174: the egg station carries the collision), so it only has to be there;
# the thickness is a tooling value.
FOOT_THICKNESS = 0.25  # exact in binary, so the kit file holds clean numbers

# Shape and pattern of Egg2 (Spielraum of issue #177: band height, number of marks, segment and
# ring count). Same profile, segments and pole rings as Egg1, so both eggs have one silhouette.
# Colours are bands of the palette Egg1 already uses (the texture must not change):
EGG2_ICE = em.RIDGE  # shell: ice blue #3DA8FF .. #BDF0FF
EGG2_RED = em.DOT  # band: red #E8322C
EGG2_WHITE = em.SHELL  # flakes: the white end (#FFFFFF) of Egg1's shell gradient
# Shell gradient of the issue, "#BDF0FF -> #3DA8FF" read from the bottom to the top: the deep
# blue is on top, where the game camera looks, so the egg is not mistaken for the white Egg1 and
# the white flakes stand out.
EGG2_ICE_T = (1.0, 0.0)  # palette row at the bottom pole, at the top pole
# The red band: plain (no zigzag, unlike Egg1's ridge), from the widest ring upwards.
EGG2_BAND_HEIGHT = 0.44
EGG2_BAND_T = (0.0, 1.0)
EGG2_UPPER_PHI_DEG = [104.0]  # one ring between the band and Egg1's top rings: round outline
# Flakes: six-pointed stars. One fixed on the front (+Z, it marks the front), the rest from the seed.
FLAKE_POINTS = 6
FLAKE_NOTCH = 0.5  # radius of the notches between two points, as a share of the radius
FLAKE_SKIRT = 1.12  # the skirt under the star is a little wider, so its walls slant
FLAKE_LIFT = (0.035, 0.028, -0.03)  # centre, star outline, skirt (sinks under the shell)
EGG2_FRONT_FLAKE = {"theta": 0.0, "y": 2.47, "radius": 0.29}
EGG2_UPPER_COUNT = 5  # around the egg above the band, the front flake included
EGG2_UPPER_RADIUS = (0.23, 0.28)
EGG2_UPPER_Y = (2.38, 2.72)
EGG2_LOWER_COUNT = 3  # below the band
EGG2_LOWER_RADIUS = (0.2, 0.24)
EGG2_LOWER_Y = (0.62, 0.76)  # low enough that no lifted point leaves the 2.5 wide box
EGG2_FLAKE_GAP = 0.08  # clearance to the band


def zigzag(j_or_theta: float) -> float:
    """Triangle wave, -1 at the front (theta 0): a valley there, so the front dot has room."""
    phase = (j_or_theta / (2.0 * math.pi) * TEETH) % 1.0
    return -1.0 + 4.0 * phase if phase < 0.5 else 3.0 - 4.0 * phase


def light_of(normal: np.ndarray, y: float) -> float:
    sky = 0.5 + 0.5 * float(normal[1])
    occlusion = 0.85 + 0.15 * min(1.0, max(0.0, y / 1.2))
    return min(1.0, max(0.0, (0.7 + 0.3 * sky) * occlusion))


def shell_t(y: float, height: float) -> float:
    """Snow gradient #C9D2FF -> #FFFFFF: white from about two thirds up, so it reads snow-white."""
    return min(1.0, max(0.0, y / (0.7 * height))) ** 0.8


class Builder:
    def __init__(self, egg: em.Egg):
        self.egg = egg
        self.positions: list[np.ndarray] = []
        self.normals: list[np.ndarray] = []
        self.uvs: list[tuple[float, float]] = []
        self.faces: list[tuple[int, int, int]] = []
        self.materials: list[int] = []
        self.keys: dict[tuple, int] = {}

    def vertex(self, key, position, normal, material: int, t: float) -> int:
        full = (key, material, round(t, 6))
        index = self.keys.get(full)
        if index is None:
            index = len(self.positions)
            self.keys[full] = index
            self.positions.append(np.asarray(position, dtype=np.float64))
            self.normals.append(np.asarray(normal, dtype=np.float64))
            self.uvs.append(em.band_uv(material, t, light_of(normal, float(position[1]))))
        return index

    def face(self, a: int, b: int, c: int, material: int):
        self.faces.append((a, b, c))
        self.materials.append(material)

    def surface_vertex(self, ring: int, j: int, theta: float, phi: float, material: int, t: float) -> int:
        position = self.egg.point(theta, phi)
        normal = self.egg.normal(theta, phi)
        return self.vertex(("ring", ring, j % SEGMENTS), position, normal, material, t)

    def cap(self, name: str, theta: float, y: float, radius: float, segments: int, lifts, material: int):
        """A shallow round cap on the shell; its rim sinks under the shell (no z-fighting)."""
        egg = self.egg
        phi = egg.phi_at(y)
        e_theta, e_phi, around, along = egg.frame(theta, phi)
        rings = [0.0] + [radius * (k + 1) / (len(lifts) - 1) for k in range(len(lifts) - 1)]
        if len(lifts) == 3:
            rings = [0.0, 0.6 * radius, radius]
        indices = []
        for level, (r_local, lift) in enumerate(zip(rings, lifts)):
            count = 1 if level == 0 else segments
            row = []
            for k in range(count):
                alpha = 2.0 * math.pi * k / segments
                a, b = r_local * math.cos(alpha), r_local * math.sin(alpha)
                th, ph = theta + a / around, phi + b / along
                n = egg.normal(th, ph)
                p = egg.point(th, ph) + n * lift
                if level > 0:
                    outward = e_theta * math.cos(alpha) + e_phi * math.sin(alpha)
                    tilt = 0.35 if level < len(rings) - 1 else 0.8
                    n = n + tilt * outward
                    n = n / np.linalg.norm(n)
                row.append(self.vertex((name, level, k), p, n, material, 0.5))
            indices.append(row)
        centre = indices[0][0]
        first = indices[1]
        for k in range(segments):
            # Around the cap, alpha runs from e_theta to e_phi; seen from outside that is
            # counter-clockwise, so (centre, k, k+1) faces out.
            self.face(centre, first[k], first[(k + 1) % segments], material)
        for level in range(1, len(indices) - 1):
            inner, outer = indices[level], indices[level + 1]
            for k in range(segments):
                k1 = (k + 1) % segments
                self.face(inner[k], outer[k], outer[k1], material)
                self.face(inner[k], outer[k1], inner[k1], material)

    def flake(self, name: str, theta: float, y: float, radius: float, material: int, t: float):
        """A flat six-pointed star on the shell with a skirt that sinks under it (no z-fighting)."""
        egg = self.egg
        phi = egg.phi_at(y)
        e_theta, e_phi, around, along = egg.frame(theta, phi)
        count = 2 * FLAKE_POINTS
        centre_normal = egg.normal(theta, phi)
        centre = self.vertex((name, 0, 0), egg.point(theta, phi) + centre_normal * FLAKE_LIFT[0], centre_normal, material, t)
        star, skirt = [], []
        for k in range(count):
            # Points on even k; k = 0 and k = FLAKE_POINTS lie on the ring through the centre, so
            # the star is mirror-symmetric to the meridian (the front flake is centred on x = 0).
            alpha = 2.0 * math.pi * k / count
            reach = radius if k % 2 == 0 else radius * FLAKE_NOTCH
            outward = e_theta * math.cos(alpha) + e_phi * math.sin(alpha)
            for level, (scale, tilt, row) in enumerate(((1.0, 0.35, star), (FLAKE_SKIRT, 0.8, skirt)), start=1):
                a, b = scale * reach * math.cos(alpha), scale * reach * math.sin(alpha)
                th, ph = theta + a / around, phi + b / along
                n = egg.normal(th, ph)
                p = egg.point(th, ph) + n * FLAKE_LIFT[level]
                n = n + tilt * outward
                row.append(self.vertex((name, level, k), p, n / np.linalg.norm(n), material, t))
        for k in range(count):
            k1 = (k + 1) % count
            self.face(centre, star[k], star[k1], material)
            self.face(star[k], skirt[k], skirt[k1], material)
            self.face(star[k], skirt[k1], star[k1], material)


def build_egg1(spec: dict):
    width, height, _depth = spec["size"]
    egg = em.Egg(width, height, BULGE)
    rng = np.random.default_rng(spec["seed"])
    builder = Builder(egg)

    # Rings from the bottom to the top: (phi per vertex, material of the strip above, t).
    thetas = [2.0 * math.pi * j / SEGMENTS for j in range(SEGMENTS)]
    rings = []
    for deg in BOTTOM_PHI_DEG:
        rings.append(("plain", [math.radians(deg)] * SEGMENTS))
    rings.append(("plain", [egg.phi_widest] * SEGMENTS))
    for y_ring in RIDGE_Y:
        rings.append(("ridge", [egg.phi_at(y_ring + RIDGE_AMPLITUDE * zigzag(th)) for th in thetas]))
    for deg in TOP_PHI_DEG:
        rings.append(("plain", [math.radians(deg)] * SEGMENTS))
    ridge_first = len(BOTTOM_PHI_DEG) + 1
    ridge_last = ridge_first + len(RIDGE_Y) - 1

    def strip_material(i: int) -> int:
        return em.RIDGE if ridge_first <= i < ridge_last else em.SHELL

    def t_of(i: int, phi: float, material: int) -> float:
        if material == em.RIDGE:
            return RIDGE_T[i - ridge_first]
        return shell_t(egg.y(phi), height)

    bottom = builder.vertex(("pole", 0), (0.0, 0.0, 0.0), (0.0, -1.0, 0.0), em.SHELL, 0.0)
    top = builder.vertex(("pole", 1), (0.0, height, 0.0), (0.0, 1.0, 0.0), em.SHELL, 1.0)

    def v(i: int, j: int, material: int) -> int:
        j = j % SEGMENTS
        phi = rings[i][1][j]
        return builder.surface_vertex(i, j, thetas[j], phi, material, t_of(i, phi, material))

    for j in range(SEGMENTS):
        builder.face(bottom, v(0, j + 1, em.SHELL), v(0, j, em.SHELL), em.SHELL)
    for i in range(len(rings) - 1):
        m = strip_material(i)
        for j in range(SEGMENTS):
            a, b, c, d = v(i, j, m), v(i, j + 1, m), v(i + 1, j + 1, m), v(i + 1, j, m)
            builder.face(a, b, c, m)
            builder.face(a, c, d, m)
    last = len(rings) - 1
    for j in range(SEGMENTS):
        builder.face(v(last, j, em.SHELL), v(last, j + 1, em.SHELL), top, em.SHELL)

    # Dots above the ridge band.
    upper_edge = RIDGE_Y[-1]
    dots = [dict(FRONT_DOT)]
    spacing = 2.0 * math.pi / DOT_COUNT
    for k in range(1, DOT_COUNT):
        theta = spacing * k + float(rng.uniform(-0.14, 0.14))
        radius = float(rng.uniform(*DOT_RADIUS))
        y = float(rng.uniform(*DOT_Y))
        edge = upper_edge + RIDGE_AMPLITUDE * zigzag(theta)
        y = max(y, edge + radius + DOT_GAP)
        dots.append({"theta": theta, "y": y, "radius": radius})
    for k, dot in enumerate(dots):
        builder.cap(f"dot{k}", dot["theta"], dot["y"], dot["radius"], DOT_SEGMENTS, DOT_LIFT, em.DOT)

    # Sparkle points on the top, apart from each other.
    sparkles = []
    offset = float(rng.uniform(0.0, 2.0 * math.pi))
    for k in range(SPARKLE_COUNT):
        theta = offset + 2.0 * math.pi * k / SPARKLE_COUNT + float(rng.uniform(-0.3, 0.3))
        sparkles.append(
            {
                "theta": theta,
                "y": float(rng.uniform(*SPARKLE_Y)),
                "radius": float(rng.uniform(*SPARKLE_RADIUS)),
            }
        )
    for k, sparkle in enumerate(sparkles):
        builder.cap(
            f"sparkle{k}",
            sparkle["theta"],
            sparkle["y"],
            sparkle["radius"],
            SPARKLE_SEGMENTS,
            SPARKLE_LIFT,
            em.SPARKLE,
        )

    positions = np.array(builder.positions, dtype=np.float64)
    normals = np.array(builder.normals, dtype=np.float64)
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    uvs = np.array(builder.uvs, dtype=np.float64)
    faces = np.array(builder.faces, dtype=np.int64)
    pattern = {
        "segments": SEGMENTS,
        "rings": len(rings),
        "ridgeY": RIDGE_Y,
        "ridgeAmplitude": RIDGE_AMPLITUDE,
        "teeth": TEETH,
        "dots": [{key: round(value, ROUND) for key, value in d.items()} for d in dots],
        "sparkles": [{key: round(value, ROUND) for key, value in s.items()} for s in sparkles],
        "widestY": round(egg.y(egg.phi_widest), ROUND),
    }
    return positions, normals, uvs, faces, pattern


def build_egg2(spec: dict):
    width, height, _depth = spec["size"]
    egg = em.Egg(width, height, BULGE)
    rng = np.random.default_rng(spec["seed"])
    builder = Builder(egg)

    band_low = egg.y(egg.phi_widest)
    band_high = band_low + EGG2_BAND_HEIGHT
    # Rings from the bottom to the top, every ring level (the band is plain).
    phis = [math.radians(deg) for deg in BOTTOM_PHI_DEG]
    phis += [egg.phi_widest, egg.phi_at(band_high)]
    phis += [math.radians(deg) for deg in EGG2_UPPER_PHI_DEG + TOP_PHI_DEG]
    if any(b <= a for a, b in zip(phis, phis[1:])):
        raise ValueError("Egg2: rings are not in order from the bottom to the top")
    band_strip = len(BOTTOM_PHI_DEG)  # the strip above the widest ring
    thetas = [2.0 * math.pi * j / SEGMENTS for j in range(SEGMENTS)]

    def ice_t(y: float) -> float:
        return EGG2_ICE_T[0] + (EGG2_ICE_T[1] - EGG2_ICE_T[0]) * min(1.0, max(0.0, y / height))

    def v(i: int, j: int, material: int) -> int:
        j = j % SEGMENTS
        if material == EGG2_RED:
            t = EGG2_BAND_T[i - band_strip]
        else:
            t = ice_t(egg.y(phis[i]))
        return builder.surface_vertex(i, j, thetas[j], phis[i], material, t)

    bottom = builder.vertex(("pole", 0), (0.0, 0.0, 0.0), (0.0, -1.0, 0.0), EGG2_ICE, ice_t(0.0))
    top = builder.vertex(("pole", 1), (0.0, height, 0.0), (0.0, 1.0, 0.0), EGG2_ICE, ice_t(height))
    for j in range(SEGMENTS):
        builder.face(bottom, v(0, j + 1, EGG2_ICE), v(0, j, EGG2_ICE), EGG2_ICE)
    for i in range(len(phis) - 1):
        m = EGG2_RED if i == band_strip else EGG2_ICE
        for j in range(SEGMENTS):
            a, b, c, d = v(i, j, m), v(i, j + 1, m), v(i + 1, j + 1, m), v(i + 1, j, m)
            builder.face(a, b, c, m)
            builder.face(a, c, d, m)
    last = len(phis) - 1
    for j in range(SEGMENTS):
        builder.face(v(last, j, EGG2_ICE), v(last, j + 1, EGG2_ICE), top, EGG2_ICE)

    # Flakes above the band: the fixed front flake, the others around the egg from the seed.
    flakes = [dict(EGG2_FRONT_FLAKE)]
    spacing = 2.0 * math.pi / EGG2_UPPER_COUNT
    for k in range(1, EGG2_UPPER_COUNT):
        theta = spacing * k + float(rng.uniform(-0.14, 0.14))
        radius = float(rng.uniform(*EGG2_UPPER_RADIUS))
        y = max(float(rng.uniform(*EGG2_UPPER_Y)), band_high + radius + EGG2_FLAKE_GAP)
        flakes.append({"theta": theta, "y": y, "radius": radius})
    # Flakes below the band, in the gaps of the upper row (none straight under the front flake).
    spacing = 2.0 * math.pi / EGG2_LOWER_COUNT
    for k in range(EGG2_LOWER_COUNT):
        theta = spacing * (k + 0.5) + float(rng.uniform(-0.14, 0.14))
        radius = float(rng.uniform(*EGG2_LOWER_RADIUS))
        y = min(float(rng.uniform(*EGG2_LOWER_Y)), band_low - radius - EGG2_FLAKE_GAP)
        flakes.append({"theta": theta, "y": y, "radius": radius})
    for k, flake in enumerate(flakes):
        builder.flake(f"flake{k}", flake["theta"], flake["y"], flake["radius"], EGG2_WHITE, 1.0)

    positions = np.array(builder.positions, dtype=np.float64)
    normals = np.array(builder.normals, dtype=np.float64)
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    uvs = np.array(builder.uvs, dtype=np.float64)
    faces = np.array(builder.faces, dtype=np.int64)
    pattern = {
        "segments": SEGMENTS,
        "rings": len(phis),
        "bandY": [round(band_low, ROUND), round(band_high, ROUND)],
        "flakePoints": FLAKE_POINTS,
        "flakes": [{key: round(value, ROUND) for key, value in f.items()} for f in flakes],
        "widestY": round(egg.y(egg.phi_widest), ROUND),
    }
    return positions, normals, uvs, faces, pattern


# Part -> (build function, what marks the front; check.py tests for it).
BUILDERS = {
    "Egg1": (build_egg1, "red dot centred on +Z (x = 0) above the ridge band"),
    "Egg2": (build_egg2, "white flake centred on +Z (x = 0) above the red band"),
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    out: Path = args.out
    (out / "glb").mkdir(parents=True, exist_ok=True)

    png = em.palette_png_bytes()
    (out / "eggs_palette.png").write_bytes(png)

    entries = []
    for spec in TEMPLATES:
        build, front = BUILDERS[spec["part"]]
        positions, normals, uvs, faces, pattern = build(spec)
        data = em.write_glb(
            out / "glb" / f"{spec['template']}.glb", spec["template"], positions, normals, uvs, faces, png
        )
        stored = positions.astype("<f4").astype(np.float64)
        lo, hi = stored.min(axis=0), stored.max(axis=0)
        if np.any(np.abs((hi - lo) - np.array(spec["size"])) > 1e-4):
            raise ValueError(f"{spec['template']}: mesh size {(hi - lo).tolist()} is not the issue's {spec['size']}")
        entries.append(
            {
                "template": spec["template"],
                "part": spec["part"],
                "role": spec["role"],
                "variant": spec["variant"],
                "seed": spec["seed"],
                "mesh": f"glb/{spec['template']}.glb",
                "glbSha256": hashlib.sha256(data).hexdigest(),
                "triangles": int(len(faces)),
                "budget": spec["budget"],
                "size": spec["size"],
                "meshSize": [round(float(x), ROUND) for x in hi - lo],
                "meshCentre": [round(float(x), ROUND) for x in (hi + lo) / 2.0],
                "scaleMin": None,
                "scaleMax": None,
                "tags": [],
                "attributes": {},
                "boxes": [
                    {
                        "name": "Foot",
                        "primaryPart": True,
                        "collide": False,
                        "size": [spec["size"][0], FOOT_THICKNESS, spec["size"][2]],
                        "position": [0.0, FOOT_THICKNESS / 2.0, 0.0],
                        "tags": [],
                        "attributes": {},
                    }
                ],
                "front": front,
                "pattern": pattern,
            }
        )

    parts = {
        "kit": "eggs",
        "issue": 174,
        "units": "1 unit = 1 stud, Y up, front +Z, origin at the bottom centre",
        "texture": {
            "file": "eggs_palette.png",
            "size": [em.TEX_W, em.TEX_H],
            "sha256": hashlib.sha256(png).hexdigest(),
            "bands": em.MATERIAL_NAMES,
        },
        "templates": entries,
    }
    text = json.dumps(parts, indent=2) + "\n"
    (HERE / "parts.json").write_text(text, encoding="utf-8", newline="\n")
    for entry in entries:
        print(f"{entry['template']}: seed {entry['seed']}, {entry['triangles']} triangles, size {entry['meshSize']}")


if __name__ == "__main__":
    main()
