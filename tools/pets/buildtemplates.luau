--!strict
-- Writes the pet template file (PetTemplates.OutFile) from Config.Pets.Models. Run from the
-- repository root after every change of an asset ID or a box in Config.Pets.Models:
--   lune run tools/pets/buildtemplates
-- The file is generated, never edited or merged by hand; tests/pets/PetTemplates.spec.luau fails
-- when it is not what this script builds.

local fs = require("@lune/fs")
local process = require("@lune/process")

local PetTemplates = require("./PetTemplates")
local PetsConfig = require("../../src/shared/Config/Pets") :: any

if not fs.isFile("rokit.toml") then
	print(`buildtemplates: run from the repository root: {PetTemplates.Command}`)
	process.exit(2)
end

local result = PetTemplates.make(PetsConfig.Models)
if #result.built == 0 then
	print("buildtemplates: no pet has mesh ID, texture ID and box in Config.Pets.Models; nothing written")
	process.exit(1)
end

fs.writeFile(PetTemplates.OutFile, result.contents)
print(`buildtemplates: wrote {PetTemplates.OutFile} with {#result.built} templates: {table.concat(result.built, ", ")}`)
for _, text in result.skipped do
	print(`buildtemplates: no template for {text}`)
end
