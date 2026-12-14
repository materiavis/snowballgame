--!strict
-- Writes world/kits/world1.rbxmx from every set folder of tools/kit/world1 (zone01, zone02, ...,
-- stations). Run from the repository root:
--   lune run tools/kit/world1/buildkit
-- The kit file is generated, never edited or merged by hand: run this again after every merge of
-- main into a branch, and on a Git conflict in the kit file take either side and run it (#182).
-- How the sets are joined, in which order, and what makes it fail: KitSets.luau. On any problem
-- nothing is written. tests/kit/KitSets.spec.luau fails when the committed kit file is not what
-- this script writes.

local fs = require("@lune/fs")
local process = require("@lune/process")

local KitSets = require("./KitSets")
local Rules = require("../../../src/shared/Config/WorldRules")

local KIT = "world1"
local OUT_DIR = "world/kits"
local OUT_FILE = `{OUT_DIR}/{KIT}.rbxmx`

-- Paths are relative to the repository root, so refuse to guess elsewhere.
if not (fs.isDir(`tools/kit/{KIT}`) and fs.isFile("rokit.toml")) then
	print(`buildkit: run from the repository root: lune run tools/kit/{KIT}/buildkit`)
	process.exit(2)
end

local result = KitSets.make(".", KIT, Rules :: any)
print(`buildkit: sets in kit order: {table.concat(result.sets, ", ")}`)
if not result.ok then
	print(`buildkit: {#result.problems} problem(s), nothing written:`)
	for _, text in result.problems do
		print(`  {text}`)
	end
	process.exit(1)
end

if not fs.isDir(OUT_DIR) then
	fs.writeDir(OUT_DIR)
end
fs.writeFile(OUT_FILE, result.contents :: string)

print(`buildkit: wrote {OUT_FILE} with {#result.built} templates`)
for _, name in result.waiting do
	print(`buildkit: waiting for upload: {name}`)
end
