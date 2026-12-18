--!strict
-- Sets of a kit (tools/kit/world1/KitSets.luau, #182). Part 1 proves the join with an invented
-- kit, invented names and invented rules in a temporary folder under build/: the order rule,
-- that a new set folder is picked up without changing any other file, and what makes the join
-- fail. Part 2 checks that every committed world/kits/<kit>.rbxmx whose kit folder has sets is
-- exactly what buildkit builds from them, so a kit file edited or merged by hand fails in CI.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local T = require("../TestKit")
local KitContract = require("../../tools/kit/KitContract")
local KitSets = require("../../tools/kit/world1/KitSets")
local GameRules = require("../../src/shared/Config/WorldRules")

local TMP = "build/tmp-kit-sets"
local KIT = "testkit"
local KIT_DIR = `{TMP}/tools/kit/{KIT}`

-- Invented rules: no game uses these names.
local RULES: KitContract.Rules = {
	ZoneNumberAttribute = "ZoneNumber",
	StartTag = "TagStart",
	TagKinds = { TagStart = "Point", TagPoint = "Point", TagPart = "Part", TagGroup = "Group" },
	GroupStreamingMode = "Atomic",
	PositiveAttributes = { { Tag = "TagPart", Attribute = "Strength" } },
}

-- A parts.json entry: one invisible foot with a tag, and a mesh when `withMesh`.
local function template(name: string, withMesh: boolean): { [string]: any }
	local entry: { [string]: any } = {
		template = name,
		boxes = {
			{ name = "Foot", primaryPart = true, size = { 2, 1, 2 }, position = { 0, 0.5, 0 }, tags = { "TagPart" } },
		},
	}
	if withMesh then
		entry.mesh = `glb/{name}.glb`
		entry.meshSize = { 2, 3, 2 }
		entry.meshCentre = { 0, 1.5, 0 }
	end
	return entry
end

local function reset()
	if fs.isDir(TMP) then
		fs.removeDir(TMP)
	end
	fs.writeDir(KIT_DIR)
end

local function writeSet(set: string, templates: { { [string]: any } }, uploads: { [string]: any }?)
	fs.writeDir(`{KIT_DIR}/{set}`)
	fs.writeFile(`{KIT_DIR}/{set}/parts.json`, serde.encode("json", { templates = templates }))
	if uploads then
		fs.writeFile(`{KIT_DIR}/{set}/upload-list.json`, serde.encode("json", uploads))
	end
end

-- Two sets as two people would have them: one zone and the stations.
local function writeTwoSets()
	reset()
	writeSet(
		"zone01",
		{ template("Rock_1", true), template("Rock_2", true) },
		{ Rock_1 = { meshId = 101, textureId = 900 }, Rock_2 = { meshId = 102, textureId = 900 } }
	)
	writeSet("stations", { template("Stand_1", true), template("Marker_1", false) }, { Stand_1 = { meshId = 201 } })
end

-- Every file below `dir` with its contents, by path.
local function snapshot(dir: string, into: { [string]: string }?): { [string]: string }
	local files = into or {}
	for _, entry in fs.readDir(dir) do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			snapshot(path, files)
		else
			files[path] = fs.readFile(path)
		end
	end
	return files
end

local function templateNames(contents: string): { string }
	local names = {}
	for _, child in roblox.deserializeModel(contents)[1]:GetChildren() do
		table.insert(names, child.Name)
	end
	return names
end

local function hasProblem(result: KitSets.Result, pattern: string): boolean
	for _, text in result.problems do
		if string.find(text, pattern) then
			return true
		end
	end
	return false
end

local function expectFailure(result: KitSets.Result, pattern: string)
	T.isTrue(not result.ok and result.contents == nil, "the join must fail and give no kit file")
	T.isTrue(
		hasProblem(result, pattern),
		`expected a problem matching "{pattern}", got: {table.concat(result.problems, " | ")}`
	)
end

return T.suite("tests/kit/KitSets", function(test)
	test("sets are joined zones first by number, then the others by name", function()
		reset()
		for _, set in { "zone10", "stations", "zone02", "deco", "zone01" } do
			writeSet(set, { template(`{set}_1`, false) })
		end
		-- Not sets: a folder without a parts.json (shared code) and a file.
		fs.writeDir(`{KIT_DIR}/shared`)
		fs.writeFile(`{KIT_DIR}/shared/helper.txt`, "x")
		fs.writeFile(`{KIT_DIR}/buildkit.txt`, "x")
		T.equal(table.concat(KitSets.setNames(KIT_DIR), ","), "zone01,zone02,zone10,deco,stations")
		local result = KitSets.make(TMP, KIT, RULES)
		T.isTrue(result.ok, table.concat(result.problems, " | "))
		T.equal(table.concat(result.built, ","), "zone01_1,zone02_1,zone10_1,deco_1,stations_1")
		fs.removeDir(TMP)
	end)

	test("templates keep the order of their parts.json and take their ids from their own set", function()
		writeTwoSets()
		local result = KitSets.make(TMP, KIT, RULES)
		T.isTrue(result.ok, table.concat(result.problems, " | "))
		T.equal(table.concat(result.sets, ","), "zone01,stations")
		T.equal(table.concat(templateNames(result.contents :: string), ","), "Rock_1,Rock_2,Stand_1,Marker_1")
		local root = roblox.deserializeModel(result.contents :: string)[1]
		T.equal(root.Name, KIT)
		T.equal(root.Rock_2.Mesh.MeshContent.Uri, "rbxassetid://102")
		T.equal(root.Rock_2.Mesh.TextureContent.Uri, "rbxassetid://900")
		T.equal(root.Stand_1.Mesh.MeshContent.Uri, "rbxassetid://201")
		T.isTrue(root.Marker_1:FindFirstChild("Mesh") == nil, "a template without a mesh gets no MeshPart")
		T.isTrue(root.Marker_1.PrimaryPart == root.Marker_1.Foot)
		fs.removeDir(TMP)
	end)

	test("the same sets give the same bytes", function()
		writeTwoSets()
		local first = KitSets.make(TMP, KIT, RULES)
		local second = KitSets.make(TMP, KIT, RULES)
		T.isTrue(first.ok and second.ok and first.contents == second.contents, "two joins differ")
		fs.removeDir(TMP)
	end)

	test("a new set folder is picked up without changing any other file", function()
		writeTwoSets()
		local before = KitSets.make(TMP, KIT, RULES)
		T.isTrue(before.ok, table.concat(before.problems, " | "))
		local filesBefore = snapshot(TMP)

		-- The whole work of a second zone: one new folder.
		writeSet("zone02", { template("Stump_1", true) }, { Stump_1 = { meshId = 301, textureId = 900 } })
		local after = KitSets.make(TMP, KIT, RULES)
		T.isTrue(after.ok, table.concat(after.problems, " | "))
		T.equal(table.concat(after.sets, ","), "zone01,zone02,stations")
		T.equal(table.concat(after.built, ","), "Rock_1,Rock_2,Stump_1,Stand_1,Marker_1")
		T.equal(roblox.deserializeModel(after.contents :: string)[1].Stump_1.Mesh.MeshContent.Uri, "rbxassetid://301")

		local filesAfter = snapshot(TMP)
		for path, contents in filesBefore do
			T.isTrue(filesAfter[path] == contents, `{path} changed when zone02 was added`)
		end
		for path in filesAfter do
			T.isTrue(
				filesBefore[path] ~= nil or string.find(path, `{KIT_DIR}/zone02/`, 1, true) == 1,
				`{path} appeared outside the new set folder`
			)
		end
		fs.removeDir(TMP)
	end)

	test("a template with a mesh but no upload entry waits and stays out of the kit", function()
		writeTwoSets()
		-- A set in asset round 1: meshes built, nothing uploaded, no upload list yet.
		writeSet("zone02", { template("Stump_1", true), template("Log_1", true) })
		local result = KitSets.make(TMP, KIT, RULES)
		T.isTrue(result.ok, table.concat(result.problems, " | "))
		T.equal(table.concat(result.waiting, ","), "Stump_1,Log_1")
		T.equal(table.concat(result.built, ","), "Rock_1,Rock_2,Stand_1,Marker_1")
		fs.removeDir(TMP)
	end)

	test("fails on a template name in two sets", function()
		writeTwoSets()
		writeSet("zone02", { template("Rock_1", true) }, { Rock_1 = { meshId = 301 } })
		expectFailure(KitSets.make(TMP, KIT, RULES), "template Rock_1 is in two sets: zone01 and zone02")
		fs.removeDir(TMP)
	end)

	test("fails on an upload entry without a template", function()
		writeTwoSets()
		-- Rock_1 is a template of zone01, not of zone02: an entry in the wrong set's list.
		writeSet("zone02", { template("Stump_1", true) }, { Stump_1 = { meshId = 301 }, Rock_1 = { meshId = 101 } })
		expectFailure(
			KitSets.make(TMP, KIT, RULES),
			"zone02/upload%-list%.json: Rock_1 is not a template in .*zone02/parts%.json"
		)
		fs.removeDir(TMP)
	end)

	test("fails on an upload entry for a template without a mesh", function()
		writeTwoSets()
		writeSet("stations", { template("Stand_1", true), template("Marker_1", false) }, {
			Stand_1 = { meshId = 201 },
			Marker_1 = { meshId = 202 },
		})
		expectFailure(
			KitSets.make(TMP, KIT, RULES),
			"stations/upload%-list%.json: Marker_1 has no mesh, so it needs no upload entry"
		)
		fs.removeDir(TMP)
	end)

	test("fails on a broken upload list, a missing foot and a kit without sets", function()
		writeTwoSets()
		writeSet("zone02", { template("Stump_1", true) }, { Stump_1 = { meshId = "rbxassetid://301" } })
		expectFailure(KitSets.make(TMP, KIT, RULES), "zone02/upload%-list%.json: .*meshId")

		writeTwoSets()
		local footless = template("Stump_1", false)
		footless.boxes[1].primaryPart = false
		writeSet("zone02", { footless })
		expectFailure(KitSets.make(TMP, KIT, RULES), "Stump_1 has no box marked primaryPart")

		reset()
		expectFailure(KitSets.make(TMP, KIT, RULES), "no set folder")
		fs.removeDir(TMP)
	end)

	test("the kit check runs on the joined kit", function()
		writeTwoSets()
		local onMesh = template("Stump_1", false)
		onMesh.boxes[1].tags = { "TagStart" }
		writeSet("zone02", { onMesh })
		expectFailure(KitSets.make(TMP, KIT, RULES), "kit check: .*placed by the world%-builder")
		fs.removeDir(TMP)
	end)

	-- A factor.json scales a template at build time without a new upload (#265).
	local function factorTemplate(): { [string]: any }
		local entry = template("Reed_1", true)
		entry.meshCentre = { 0.1, 1.5, -0.2 }
		entry.boxes[1].attributes = { Strength = 0.4, Label = 7 }
		table.insert(entry.boxes, { name = "Side", size = { 0.5, 2, 0.4 }, position = { 0.3, 1, -0.1 } })
		entry.attachments = { { name = "Point", box = "Side", position = { 0, 0.5, 0.2 } } }
		return entry
	end

	local function writeScaledSet(factors: any?)
		writeTwoSets()
		writeSet("zone02", { factorTemplate(), template("Stump_1", true) }, {
			Reed_1 = { meshId = 301, textureId = 900 },
			Stump_1 = { meshId = 302, textureId = 900 },
		})
		if factors ~= nil then
			fs.writeFile(`{KIT_DIR}/zone02/factor.json`, serde.encode("json", factors))
		end
	end

	local function vectorText(v: any): string
		return string.format("%.4f,%.4f,%.4f", v.X, v.Y, v.Z)
	end

	test("a factor scales the mesh, every box, every attachment and the size attribute together", function()
		writeScaledSet({ Reed_1 = { factor = 2.2, source = "invented" } })
		local result = KitSets.make(TMP, KIT, RULES)
		T.isTrue(result.ok, table.concat(result.problems, " | "))
		local root = roblox.deserializeModel(result.contents :: string)[1]
		local reed = root.Reed_1
		T.equal(vectorText(reed.Mesh.Size), "4.4000,6.6000,4.4000", "mesh size")
		T.equal(vectorText(reed.Mesh.InitialSize), "4.4000,6.6000,4.4000", "mesh InitialSize")
		T.equal(vectorText(reed.Mesh.CFrame.Position), "0.2200,3.3000,-0.4400", "mesh centre")
		T.equal(vectorText(reed.Foot.Size), "4.4000,2.2000,4.4000", "foot size")
		T.equal(vectorText(reed.Foot.CFrame.Position), "0.0000,1.1000,0.0000", "foot position")
		T.equal(vectorText(reed.Side.Size), "1.1000,4.4000,0.8800", "side box size")
		T.equal(vectorText(reed.Side.CFrame.Position), "0.6600,2.2000,-0.2200", "side box position")
		T.equal(vectorText(reed.Side.Point.Position), "0.0000,1.1000,0.4400", "attachment position")
		-- 0.4 x 2.2 is 0.8800000000000001 as a double; the join rounds to the 4 decimals of parts.json.
		T.equal(reed.Foot:GetAttribute("Strength"), 0.88, "size attribute of the tag (PositiveAttributes)")
		T.equal(reed.Foot:GetAttribute("Label"), 7, "an attribute that is no size stays")
		-- A template with a size attribute has no scale range; the factor adds none.
		T.equal(reed:GetAttribute("ScaleMin"), nil, "no ScaleMin")
		T.equal(reed.Mesh.MeshContent.Uri, "rbxassetid://301", "the same upload")
		-- The foot's underside stays on the ground and the mesh keeps its turn against the foot.
		T.near(reed.Foot.CFrame.Position.Y - reed.Foot.Size.Y / 2, 0, 1e-4, "foot underside (float32 in the file)")
		local relative = { (reed.PrimaryPart.CFrame:Inverse() * reed.Mesh.CFrame):GetComponents() }
		T.equal(table.concat({ table.unpack(relative, 4, 12) }, ","), "-1,0,0,0,1,0,0,0,-1", "mesh turn")
		T.equal(vectorText(root.Stump_1.Mesh.Size), "2.0000,3.0000,2.0000", "a template without a factor")
		fs.removeDir(TMP)
	end)

	test("no factor.json, an empty one and no entry for a template give the same bytes", function()
		writeScaledSet(nil)
		local without = KitSets.make(TMP, KIT, RULES)
		writeScaledSet({})
		local empty = KitSets.make(TMP, KIT, RULES)
		T.isTrue(without.ok and empty.ok, table.concat(empty.problems, " | "))
		T.isTrue(without.contents == empty.contents, "an empty factor.json changed the kit file")

		writeScaledSet({ Stump_1 = { factor = 2 } })
		local other = KitSets.make(TMP, KIT, RULES)
		T.isTrue(other.ok, table.concat(other.problems, " | "))
		local before = roblox.deserializeModel(without.contents :: string)[1].Reed_1
		local after = roblox.deserializeModel(other.contents :: string)[1].Reed_1
		T.equal(vectorText(after.Mesh.Size), vectorText(before.Mesh.Size), "Reed_1 has no factor")
		T.equal(after.Foot:GetAttribute("Strength"), 0.4)
		fs.removeDir(TMP)
	end)

	test("fails on a factor that is not positive, has an unknown field or names no template of its set", function()
		writeScaledSet({ Reed_1 = { factor = 0 } })
		expectFailure(KitSets.make(TMP, KIT, RULES), 'zone02/factor%.json: Reed_1 needs "factor": a positive number')
		writeScaledSet({ Reed_1 = { factor = "2" } })
		expectFailure(KitSets.make(TMP, KIT, RULES), 'Reed_1 needs "factor"')
		writeScaledSet({ Reed_1 = { factor = 2, height = 5 } })
		expectFailure(KitSets.make(TMP, KIT, RULES), 'Reed_1 has an unknown field "height"')
		writeScaledSet({ Rock_1 = { factor = 2 } })
		expectFailure(
			KitSets.make(TMP, KIT, RULES),
			"zone02/factor%.json: Rock_1 is not a template in .*zone02/parts%.json"
		)
		fs.removeDir(TMP)
	end)

	-- Roblox's importer turns a glTF 180° about Y, so the join turns each Mesh back (#192). Pinned
	-- on the committed file, so a later change cannot drop the turn and show meshes backwards.
	test("every world1 Mesh sits at its meshCentre, turned exactly 180° about Y against its foot", function()
		local kitDir = "tools/kit/world1"
		local centres: { [string]: { number } } = {}
		for _, set in KitSets.setNames(kitDir) do
			-- A template with a build-time factor has its centre scaled by it (#265).
			local factorPath = `{kitDir}/{set}/factor.json`
			local factors = if fs.isFile(factorPath) then serde.decode("json", fs.readFile(factorPath)) else {}
			for _, entry in serde.decode("json", fs.readFile(`{kitDir}/{set}/parts.json`)).templates do
				local factor = if factors[entry.template] then factors[entry.template].factor else 1
				centres[entry.template] = if entry.meshCentre
					then { entry.meshCentre[1] * factor, entry.meshCentre[2] * factor, entry.meshCentre[3] * factor }
					else nil
			end
		end
		local meshes = 0
		for _, kitTemplate in roblox.deserializeModel(fs.readFile("world/kits/world1.rbxmx"))[1]:GetChildren() do
			local mesh = kitTemplate:FindFirstChild("Mesh")
			if mesh == nil then
				continue
			end
			meshes += 1
			local centre = centres[kitTemplate.Name]
			T.isTrue(centre ~= nil, `{kitTemplate.Name} has a Mesh but no meshCentre in its parts.json`)
			local relative = { (kitTemplate.PrimaryPart.CFrame:Inverse() * mesh.CFrame):GetComponents() }
			T.equal(
				table.concat({ table.unpack(relative, 4, 12) }, ","),
				"-1,0,0,0,1,0,0,0,-1",
				`{kitTemplate.Name}.Mesh rotation against its foot`
			)
			-- The file stores float32, so 1.1 comes back as 1.100006...
			local p = mesh.CFrame.Position
			T.near(p.X, centre[1], 1e-4, `{kitTemplate.Name}.Mesh X against meshCentre`)
			T.near(p.Y, centre[2], 1e-4, `{kitTemplate.Name}.Mesh Y against meshCentre`)
			T.near(p.Z, centre[3], 1e-4, `{kitTemplate.Name}.Mesh Z against meshCentre`)
		end
		T.isTrue(meshes > 0, "world/kits/world1.rbxmx holds no Mesh")
	end)

	-- eggs and finds have no sets: one parts.json per kit, built by their own buildkit (#203).
	test("every eggs and finds Mesh sits at its meshCentre, turned exactly 180° about Y against its foot", function()
		for _, kitName in { "eggs", "finds" } do
			local centres: { [string]: { number } } = {}
			for _, entry in serde.decode("json", fs.readFile(`tools/kit/{kitName}/parts.json`)).templates do
				centres[entry.template] = entry.meshCentre
			end
			local file = `world/kits/{kitName}.rbxmx`
			local meshes = 0
			for _, kitTemplate in roblox.deserializeModel(fs.readFile(file))[1]:GetChildren() do
				local mesh = kitTemplate:FindFirstChild("Mesh")
				if mesh == nil then
					continue
				end
				meshes += 1
				local centre = centres[kitTemplate.Name]
				T.isTrue(centre ~= nil, `{file}: {kitTemplate.Name} has a Mesh but no meshCentre in its parts.json`)
				local relative = { (kitTemplate.PrimaryPart.CFrame:Inverse() * mesh.CFrame):GetComponents() }
				T.equal(
					table.concat({ table.unpack(relative, 4, 12) }, ","),
					"-1,0,0,0,1,0,0,0,-1",
					`{file}: {kitTemplate.Name}.Mesh rotation against its foot`
				)
				local p = mesh.CFrame.Position
				T.near(p.X, centre[1], 1e-4, `{file}: {kitTemplate.Name}.Mesh X against meshCentre`)
				T.near(p.Y, centre[2], 1e-4, `{file}: {kitTemplate.Name}.Mesh Y against meshCentre`)
				T.near(p.Z, centre[3], 1e-4, `{file}: {kitTemplate.Name}.Mesh Z against meshCentre`)
			end
			T.isTrue(meshes > 0, `{file} holds no Mesh`)
		end
	end)

	test("every committed kit file is what buildkit builds from its sets", function()
		local dir = "world/kits"
		if not fs.isDir(dir) then
			return
		end
		for _, file in fs.readDir(dir) do
			local kitName = string.match(file, "^(.+)%.rbxmx$")
			-- A kit folder without set folders is built another way and is not checked here.
			if not kitName or #KitSets.setNames(`tools/kit/{kitName}`) == 0 then
				continue
			end
			local fix =
				`Run: lune run tools/kit/{kitName}/buildkit and commit the result (the kit file is generated, never edited or merged by hand)`
			local result = KitSets.make(".", kitName, GameRules :: any)
			T.isTrue(result.ok, `{dir}/{file}: the sets do not build. {table.concat(result.problems, " | ")}`)
			-- Line endings are not content: a checkout with CRLF must not look like a stale kit.
			local committed = string.gsub(fs.readFile(`{dir}/{file}`), "\r\n", "\n")
			T.isTrue(committed == result.contents, `{dir}/{file} differs from what its sets build. {fix}`)
		end
	end)
end)
