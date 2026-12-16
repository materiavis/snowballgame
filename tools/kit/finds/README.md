# Kit `finds`

Find models (issue #179): one template per find id of `Config.Finds.Items`, one mesh each.
Kit format: `tools/world/README.md`, section "Kit". Folder rules: `tools/kit/README.md`.

| Template | Seed | Size (w x h x d, studs) | Budget |
|---|---|---|---|
| `ChocolateBar_1` | 17901 | 1.7 x 2.5 x 0.6 | 400 |
| `Edelweiss_1` | 17902 | 2.5 x 2.5 x 0.8 | 400 |
| `RockCrystal_1` | 17903 | 1.8 x 2.5 x 1.8 | 400 |
| `GoldenCowbell_1` | 17904 | 2.0 x 2.5 x 1.5 | 400 |
| `YetiFootprint_1` | 17905 | 2.0 x 2.5 x 0.6 | 400 |

`PineCone` is **Not ready** in the issue (open question 1) and is not built. It is listed under
`notBuilt` in `parts.json`, not under `templates`, and has no seed and no mesh.

Triangle counts and file hashes are in `parts.json` (written by the generator).

## Files

| File | What it does |
|---|---|
| `meshkit.py` | Lofted shapes, the palette texture (256 x 128), light baked into UVs, GLB writer. |
| `generate.py` | Builds the five meshes from their seeds, writes `.glb`, the palette and `parts.json`. |
| `check.py` | Triangle budget, size, origin, front +Z, UVs, texture; nothing in the part list the issue does not give. |
| `render.py` | Previews and the gallery (own rasteriser, no other tool). |
| `requirements.txt` | Pinned versions, so the same seed gives the same bytes. |

| `upload-list.json` | Asset IDs of the uploaded meshes and the shared palette. Only a human writes it (Gate 2). |
| `buildkit.luau` | Writes `world/kits/finds.rbxmx` from `parts.json` and `upload-list.json`, after the kit check. |

## Kit file (round 2)

```sh
lune run tools/kit/finds/buildkit            # writes world/kits/finds.rbxmx
lune run tools/kit/finds/buildkit --check    # writes nothing; fails if the kit file is out of date
```

Every template is a Model named after the find, with two children:

| Child | What it is |
|---|---|
| `Mesh` | The `MeshPart`: only the look. Anchored, `CanCollide`, `CanQuery` and `CanTouch` off. `Size` and `InitialSize` are the `meshSize` of `parts.json`. It sits at the `meshCentre` of `parts.json`, turned exactly 180° about Y, because the Roblox mesh importer turns the mesh's front from +Z to −Z (D4 in `docs/kits/welt1-plan.md`, #203). |
| `Foot` | The `PrimaryPart`: invisible, anchored, unrotated, as wide and deep as the mesh and 0.25 studs high. Its underside is the mesh's underside (y 0). It blocks nothing and is not found by queries or touches. |

No tags, no attributes, no scale range and no collision, as the issue says. The script stops if
`parts.json` gives a find any of these, if the upload list names a template `parts.json` does
not have, or if two finds share a mesh ID. A template without an upload entry stays out of the
kit file and is printed as waiting for upload.

## Commands

There is no `python` in `PATH` on the build machine; `uv` runs Python 3.12. From the repository
root, with `build/kit-finds` as the output folder (`build/*` is git-ignored; binary files never
go into the repo):

```sh
uv run --python 3.12 --with-requirements tools/kit/finds/requirements.txt python tools/kit/finds/generate.py --out build/kit-finds
uv run --python 3.12 --with-requirements tools/kit/finds/requirements.txt python tools/kit/finds/check.py --out build/kit-finds
uv run --python 3.12 --with-requirements tools/kit/finds/requirements.txt python tools/kit/finds/render.py --out build/kit-finds
uv run --python 3.12 python tools/files/upload.py build/kit-finds AI-Output/kits/finds/
```

The upload needs `NC_AGENT_APP_PASSWORD` in the environment (ADR 0018). Add `--overwrite` to
replace files of an earlier round.

## Output folder

```txt
build/kit-finds/
  finds_palette.png        the one texture of the kit
  glb/<Template>.glb       one mesh per find, texture embedded
  preview/<Template>.png   one picture per find
  gallery/01_sizes.png             all finds next to the reference sizes of the issue
  gallery/02_views_<Part>.png      front, side, back, game camera
  gallery/03_small_sizes.png       finds stuck in the zone 1 and the zone 10 ball
```

## Assumptions in the gallery

The issue gives the angle of the game camera (above and behind, about 30 degrees down) but no
distance and no field of view. `render.py` uses the Roblox default field of view (70) and
14 studs to the find (14 studs plus the ball's diameter on the small-size sheet), and prints
these numbers on the sheets. How the client turns a find that sticks in the ball is decided in
the follow-up issue; the sheet stands each find upright on the ball's surface, sunk in by 12 %
of its size.
