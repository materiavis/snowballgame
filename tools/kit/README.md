# Building kits

Building kits are made by the `asset-builder` agent (`.claude/agents/asset-builder.md`) and used
by the `world-builder` (`tools/world/`). The kit check and the kit format know no game: the
game's own names come from its world rules, `src/shared/Config/WorldRules.luau`. The kit format
itself is in `tools/world/README.md`, section "Kit".

## Files

A kit is made of **sets**. A set is one folder with everything one asset task builds: one zone,
or the stations. Two people who build two sets never write the same file.

| File | What it is |
|---|---|
| `KitContract.luau` | The kit check. Says what is wrong with a kit file, by the world rules and the upload lists. |
| `<kit>/<set>/` | One folder per set: `zone01`, `zone02`, ..., `stations`. |
| `<kit>/<set>/generate.py` | The set's generator. Writes the `.glb` files outside the repository and `parts.json`. |
| `<kit>/<set>/check.py` | The set's mesh check (triangle budget, origin, size, front +Z, UV, texture, boxes). |
| `<kit>/<set>/render.py` | The set's previews and gallery sheets. |
| `<kit>/<set>/parts.json` | Every template of the set: part, variant, seed, size, triangle count. Written by the generator. |
| `<kit>/<set>/upload-list.json` | Asset IDs a human uploaded for this set (see below). |
| `<kit>/<set>/factor.json` | Optional: a factor per template, applied when the kit is built (see below). |
| `<kit>/shared/` | Code every set uses: mesh helpers and palette, set helpers, shared checks, gallery renderer. Holds no value of one zone or set. |
| `<kit>/buildkit.luau` | Joins all sets into the kit file: `lune run tools/kit/<kit>/buildkit`. |
| `<kit>/KitSets.luau` | The join itself (order, what makes it fail). Knows no kit name. |
| `world/kits/<kit>.rbxmx` | The kit file. **Generated** by `buildkit`, never edited or merged by hand. |

`.glb` exports, previews and the gallery are binary files and live in Materiavis Files under
`AI-Output/kits/<kit>/`, never in this repository.

Tests: `tests/kit/KitContract.spec.luau` (the check with invented rules, a kit-to-zone round trip
through the world-builder, plus every real kit in `world/kits/` against the upload lists of all
its sets) and `tests/kit/KitSets.spec.luau` (the join with an invented kit, and that every
committed kit file is exactly what `buildkit` builds).

## Flow

```txt
issue (asset task) -> new set folder -> generator -> .glb + gallery in Files -> PR (round 1)
                   -> human uploads in Studio (group Materiavis), fills the set's upload-list.json
                   -> buildkit joins all sets into world/kits/<kit>.rbxmx -> kit check -> PR (round 2)
```

Commands of one set, from the repository root (`<out>` is a folder outside the repository):

```sh
python tools/kit/<kit>/<set>/generate.py --out <out>
python tools/kit/<kit>/<set>/check.py --out <out>
python tools/kit/<kit>/<set>/render.py --out <out>
lune run tools/kit/<kit>/buildkit
```

## Adding a zone

Adding a zone means adding one folder, `tools/kit/<kit>/zone<NN>/`. No file outside it changes,
except the generated kit file.

1. Create `zone<NN>/` with `generate.py`, `check.py` and `render.py`. Start from the files of an
   existing zone set; they import the shared code with
   `sys.path.insert(0, str(HERE.parent / "shared"))`.
2. Put everything of this zone into the set: zone number, parts, sizes, seeds, shapes, the
   sizes the check compares with, the gallery sheets. Template names are unique in the whole kit.
3. Never change `shared/` for a zone. If the shared code does not fit, stop and report it: a
   change there needs its own issue, and it must leave every existing mesh byte-identical
   (`glbSha256` in every `parts.json`).
4. `buildkit` finds the new folder by itself (every folder with a `parts.json` is a set).

