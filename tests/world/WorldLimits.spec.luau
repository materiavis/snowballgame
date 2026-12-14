--!strict
-- The limits this game enters per world (Config.WorldRules.Worlds, #182) work with the general
-- world builder and zone check: a zone built from the committed kit that follows them passes,
-- and each kind of limit is reported when a plan breaks it. This is the proof that the limits
-- can be expressed in the rules format as it is, including the count of a surface tag.

local fs = require("@lune/fs")

local T = require("../TestKit")
local Builder = require("../../tools/world/Builder")
local ZoneContract = require("../../tools/world/ZoneContract")
local GameRules = require("../../src/shared/Config/WorldRules")

local RULES = GameRules :: any
local WORLD = "world1"
local KIT = "world/kits/world1.rbxmx"

local function templates(): { [string]: any }
	local kit, err = Builder.readKit(fs.readFile(KIT))
	assert(kit, err)
	return kit
end

type Options = {
	deepSnow: number,
	fixed: number,
	knockOver: number,
	findPoints: number,
	scales: number,
	stands: number,
	eggStations: number,
	barriers: number,
}

-- A zone at the lower end of every limit: 15 obstacles of which 7 can be knocked over (0.47).
local function options(): Options
	return {
		deepSnow = 2,
		fixed = 8,
		knockOver = 7,
		findPoints = 8,
		scales = 1,
		stands = 1,
		eggStations = 1,
		barriers = 1,
	}
end

local function plan(o: Options): { [string]: any }
	local ground: { any } = { { name = "Ground", size = { 300, 2, 150 }, position = { 0, -1, 0 }, tags = { "Snow" } } }
	for i = 1, o.deepSnow do
		table.insert(ground, {
			name = `DeepSnow{i}`,
			size = { 30, 0.2, 30 },
			position = { -100 + 60 * i, 0.1, 40 },
			tags = { "DeepSnow" },
		})
	end
	local objects: { any } = {}
	local function add(template: string, count: number, z: number)
		for i = 1, count do
			table.insert(objects, { template = template, position = { -140 + 10 * i, 0, z } })
		end
	end
	add("Taennchen_1", o.fixed, -60)
	add("Pebble_Z01_1", o.knockOver, -40)
	add("FindPointMarker_1", o.findPoints, -20)
	add("Scale_1", o.scales, 0)
	add("UpgradeStand_1", o.stands, 20)
	add("EggStation_1", o.eggStations, 30)
	for i = 1, o.barriers do
		table.insert(objects, { template = "Barrier_1", position = { 0, 0, 60 + 5 * i } })
	end
	return {
		zone = 1,
		kit = KIT,
		ground = ground,
		start = { 0, 1, -70 },
		bounds = { min = { -150, -75 }, max = { 150, 75 }, height = 40 },
		objects = objects,
	}
end

local function problemsOf(o: Options): { string }
	local root, mistakes = Builder.buildZone(plan(o) :: any, templates(), RULES)
	assert(root, table.concat(mistakes, " | "))
	return ZoneContract.check(root, 1, RULES, ZoneContract.limitsFor(RULES, WORLD))
end

local function expectProblem(o: Options, needle: string)
	local problems = problemsOf(o)
	for _, text in problems do
		if string.find(text, needle, 1, true) then
			return
		end
	end
	error(`expected "{needle}", got: {table.concat(problems, " | ")}`, 2)
end

return T.suite("tests/world/WorldLimits", function(test)
	test("a world1 zone inside every limit passes the zone check", function()
		local problems = problemsOf(options())
		T.equal(#problems, 0, table.concat(problems, " | "))
		-- The upper ends: 25 obstacles of which 15 can be knocked over (0.6), 3 fields, 12 points,
		-- no egg station and no barrier.
		local upper = options()
		upper.fixed, upper.knockOver, upper.deepSnow, upper.findPoints = 10, 15, 3, 12
		upper.eggStations, upper.barriers = 0, 0
		problems = problemsOf(upper)
		T.equal(#problems, 0, table.concat(problems, " | "))
	end)

	test("obstacle count and knock-over share are limited", function()
		local few = options()
		few.fixed = 7
		expectProblem(few, "Obstacle objects: 14, needs at least 15")
		local many = options()
		many.fixed, many.knockOver = 13, 13
		expectProblem(many, "Obstacle objects: 26, allows at most 25")
		local hard = options()
		hard.fixed, hard.knockOver = 10, 6
		expectProblem(hard, "share of Obstacle with KnockOverSize: 0.375, needs at least 0.4")
		local soft = options()
		soft.fixed, soft.knockOver = 6, 10
		expectProblem(soft, "share of Obstacle with KnockOverSize: 0.625, allows at most 0.6")
	end)

	test("deep snow fields and find points are limited", function()
		local one = options()
		one.deepSnow = 1
		expectProblem(one, "DeepSnow objects: 1, needs at least 2")
		local four = options()
		four.deepSnow = 4
		expectProblem(four, "DeepSnow objects: 4, allows at most 3")
		local few = options()
		few.findPoints = 7
		expectProblem(few, "FindPoint objects: 7, needs at least 8")
		local many = options()
		many.findPoints = 13
		expectProblem(many, "FindPoint objects: 13, allows at most 12")
	end)

	test("exactly one scale and one upgrade stand, at most one egg station and barrier", function()
		local none = options()
		none.scales, none.stands = 0, 0
		expectProblem(none, "ScaleAnchor objects: 0, needs at least 1")
		expectProblem(none, "ScalePlate objects: 0, needs at least 1")
		expectProblem(none, "UpgradeStand objects: 0, needs at least 1")
		local two = options()
		two.scales, two.stands, two.eggStations, two.barriers = 2, 2, 2, 2
		expectProblem(two, "ScaleAnchor objects: 2, allows at most 1")
		expectProblem(two, "ScalePlate objects: 2, allows at most 1")
		expectProblem(two, "UpgradeStand objects: 2, allows at most 1")
		expectProblem(two, "EggStation objects: 2, allows at most 1")
		expectProblem(two, "Barrier objects: 2, allows at most 1")
	end)
end)
