--!strict
-- Pet models of Egg 1 (#172, ADR 0013): the shape of Config.Pets.Models (asset IDs and box data
-- of every Egg 1 pet), the choice between mesh and placeholder, and source checks that keep the
-- asset IDs in Config and the client from loading assets by script. The generated template file
-- has its own spec: tests/pets/PetTemplates.spec.luau.

local fs = require("@lune/fs")
local T = require("../../../TestKit")
local PetsConfig = require("../../../../src/shared/Config/Pets") :: any
local PetVisuals = require("../../../../src/places/social/client/PetFollowController/PetVisuals")

local models = PetsConfig.Models
local CONTROLLER = "src/places/social/client/PetFollowController"
local VERSIONS = { "Full", "Light" }
-- petkit lets the light body differ from the full one by this much (tools/petkit/README.md).
local TOLERANCE = 0.05

local function egg1Kinds(): { string }
	local kinds = {}
	for kind, pet in PetsConfig.Catalogue do
		if pet.Egg == 1 then
			table.insert(kinds, kind)
		end
	end
	table.sort(kinds)
	return kinds
end

-- A copy of one pet's entry with one field replaced, wrapped like Config.Pets.Models.
local function modelsWith(kind: string, field: string, value: any): any
	local entry = table.clone(models.Kinds[kind])
	entry[field] = value
	return { Kinds = { [kind] = entry } }
end

