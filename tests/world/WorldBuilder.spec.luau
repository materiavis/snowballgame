--!strict
-- World builder (tools/world/Builder.luau): from a plan to a zone file, with invented rules,
-- an invented kit and invented names, in a temporary folder under build/.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local T = require("../TestKit")
local Builder = require("../../tools/world/Builder")
local ZoneContract = require("../../tools/world/ZoneContract")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Enum = roblox.Enum

local TMP = "build/tmp-world-builder"

local RULES: ZoneContract.Rules = {
	ZoneFilePattern = "^Zone(%d%d)%.rbxmx$",
	ZoneNumberAttribute = "ZoneNumber",
	MaxZoneNumber = 50,
	BoundsFolder = "Bounds",
	StartTag = "TagStart",
	TagKinds = { TagStart = "Point", TagPart = "Part", TagGroup = "Group" },
	GroupStreamingMode = "Atomic",
	PositiveAttributes = {},
	Counts = {},
	Shares = {},
	Worlds = {},
}

-- A kit with a block (scalable 0.5-2, one tagged part), a group (a station-like Model) and a
-- gate: a group as wide as a test zone (100), standing for a barrier (#252).
local function kitContents(): string
	local folder = Instance.new("Folder")
	folder.Name = "TestKit"
	local block = Instance.new("Model")
	block.Name = "Block"
	block:SetAttribute("ScaleMin", 0.5)
	block:SetAttribute("ScaleMax", 2)
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Size = Vector3.new(4, 2, 4)
	base.CFrame = CFrame.new(0, 1, 0)
	base:AddTag("TagPart")
	base.Parent = block
	local top = Instance.new("Part")
	top.Name = "Top"
	top.Size = Vector3.new(2, 2, 2)
	top.CFrame = CFrame.new(0, 3, 0)
	top.Parent = block
	block.PrimaryPart = base
	block.Parent = folder
	local groupModel = Instance.new("Model")
	groupModel.Name = "Group"
	groupModel:AddTag("TagGroup")
	groupModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local groupBase = Instance.new("Part")
	groupBase.Name = "Base"
	groupBase.Size = Vector3.new(6, 1, 6)
	groupBase.Parent = groupModel
	groupModel.PrimaryPart = groupBase
	groupModel.Parent = folder
	for _, entry in { { "Gate", 100, true }, { "HalfGate", 50, true }, { "GhostGate", 100, false } } do
		local gate = Instance.new("Model")
		gate.Name = entry[1]
		gate:AddTag("TagGroup")
		gate.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local foot = Instance.new("Part")
		foot.Name = "Foot"
		foot.Size = Vector3.new(entry[2], 10, 2)
		foot.CanCollide = entry[3]
		foot.Parent = gate
		gate.PrimaryPart = foot
		gate.Parent = folder
	end
	return roblox.serializeModel({ folder }, true)
end

local function plan(zone: number): { [string]: any }
	return {
		zone = zone,
		kit = "world/kits/test.rbxmx",
		ground = { { name = "Ground", size = { 100, 2, 100 }, position = { 0, -1, 0 }, material = "Slate" } },
		start = { 0, 1, -40 },
		bounds = { min = { -50, -50 }, max = { 50, 50 }, height = 30 },
		objects = {
			{ template = "Block", position = { 10, 0, 10 }, rotation = 90, scale = 2 },
			{ template = "Group", position = { 0, 0, 20 }, name = "MainGroup" },
		},
	}
end

-- Zone 2 lies south of zone 1 and shares its edge at z = -50.
local function southPlan(zone: number): { [string]: any }
	local p = plan(zone)
	p.ground[1].position = { 0, -1, -100 }
	p.start = { 0, 1, -90 }
	p.bounds = { min = { -50, -150 }, max = { 50, -50 }, height = 30 }
	p.objects = { { template = "Block", position = { 10, 0, -100 } } }
	return p
end

local function wallNames(root: any): string
	local names = {}
	for _, wall in root:FindFirstChild("Bounds"):GetChildren() do
		table.insert(names, wall.Name)
	end
	table.sort(names)
	return table.concat(names, ",")
end

local function templates(): { [string]: any }
	local kit, err = Builder.readKit(kitContents())
	assert(kit, err)
	return kit
end

local function setUp(plans: { { [string]: any } })
	if fs.isDir(TMP) then
		fs.removeDir(TMP)
	end
	fs.writeDir(`{TMP}/world/kits`)
	fs.writeDir(`{TMP}/tools/world/test`)
	fs.writeFile(`{TMP}/world/kits/test.rbxmx`, kitContents())
	for _, p in plans do
		fs.writeFile(string.format("%s/tools/world/test/Zone%02d.plan.json", TMP, p.zone), serde.encode("json", p))
	end
end

local function tearDown()
	if fs.isDir(TMP) then
		fs.removeDir(TMP)
	end
end

return T.suite("tests/world/WorldBuilder", function(test)
	test("a correct plan gives a zone that passes the zone check", function()
		local root, mistakes = Builder.buildZone(plan(1) :: any, templates(), RULES)
		T.isTrue(root ~= nil, table.concat(mistakes, " | "))
		local problems = ZoneContract.check(root, 1, RULES, {})
		T.equal(#problems, 0, table.concat(problems, " | "))
		T.equal(#root:FindFirstChild("Bounds"):GetChildren(), 4)
		T.isTrue(root:FindFirstChild("Start"):HasTag("TagStart"))
	end)

	test("objects sit on their position, turned and scaled", function()
		local root = Builder.buildZone(plan(1) :: any, templates(), RULES)
		local block = root:FindFirstChild("Objects"):FindFirstChild("Block_01")
		local base = block:FindFirstChild("Base")
		-- Scale 2: base is 4 high, so its middle is 2 above the given position.
		T.equal(base.Size.Y, 4)
		T.isTrue((base.CFrame.Position - Vector3.new(10, 2, 10)).Magnitude < 1e-4, `base at {base.CFrame.Position}`)
		-- The top keeps its place relative to the base, scaled: 2 above the base middle becomes 4.
		local top = block:FindFirstChild("Top")
		T.isTrue((top.CFrame.Position - Vector3.new(10, 6, 10)).Magnitude < 1e-4, `top at {top.CFrame.Position}`)
		T.isTrue(root:FindFirstChild("Objects"):FindFirstChild("MainGroup") ~= nil)
	end)

	test("the same plan gives the same file", function()
		local a = roblox.serializeModel({ (Builder.buildZone(plan(1) :: any, templates(), RULES)) }, true)
		local b = roblox.serializeModel({ (Builder.buildZone(plan(1) :: any, templates(), RULES)) }, true)
		T.isTrue(a == b, "two builds differ")
	end)

	test("plan mistakes are reported, nothing is built", function()
		local unknown = plan(1)
		unknown.objects = { { template = "Nope", position = { 0, 0, 0 } } }
		local root, mistakes = Builder.buildZone(unknown :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "not in the kit", 1, true) ~= nil)

		local tooBig = plan(1)
		tooBig.objects = { { template = "Block", position = { 0, 0, 0 }, scale = 3 } }
		root, mistakes = Builder.buildZone(tooBig :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "outside 0.5-2", 1, true) ~= nil)

		local noScale = plan(1)
		noScale.objects = { { template = "Group", position = { 0, 0, 0 }, scale = 1.5 } }
		root, mistakes = Builder.buildZone(noScale :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "outside 1-1", 1, true) ~= nil)

		local badBounds = plan(1)
		badBounds.bounds = { min = { 10, 10 }, max = { 0, 0 }, height = 5 }
		root, mistakes = Builder.buildZone(badBounds :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "smaller than max", 1, true) ~= nil)

		local badMaterial = plan(1)
		badMaterial.ground[1].material = "Nope"
		root, mistakes = Builder.buildZone(badMaterial :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "not a Roblox material", 1, true) ~= nil)
	end)

	test("open sides (#252): a plan without bounds.open builds the same bytes as before", function()
		local without = roblox.serializeModel({ (Builder.buildZone(plan(1) :: any, templates(), RULES)) }, true)
		local empty = plan(1)
		empty.bounds.open = {}
		local withEmpty = roblox.serializeModel({ (Builder.buildZone(empty :: any, templates(), RULES)) }, true)
		T.isTrue(without == withEmpty, "an empty open list changes the file")
		T.equal(
			wallNames((Builder.buildZone(plan(1) :: any, templates(), RULES))),
			"WallEast,WallNorth,WallSouth,WallWest"
		)
	end)

	test("open sides (#252): an open side along the zone's own barrier has no wall", function()
		local own = plan(1)
		own.bounds.open = { "south" }
		table.insert(own.objects, { template = "Gate", position = { 0, 0, -48 } })
		setUp({ own })
		local report = Builder.run(TMP, "test", nil, RULES)
		T.isTrue(report.ok, table.concat(report.lines, " | "))
		local root = roblox.deserializeModel(fs.readFile(`{TMP}/world/test/Zone01.rbxmx`))[1]
		T.equal(wallNames(root), "WallEast,WallNorth,WallWest")
		T.equal(#ZoneContract.check(root, 1, RULES, {}), 0)
		tearDown()
	end)

	test("open sides (#252): an open side along the neighbour's barrier has no wall", function()
		local north = plan(1)
		north.bounds.open = { "south" }
		table.insert(north.objects, { template = "Gate", position = { 0, 0, -48 } })
		local south = southPlan(2)
		south.bounds.open = { "north" }
		setUp({ north, south })
		local report = Builder.run(TMP, "test", nil, RULES)
		T.isTrue(report.ok, table.concat(report.lines, " | "))
		local root = roblox.deserializeModel(fs.readFile(`{TMP}/world/test/Zone02.rbxmx`))[1]
		T.equal(wallNames(root), "WallEast,WallSouth,WallWest")
		-- Building only zone 2 finds zone 1's barrier in zone 1's file.
		report = Builder.run(TMP, "test", 2, RULES)
		T.isTrue(report.ok, table.concat(report.lines, " | "))
		-- Rebuilding zone 1 without its barrier is refused: zone 2 would open onto nothing.
		north.objects[#north.objects] = nil
		north.bounds.open = nil
		fs.writeFile(`{TMP}/tools/world/test/Zone01.plan.json`, serde.encode("json", north))
		local before = fs.readFile(`{TMP}/world/test/Zone01.rbxmx`)
		report = Builder.run(TMP, "test", 1, RULES)
		T.isTrue(not report.ok)
		T.isTrue(string.find(table.concat(report.lines, " "), "Zone02.plan.json: open side north", 1, true) ~= nil)
		T.isTrue(fs.readFile(`{TMP}/world/test/Zone01.rbxmx`) == before, "nothing is written")
		tearDown()
	end)

	test("open sides (#252): an open side without a full-width colliding barrier is refused", function()
		for _, case in { { nil, "no barrier" }, { "HalfGate", "half width" }, { "GhostGate", "not colliding" } } do
			local p = plan(1)
			p.bounds.open = { "south" }
			if case[1] then
				table.insert(p.objects, { template = case[1], position = { 0, 0, -48 } })
			end
			setUp({ p })
			local report = Builder.run(TMP, "test", nil, RULES)
			T.isTrue(not report.ok, case[2])
			T.isTrue(
				string.find(table.concat(report.lines, " "), "open side south has no full-width barrier", 1, true)
					~= nil,
				case[2]
			)
			T.isTrue(not fs.isFile(`{TMP}/world/test/Zone01.rbxmx`), `{case[2]}: nothing is written`)
		end
		-- A barrier further than 4 studs from the edge does not count either.
		local far = plan(1)
		far.bounds.open = { "south" }
		table.insert(far.objects, { template = "Gate", position = { 0, 0, -40 } })
		setUp({ far })
		T.isTrue(not Builder.run(TMP, "test", nil, RULES).ok, "a barrier 9 studs away")
		tearDown()
	end)

	test("open sides (#252): an unknown side and a zone with no wall left are refused", function()
		local unknown = plan(1)
		unknown.bounds.open = { "up" }
		local root, mistakes = Builder.buildZone(unknown :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "up is not a side", 1, true) ~= nil, mistakes[1])

		local twice = plan(1)
		twice.bounds.open = { "south", "south" }
		root, mistakes = Builder.buildZone(twice :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "names south twice", 1, true) ~= nil, mistakes[1])

		local notList = plan(1)
		notList.bounds.open = "south"
		root, mistakes = Builder.buildZone(notList :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "must be a list", 1, true) ~= nil, mistakes[1])

		local allOpen = plan(1)
		allOpen.bounds.open = { "north", "south", "east", "west" }
		root, mistakes = Builder.buildZone(allOpen :: any, templates(), RULES)
		T.isTrue(root == nil and string.find(mistakes[1], "leaves no wall", 1, true) ~= nil, mistakes[1])
	end)

	test("run writes the zone files and one fingerprint file per zone", function()
		setUp({ plan(1), plan(2) })
		local report = Builder.run(TMP, "test", nil, RULES)
		T.isTrue(report.ok, table.concat(report.lines, " | "))
		T.isTrue(fs.isFile(`{TMP}/world/test/Zone01.rbxmx`) and fs.isFile(`{TMP}/world/test/Zone02.rbxmx`))
		for _, zone in { "Zone01", "Zone02" } do
			local stored = fs.readFile(`{TMP}/tools/world/test/{zone}.fingerprint`)
			local fingerprint = Builder.fingerprint(fs.readFile(`{TMP}/world/test/{zone}.rbxmx`))
			T.equal(stored, fingerprint .. "\n", `{zone}.fingerprint is one line`)
			T.equal(Builder.decodeFingerprint(stored), fingerprint)
		end
		-- No file that two zones share (#182).
		T.isTrue(not fs.isFile(`{TMP}/tools/world/test/fingerprints.json`), "no shared fingerprint file")
		local files = fs.readDir(`{TMP}/tools/world/test`)
		table.sort(files)
		T.equal(table.concat(files, ","), "Zone01.fingerprint,Zone01.plan.json,Zone02.fingerprint,Zone02.plan.json")
		-- Building again without changes is allowed and gives the same file.
		local before = fs.readFile(`{TMP}/world/test/Zone01.rbxmx`)
		T.isTrue(Builder.run(TMP, "test", 1, RULES).ok)
		T.isTrue(fs.readFile(`{TMP}/world/test/Zone01.rbxmx`) == before)
		tearDown()
	end)

	test("building zone A does not change the fingerprint file of zone B", function()
		setUp({ plan(1), plan(2) })
		T.isTrue(Builder.run(TMP, "test", nil, RULES).ok)
		local dir = `{TMP}/tools/world/test`
		local zoneA, zoneB = fs.readFile(`{dir}/Zone01.fingerprint`), fs.readFile(`{dir}/Zone02.fingerprint`)

		-- Zone 1 gets a new plan and is built alone.
		local changed = plan(1)
		changed.objects[1].position = { -20, 0, 5 }
		fs.writeFile(`{dir}/Zone01.plan.json`, serde.encode("json", changed))
		local report = Builder.run(TMP, "test", 1, RULES)
		T.isTrue(report.ok, table.concat(report.lines, " | "))
		T.isTrue(fs.readFile(`{dir}/Zone01.fingerprint`) ~= zoneA, "zone 1 has a new fingerprint")
		T.isTrue(fs.readFile(`{dir}/Zone02.fingerprint`) == zoneB, "zone 2's fingerprint file must stay as it is")

		-- The same when the whole world is built: an unchanged zone keeps its bytes.
		zoneA = fs.readFile(`{dir}/Zone01.fingerprint`)
		changed.objects[1].position = { -25, 0, 5 }
		fs.writeFile(`{dir}/Zone01.plan.json`, serde.encode("json", changed))
		T.isTrue(Builder.run(TMP, "test", nil, RULES).ok)
		T.isTrue(fs.readFile(`{dir}/Zone01.fingerprint`) ~= zoneA, "zone 1 has a new fingerprint again")
		T.isTrue(
			fs.readFile(`{dir}/Zone02.fingerprint`) == zoneB,
			"zone 2's fingerprint file is unchanged by a full build"
		)
		tearDown()
	end)

	test("a zone file without its fingerprint file was not built by the builder", function()
		setUp({ plan(1), plan(2) })
		T.isTrue(Builder.run(TMP, "test", nil, RULES).ok)
		-- Zone 2's fingerprint does not vouch for zone 1.
		fs.removeFile(`{TMP}/tools/world/test/Zone01.fingerprint`)
		local before = fs.readFile(`{TMP}/world/test/Zone01.rbxmx`)
		local report = Builder.run(TMP, "test", 1, RULES)
		T.isTrue(not report.ok)
		T.isTrue(string.find(table.concat(report.lines, " "), "Zone01.rbxmx: changed by hand", 1, true) ~= nil)
		T.isTrue(fs.readFile(`{TMP}/world/test/Zone01.rbxmx`) == before)
		-- Zone 2 is still the builder's and builds alone.
		T.isTrue(Builder.run(TMP, "test", 2, RULES).ok)
		-- A person hands zone 1 back by deleting the zone file.
		fs.removeFile(`{TMP}/world/test/Zone01.rbxmx`)
		T.isTrue(Builder.run(TMP, "test", 1, RULES).ok)
		T.isTrue(fs.isFile(`{TMP}/tools/world/test/Zone01.fingerprint`))
		tearDown()
	end)

	test("a zone changed by hand is never overwritten", function()
		setUp({ plan(1) })
		T.isTrue(Builder.run(TMP, "test", nil, RULES).ok)
		local path = `{TMP}/world/test/Zone01.rbxmx`
		local edited = fs.readFile(path) .. "\n<!-- changed in Studio -->\n"
		fs.writeFile(path, edited)
		local report = Builder.run(TMP, "test", nil, RULES)
		T.isTrue(not report.ok)
		T.isTrue(string.find(table.concat(report.lines, " "), "changed by hand", 1, true) ~= nil)
		T.isTrue(fs.readFile(path) == edited, "the edited file must stay as it is")
		-- The fingerprint file still holds the last build, so the edit stays visible.
		local stored = Builder.decodeFingerprint(fs.readFile(`{TMP}/tools/world/test/Zone01.fingerprint`))
		T.isTrue(stored ~= nil and stored ~= Builder.fingerprint(edited), "the fingerprint file is not updated")
		tearDown()
	end)

	test("one bad plan stops the whole run, nothing is written", function()
		local bad = plan(2)
		bad.objects = { { template = "Nope", position = { 0, 0, 0 } } }
		setUp({ plan(1), bad })
		local report = Builder.run(TMP, "test", nil, RULES)
		T.isTrue(not report.ok)
		T.isTrue(not fs.isFile(`{TMP}/world/test/Zone01.rbxmx`), "zone 1 must not be written either")
		tearDown()
	end)

	test("a plan whose zone number does not match its file name is refused", function()
		local wrong = plan(1)
		wrong.zone = 5
		setUp({})
		fs.writeFile(`{TMP}/tools/world/test/Zone01.plan.json`, serde.encode("json", wrong))
		local report = Builder.run(TMP, "test", nil, RULES)
		T.isTrue(not report.ok)
		tearDown()
	end)
end)
