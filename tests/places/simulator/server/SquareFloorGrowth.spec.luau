--!strict
-- No growth, no shrink and no track on the village square floor (#246, ADR 0024). The server's
-- ground check calls a contact point on the plate Config.Map.SquareFloor.Surface, which is no
-- growth surface; the rest of the growth step is unchanged. Checked headless on the real Config,
-- the pure GrowthRules and TrackGrid, the real map files of world 1, and the wiring as text
-- (SurfaceService and BallStep cannot load under Lune). Runtime behaviour is for the playtest.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local T = require("../../../TestKit")
local E = require("../../../helpers/Economy")
local BallConfig = require("../../../../src/shared/Config/Ball")
local MapConfig = require("../../../../src/shared/Config/Map")
local SquareFloor = require("../../../../src/shared/SquareFloor")
local TrackGrid = require("../../../../src/shared/TrackGrid")
local GrowthRules = require("../../../../src/places/simulator/server/BallService/GrowthRules")
local GrowthModifiers = require("../../../../src/places/simulator/server/BallService/GrowthModifiers")

local SURFACE_SERVICE = "src/places/simulator/server/SurfaceService/init.luau"
local BALL_STEP = "src/places/simulator/server/BallService/BallStep.luau"
local TRAIL_CLIENT = "src/places/simulator/client/BallTrailController/init.luau"

local SETTINGS = MapConfig.SquareFloor :: any
local FLOOR = SETTINGS.Surface
local rules = GrowthRules.new(BallConfig :: any, E.Zones.maxSize)
local PER_STUD = rules.fractionPerStud(GrowthModifiers.new(E.Upgrades.effect).timeToMax(nil))

-- Source without comments, so a comment may name what the code does not do.
local function code(path: string): string
	local lines = {}
	for line in string.gmatch(fs.readFile(path) .. "\n", "([^\n]*)\n") do
		table.insert(lines, (string.gsub(line, "%-%-.*$", "")))
	end
	return table.concat(lines, "\n")
end

local function has(text: string, plain: string): boolean
	return string.find(text, plain, 1, true) ~= nil
end

-- Every square floor Foot in a world 1 map file.
local function floorsIn(path: string): { any }
	local found = {}
	for _, root in roblox.deserializeModel(fs.readFile(path)) do
		for _, instance in root:GetDescendants() do
			if SquareFloor.isFoot(instance, SETTINGS) then
				table.insert(found, instance)
			end
		end
	end
	return found
end

-- The server step of BallStep on flat ground, headless: a ball rolled at walk speed along -Z
-- through a plate of `diameter` centred at z = 0, sampled every 0.1 s. The contact point is on
-- the plate when it lies within the circle (the snow ground at the Foot's underside). Returns
-- the fraction before, on and after the plate, and the track cells marked on the plate.
local function rollAcross(start: number, diameter: number, zone: number): (number, number, number, number, number)
	local grid = TrackGrid.new(BallConfig :: any)
	local radius = diameter / 2
	local step, dt = BallConfig.WalkSpeed * 0.1, 0.1
	local fraction, credit = start, 0
	local beforePlate, onPlateMin, onPlateMax, plateCells = start, math.huge, -math.huge, 0
	local z = radius + 40
	local now = 0
	local floorX = 1.5 -- off the cell border at x = 0
	while z > -(radius + 40) do
		z -= step
		now += dt
		local onPlate = SquareFloor.insideRound(floorX, -0.074, z, diameter, 0.148, diameter, SETTINGS.HeightMargin)
		local surface = if onPlate then FLOOR else BallConfig.Surfaces.Snow
		local multiplier = rules.surfaceMultiplier(surface)
		local before = grid.cellCount()
		local onTrack = grid.advance(floorX, z, now, step, multiplier > 0)
		if grid.cellCount() > before then
			-- A cell at the rim was rolled on snow too and is track as before; only a cell that
			-- lies fully on the plate would be track the plate made.
			local size = BallConfig.TrackCellSize
			local leftMin = math.floor((z + step) / size) * size
			if leftMin > -radius and leftMin + size < radius then
				plateCells += 1
			end
		end
		local block = rules.growthBlock({
			paused = false,
			atMax = fraction >= 1,
			hasCharacter = true,
			inRange = true,
			grounded = true,
			surface = surface,
			onTrack = onTrack,
			distance = step,
		})
		local counted
		counted, credit = rules.consumeCredit(credit, if block == nil then step else 0, dt)
		if block == nil then
			fraction = rules.grow(fraction, counted, PER_STUD, multiplier)
		end
		if onPlate then
			if onPlateMin == math.huge then
				beforePlate = fraction
			end
			T.equal(block, "NoSnow", `zone {zone}: no growth sample on the plate at z={z}`)
			onPlateMin = math.min(onPlateMin, fraction)
			onPlateMax = math.max(onPlateMax, fraction)
		end
	end
	return beforePlate, onPlateMin, onPlateMax, fraction, plateCells
end

return T.suite("Simulator square floor growth (#246)", function(test)
	test("the plate's surface is no surface tag and has no growth multiplier", function()
		T.equal(FLOOR, "SquareFloor", "the name the client uses for the dust too")
		for _, tag in BallConfig.SurfacePriority do
			T.isTrue(tag ~= FLOOR, `not the tag {tag}`)
		end
		T.equal(rules.surfaceMultiplier(FLOOR), 0, "no growth")
		local block = rules.growthBlock({
			paused = false,
			atMax = false,
			hasCharacter = true,
			inRange = true,
			grounded = true,
			surface = FLOOR,
			onTrack = false,
			distance = 1,
		})
		T.equal(block, "NoSnow", "GrowthBlock on the plate")
	end)

	test("AC2: a blocked sample never changes the size, at any fraction", function()
		for _, fraction in { 0, 0.2, 0.5, 0.999, 1 } do
			T.equal(rules.grow(fraction, 1.6, PER_STUD, rules.surfaceMultiplier(FLOOR)), fraction, `{fraction}`)
		end
	end)

	test("AC1, AC2: the ball grows on the snow, stays the same on the plate, grows again after it", function()
		-- Zone 1's floor is 74 studs wide (#243).
		local before, low, high, after, cells = rollAcross(0.2, 74, 1)
		T.isTrue(before > 0.2, "grew on the snow before the plate")
		T.equal(low, before, "no shrink on the plate")
		T.equal(high, before, "no growth on the plate")
		T.isTrue(after > high, "grows again on the snow after the plate")
		T.equal(cells, 0, "AC3: no track cell on the plate")
	end)

	test("AC4: the rule is the same in every zone and depends only on the plate", function()
		for _, zone in { 1, 7 } do
			local before, low, high = rollAcross(0.5, 74, zone)
			T.equal(low, before, `zone {zone}`)
			T.equal(high, before, `zone {zone}`)
		end
		local surfaceService = code(SURFACE_SERVICE)
		T.equal(string.find(surfaceService, "[Zz]one"), nil, "SurfaceService knows no zone")
	end)

	test("AC4: zone 1 has the plate, zone 7 and the Placeholder have none", function()
		local zone1 = floorsIn("world/world1/Zone01.rbxmx")
		T.equal(#zone1, 1, "one square floor in zone 1")
		T.near(zone1[1].Size.X, 74, 0.5, "placed at scale 0.74")
		T.equal(#floorsIn("world/world1/Zone07.rbxmx"), 0, "zone 7 has no plate: growth unchanged")
		T.equal(#floorsIn("world/world1/Placeholder.rbxmx"), 0, "no plate on the Placeholder")
	end)

	test("wiring: the server asks the shared floor rule before the tags, BallStep uses it", function()
		local source = code(SURFACE_SERVICE)
		T.isTrue(has(source, 'require(Shared:WaitForChild("SquareFloor"))'), "the shared rule")
		T.isTrue(has(source, "SquareFloor.index(map, MapConfig.SquareFloor)"), "the same settings as the client")
		T.isTrue(has(source, "workspace:FindFirstChild(MapConfig.FolderName)"), "Workspace.Map")
		local floorAt = string.find(source, "index.covers(hit.Position)", 1, true)
		local tagAt = string.find(source, "return SurfaceService.classify(hit.Instance)", 1, true)
		T.isTrue(floorAt ~= nil and tagAt ~= nil and floorAt < tagAt, "the plate wins over the tag below it")
		T.isTrue(has(source, "return MapConfig.SquareFloor.Surface"), "the configured name")
		T.isTrue(has(source, "squareFloors="), "startup line counts the floors")
		local step = code(BALL_STEP)
		T.isTrue(has(step, "local surface = if hit then deps.surfaces.surfaceAt(hit) else AIR"), "BallStep")
		T.equal(string.find(step, "surfaces.classify", 1, true), nil, "no second path past the plate")
		T.isTrue(has(step, "state.track.advance(position.X, position.Z, now, distance, multiplier > 0)"), "track")
	end)

	test("no new physics: nothing writes collision, query or tags on the plate", function()
		for _, path in { SURFACE_SERVICE, "src/shared/SquareFloor.luau" } do
			local source = code(path)
			for _, word in { "CanCollide", "CanQuery", "CanTouch", "AddTag", "SetAttribute", "Parent =" } do
				T.equal(string.find(source, word, 1, true), nil, `{path}: {word}`)
			end
		end
	end)

	test("AC3: the client grid marks no plate cell either, so it stays the server's", function()
		T.isTrue(has(code(TRAIL_CLIENT), "onSnow = rules.isSnow(surface) and not onFloor,"))
	end)
end)