return T.suite("Pet models of Egg 1 (#172, ADR 0013)", function(test)
	test("AC1: every Egg 1 pet has a full mesh, a light mesh and a texture ID", function()
		local kinds = egg1Kinds()
		T.equal(#kinds, 5, "five pets in Egg 1")
		local seen: { [number]: string } = {}
		for _, kind in kinds do
			local entry = models.Kinds[kind]
			T.isTrue(type(entry) == "table", `{kind} has an entry in Config.Pets.Models.Kinds`)
			local ids = { entry.MeshIds.Full, entry.MeshIds.Light, entry.TextureId }
			for index, id in ids do
				local what = `{kind} {({ "full mesh", "light mesh", "texture" })[index]}`
				T.isTrue(PetVisuals.isAssetId(id), `{what} is a positive whole number`)
				-- Above 2^53 a Luau number no longer holds every integer: the ID would be silently wrong.
				T.isTrue(id < 2 ^ 53, `{what} is exact as a number`)
				T.equal(seen[id], nil, `{what} is used only once`)
				seen[id] = what
			end
			T.isTrue(entry.MeshIds.Full ~= entry.MeshIds.Light, `{kind}: two distinct mesh IDs`)
		end
	end)

	test("Models has no entry outside the catalogue", function()
		for kind in models.Kinds do
			T.isTrue(PetsConfig.Catalogue[kind] ~= nil, `{kind} is a catalogue key`)
		end
	end)

	test("AC4: full and light share origin, ground height and body size", function()
		for _, kind in egg1Kinds() do
			local entry = models.Kinds[kind]
			for _, version in VERSIONS do
				local box = entry[version]
				T.equal(#box.Centre, 3, `{kind} {version} centre`)
				T.equal(#box.Size, 3, `{kind} {version} size`)
				-- The origin is the bottom of the body: the box starts on the ground.
				T.near(box.Centre[2] - box.Size[2] / 2, 0, TOLERANCE, `{kind} {version} stands on the ground`)
			end
			local full, light = entry.Full, entry.Light
			for axis = 1, 3 do
				local fullLow, fullHigh =
					full.Centre[axis] - full.Size[axis] / 2, full.Centre[axis] + full.Size[axis] / 2
				local lightLow, lightHigh =
					light.Centre[axis] - light.Size[axis] / 2, light.Centre[axis] + light.Size[axis] / 2
				-- Same origin and scale: the light box (no sparkles) lies inside the full box.
				T.isTrue(lightLow >= fullLow - TOLERANCE, `{kind} axis {axis}: light box inside the full box (low)`)
				T.isTrue(lightHigh <= fullHigh + TOLERANCE, `{kind} axis {axis}: light box inside the full box (high)`)
			end
			-- Owner decision #171: the body is at most 2.25 studs high; the light box is the body.
			T.isTrue(light.Size[2] <= 2.25 + TOLERANCE, `{kind}: light body at most 2.25 high`)
			T.isTrue(light.Size[2] >= 2.25 - TOLERANCE, `{kind}: Egg 1 bodies are limited by the height`)
		end
	end)

	test("AC2, AC3: own pets take the full mesh, foreign pets the light mesh", function()
		for _, kind in egg1Kinds() do
			local entry = models.Kinds[kind]
			local own, ownReason = PetVisuals.choose(models, kind, false)
			local foreign, foreignReason = PetVisuals.choose(models, kind, true)
			assert(own and foreign, `{kind} shows a mesh with today's data`)
			T.equal(ownReason, "")
			T.equal(foreignReason, "")
			T.equal(own.version, "Full")
			T.equal(own.meshId, entry.MeshIds.Full)
			T.equal(own.centre, entry.Full.Centre)
			T.equal(own.size, entry.Full.Size)
			T.equal(foreign.version, "Light")
			T.equal(foreign.meshId, entry.MeshIds.Light)
			T.equal(foreign.centre, entry.Light.Centre)
			T.equal(own.textureId, entry.TextureId, "full and light use the same texture")
			T.equal(foreign.textureId, entry.TextureId)
		end
	end)

	test("AC5: anything missing keeps the placeholder and never errors", function()
		local reasons = PetVisuals.Reasons
		local function reasonOf(config: any, kind: string, simplified: boolean): string
			local spec, reason = PetVisuals.choose(config, kind, simplified)
			T.equal(spec, nil)
			return reason
		end
		T.equal(reasonOf(models, "NoSuchPet", false), reasons.NoModel)
		T.equal(reasonOf(nil, "RedFox", false), reasons.NoModel)
		T.equal(reasonOf({}, "RedFox", true), reasons.NoModel)
		T.equal(reasonOf(modelsWith("RedFox", "TextureId", nil), "RedFox", false), reasons.NoTexture)
		T.equal(reasonOf(modelsWith("RedFox", "TextureId", 0), "RedFox", true), reasons.NoTexture)
		T.equal(reasonOf(modelsWith("RedFox", "TextureId", "90253966642445"), "RedFox", true), reasons.NoTexture)
		T.equal(reasonOf(modelsWith("RedFox", "MeshIds", nil), "RedFox", false), reasons.NoMesh)
		T.equal(reasonOf(modelsWith("RedFox", "Full", nil), "RedFox", false), reasons.NoBox)
		T.equal(
			reasonOf(modelsWith("RedFox", "Light", { Centre = { 0, 1 }, Size = { 1, 1, 1 } }), "RedFox", true),
			reasons.NoBox
		)

		-- Only the needed version counts: a missing light mesh does not take the own pet's mesh away.
		local onlyFull = modelsWith("RedFox", "MeshIds", { Full = models.Kinds.RedFox.MeshIds.Full })
		T.isTrue(PetVisuals.choose(onlyFull, "RedFox", false) ~= nil, "own pet keeps the full mesh")
		T.equal(reasonOf(onlyFull, "RedFox", true), reasons.NoMesh)
	end)

	test("the facing is a Config value", function()
		T.isTrue(models.YawDegrees == 0 or models.YawDegrees == 180, "the mesh front is along one end of the Z axis")
		T.isTrue(models.LabelGap >= 0)
	end)

	test("asset IDs live in Config, the client clones templates and loads nothing by script", function()
		for _, file in fs.readDir(CONTROLLER) do
			-- The generated template file holds the IDs by design; it is built from Config.
			if string.sub(file, -5) ~= ".luau" then
				continue
			end
			local source = fs.readFile(`{CONTROLLER}/{file}`)
			T.equal(string.match(source, "%d%d%d%d%d%d%d%d+"), nil, `{file}: no asset ID in code`)
			T.equal(string.find(source, "HttpService", 1, true), nil, `{file}: no HttpService`)
			T.equal(string.find(source, "loadstring", 1, true), nil, `{file}: no loadstring`)
			T.equal(string.find(source, "InsertService", 1, true), nil, `{file}: no InsertService`)
			T.equal(string.match(source, "require%(%s*%d"), nil, `{file}: no require(assetId)`)
			T.equal(string.find(source, "FireServer", 1, true), nil, `{file}: following sends nothing`)
			-- Restricted group assets do not load by script in a local playtest (round 1 of #172).
			T.equal(string.find(source, "CreateMeshPartAsync", 1, true), nil, `{file}: no runtime mesh creation`)
			T.equal(string.find(source, "PreloadAsync", 1, true), nil, `{file}: no preload check`)
		end
		T.equal(fs.isFile(`{CONTROLLER}/PetMeshes.luau`), false, "the runtime loader is gone")
		local controller = fs.readFile(`{CONTROLLER}/init.luau`)
		local _, moves = string.gsub(controller, "BulkMoveTo%(", "")
		T.equal(moves, 1, "one BulkMoveTo for every pet part")
		local petModels = fs.readFile(`{CONTROLLER}/PetModels.luau`)
		T.isTrue(string.find(petModels, "template:Clone()", 1, true) ~= nil, "a pet is a Clone of its template")
		T.equal(string.find(petModels, "CastShadow = true", 1, true), nil, "no shadows")
		T.equal(string.find(petModels, "MeshSize", 1, true), nil, "no size attribute that looks like a measurement")
	end)
end)