## The kit file is generated, never merged by hand

`world/kits/<kit>.rbxmx` holds the templates of all sets, so two branches that each add a set
both change it. Git cannot merge it correctly: the file numbers its objects from top to bottom.

- Never edit the kit file and never resolve a conflict in it by hand.
- After every merge of `main` into your branch, run `lune run tools/kit/<kit>/buildkit` and
  commit the result.
- On a Git conflict in the kit file: take either side (`git checkout --ours` or `--theirs` on
  the file), run `buildkit`, commit the result. The sets are the source; the conflict is gone
  as soon as the file is written again.
- `lune run tests` fails when the committed kit file differs from what `buildkit` builds, and the
  message says to run `buildkit`. So a stale kit file never reaches `main`.

## How buildkit joins the sets

Order of the templates in the kit file (fixed, so the same sets always give the same bytes):

1. sets named `zone<NN>`, by zone number;
2. every other set, by name;
3. inside a set, the order of its `parts.json`.

`buildkit` writes nothing and lists every problem when:

- a template name is in two sets (or twice in one),
- an upload entry has no template in its own set,
- an upload entry belongs to a template without a mesh,
- a `parts.json` or `upload-list.json` is not valid, a template has no foot (`primaryPart`), or
  the kit check fails.

A template with a mesh but without an upload entry stays out of the kit file and is listed as
`waiting for upload`. A template without a mesh (a marker) needs no upload.

Generators build front +Z, but Roblox's mesh importer turns an imported mesh 180° about Y (its
front becomes −Z). So the join turns each `Mesh` back by 180° about Y around its `meshCentre`,
and mesh and boxes agree without a new upload. Boxes and attachments are not turned (#192).

## Factor at build time

`tools/kit/<kit>/<set>/factor.json`, optional (#265). It gives an uploaded mesh a new size without
a new upload:

```json
{
  "Reed_1": { "factor": 0.8333, "source": "owner decision, issue or PR" }
}
```

The join scales that template about its origin (bottom centre, so the foot stays on the ground):
mesh `Size`/`InitialSize` and centre, every box's size and position, every attachment's position,
and the size-dependent attributes of a box (the world rules' `PositiveAttributes` for its tags).
Values are rounded to 4 decimals. Names, tags, `ScaleMin`/`ScaleMax` and the asset IDs stay;
`parts.json` and the `.glb` stay as the generator wrote them. Without the file, or for a template
not in it, the kit file is byte-identical. `buildkit` fails on a factor that is not a positive
number, an unknown field, or a template that is not in the same set.

## Upload list

`tools/kit/<kit>/<set>/upload-list.json`, one per set. Only a human writes it, after uploading
the meshes of that set in Roblox Studio under the group Materiavis. One entry per uploaded mesh,
keyed by template name:

```json
{
  "Rock_1": { "meshId": 1234567890, "textureId": 1234567891 },
  "Rock_2": { "meshId": 1234567892, "textureId": null }
}
```

IDs are numbers, not `rbxassetid://` strings. The kit check fails on any MeshId or TextureID in a
kit that is not in the upload list of one of its sets.

## What the kit check checks

1. The kit root is a Folder with at least one template, and only templates (Models) in it, with
   unique names.
2. Every template has a PrimaryPart inside it that is not rotated (the foot).
3. `ScaleMin` / `ScaleMax` are positive, min not above max.
4. Tags sit on the kind of object the world rules ask for, never on a MeshPart. No start tag and
   no zone number in a kit. Attributes from `PositiveAttributes` are positive, and a template
   that carries one is not scalable (the world-builder does not scale attributes).
5. No scripts and no `SpecialMesh` / `BlockMesh`.
6. MeshParts are Anchored with CanCollide, CanQuery and CanTouch off; every other part is
   invisible (Transparency 1) and Anchored.
7. Every MeshId and TextureID is an `rbxassetid://` from the upload lists.
