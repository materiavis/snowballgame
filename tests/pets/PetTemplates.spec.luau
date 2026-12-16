--!strict
-- Pet template file (#172, ADR 0013): the committed PetTemplates.rbxmx is exactly what
-- tools/pets builds from Config.Pets.Models, holds a Full and a Light MeshPart for every Egg 1
-- pet with the mesh, texture and size of Config, and leaves out what Config has no data for.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local T = require("../TestKit")
local PetTemplates = require("../../tools/pets/PetTemplates")
local PetsConfig = require("../../src/shared/Config/Pets") :: any

local Enum = (roblox :: any).Enum
local models = PetsConfig.Models
local VERSIONS = { "Full", "Light" }

local function uri(id: number): string
	return string.format("rbxassetid://%d", id)
end

local function rootOf(contents: string): any
	local roots = roblox.deserializeModel(contents)
	T.equal(#roots, 1, "one root, so Rojo mounts the file as one instance")
	return roots[1]
end

-- Config.Pets.Models with one field of one pet replaced.
local function modelsWith(kind: string, field: string, value: any): any
	local kinds = table.clone(models.Kinds)
	local entry = table.clone(kinds[kind])
	entry[field] = value
	kinds[kind] = entry
	local copy = table.clone(models)
	copy.Kinds = kinds
	return copy
end

return T.suite("tests/pets/PetTemplates (#172, ADR 0013)", function(test)
	test("the committed template file is what the generator builds from Config", function()
		local fix =
			`Run: {PetTemplates.Command} and commit the result (the file is generated, never edited or merged by hand)`
		T.isTrue(fs.isFile(PetTemplates.OutFile), `{PetTemplates.OutFile} is missing. {fix}`)
		-- Line endings are not content: a checkout with CRLF must not look like a stale file.
		local committed = string.gsub(fs.readFile(PetTemplates.OutFile), "\r\n", "\n")
		T.isTrue(
			committed == PetTemplates.make(models).contents,
			`{PetTemplates.OutFile} differs from Config.Pets.Models. {fix}`
		)
	end)

	test("the same Config gives the same bytes", function()
		T.isTrue(PetTemplates.make(models).contents == PetTemplates.make(models).contents, "two runs differ")
	end)

	test("the file sits in the controller folder under the name the client looks for", function()
		T.equal(PetTemplates.OutFile, "src/places/social/client/PetFollowController/PetTemplates.rbxmx")
		T.equal(rootOf(fs.readFile(PetTemplates.OutFile)).Name, "PetTemplates")
		local controller = fs.readFile("src/places/social/client/PetFollowController/init.luau")
		T.isTrue(
			string.find(controller, "script:FindFirstChild(PetVisuals.TemplatesName)", 1, true) ~= nil,
			"the controller reads the folder as its own child"
		)
	end)

	test("AC1: every Egg 1 pet has a Full and a Light template with the IDs and size of Config", function()
		local root = rootOf(fs.readFile(PetTemplates.OutFile))
		T.equal(root.ClassName, "Folder")
		local count = 0
		for kind, pet in PetsConfig.Catalogue do
			if pet.Egg ~= 1 then
				continue
			end
			local entry = models.Kinds[kind]
			local folder = root:FindFirstChild(kind)
			T.isTrue(folder ~= nil, `{kind} has a template folder`)
			for _, version in VERSIONS do
				local what = `{kind}.{version}`
				local part = folder:FindFirstChild(version)
				T.isTrue(part ~= nil and part.ClassName == "MeshPart", `{what} is a MeshPart`)
				T.equal(part.MeshContent.Uri, uri(entry.MeshIds[version]), `{what} mesh`)
				T.equal(part.TextureContent.Uri, uri(entry.TextureId), `{what} texture`)
				local size = entry[version].Size
				for axis, name in { "X", "Y", "Z" } do
					T.near(part.Size[name], size[axis], 1e-4, `{what} Size.{name}`)
					T.near(part.InitialSize[name], size[axis], 1e-4, `{what} InitialSize.{name}`)
				end
				-- Client-only look (ADR 0013).
				T.equal(part.Anchored, true, `{what} Anchored`)
				T.equal(part.CanCollide, false, `{what} CanCollide`)
				T.equal(part.CanTouch, false, `{what} CanTouch`)
				T.equal(part.CanQuery, false, `{what} CanQuery`)
				T.equal(part.CastShadow, false, `{what} CastShadow`)
				T.equal(part.Massless, true, `{what} Massless`)
				T.isTrue(part.CollisionFidelity == Enum.CollisionFidelity.Box, `{what} box collision fidelity`)
				count += 1
			end
			T.equal(#folder:GetChildren(), 2, `{kind}: nothing but Full and Light`)
		end
		T.equal(count, 10, "ten templates")
		T.equal(#root:GetChildren(), 5, "nothing but the five Egg 1 pets")
	end)

	test("a kind or version without mesh ID, texture ID or box gets no template", function()
		local noTexture = PetTemplates.make(modelsWith("RedFox", "TextureId", nil))
		T.equal(#noTexture.built, 8)
		T.equal(rootOf(noTexture.contents):FindFirstChild("RedFox"), nil, "no empty folder for the kind")
		T.equal(table.concat(noTexture.skipped, " | "), "RedFox.Full: NoTexture | RedFox.Light: NoTexture")

		local onlyFull = { Full = models.Kinds.Marmot.MeshIds.Full }
		local noLight = PetTemplates.make(modelsWith("Marmot", "MeshIds", onlyFull))
		T.equal(#noLight.built, 9)
		local marmot = rootOf(noLight.contents).Marmot
		T.isTrue(marmot:FindFirstChild("Full") ~= nil, "the full template stays")
		T.equal(marmot:FindFirstChild("Light"), nil, "no light template")
		T.equal(table.concat(noLight.skipped, " | "), "Marmot.Light: NoMesh")

		local noBox = PetTemplates.make(modelsWith("SnowyOwl", "Full", nil))
		T.equal(table.concat(noBox.skipped, " | "), "SnowyOwl.Full: NoBox")
	end)
end)
