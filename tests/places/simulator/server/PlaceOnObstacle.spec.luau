--!strict
-- Studio switch BallPlaceOnObstacle (issue #166, ADR 0002 "Playtest hooks"): its value, the
-- lookup among knocked-over units, the spot, and that it is Studio-only, no recovery, and
-- reads the knocked-over units instead of GetTagged. The placement itself needs Studio.

local fs = require("@lune/fs")
local T = require("../../../TestKit")
local PlaceOnObstacle = require("../../../../src/places/simulator/server/BallService/PlaceOnObstacle")

local DIR = "src/places/simulator/server/BallService"

local function has(source: string, text: string): boolean
	return string.find(source, text, 1, true) ~= nil
end

return T.suite("Simulator BallPlaceOnObstacle (#166)", function(test)
	test("a name, spaces trimmed", function()
		T.equal(PlaceOnObstacle.parse("KitSmallObstacle"), "KitSmallObstacle")
		T.equal(PlaceOnObstacle.parse("  SmallObstacle "), "SmallObstacle")
	end)

	test("nonsense only warns", function()
		for _, value: any in { "", "   ", "KitSmallObstacle,1", 5, true, string.rep("x", 101) } do
			local name, problem = PlaceOnObstacle.parse(value)
			T.equal(name, nil, tostring(value))
			T.isTrue(type(problem) == "string", tostring(value))
		end
	end)

	test("only knocked-over units, by their name; duplicates are reported", function()
		local kit = { name = "KitSmallObstacle", boxes = { "Foot", "Top" } }
		local small = { name = "SmallObstacle", boxes = { "SmallObstacle" } }
		local entry, count = PlaceOnObstacle.pick("KitSmallObstacle", { small, kit })
		T.equal(entry, kit)
		T.equal(count, 1)
		local none, zero = PlaceOnObstacle.pick("KitSmallObstacle", { small })
		T.equal(none, nil, "not knocked over: nothing to place on")
		T.equal(zero, 0)
		local _, two = PlaceOnObstacle.pick("Pebble", { { name = "Pebble" }, { name = "Pebble" } })
		T.equal(two, 2)
	end)

	test("the spot is the middle of the boxes under the highest top", function()
		-- The world1 fixture: Foot 0..0.5 and Top 0.5..1 at (-20, -90).
		local x, z, top = PlaceOnObstacle.spot({ { x = -20, z = -90, top = 0.5 }, { x = -20, z = -90, top = 1 } })
		T.equal(x, -20)
		T.equal(z, -90)
		T.equal(top, 1)
		local mx, mz = PlaceOnObstacle.spot({ { x = 0, z = 0, top = 1 }, { x = 2, z = -4, top = 1 } })
		T.equal(mx, 1)
		T.equal(mz, -2)
	end)

	test("Studio-only, no recovery, uses the knocked-over units, resets itself", function()
		local init = fs.readFile(`{DIR}/init.luau`)
		local setUp = string.find(init, "local function setUpStudio", 1, true)
		local new = string.find(init, "PlaceOnObstacle.new(", 1, true)
		T.isTrue(setUp ~= nil and new ~= nil and (new :: number) > (setUp :: number), "built inside setUpStudio")
		T.isTrue(has(init, "knockedOut = obstacles.knockedOut,"), "lookup through Obstacles, not GetTagged")
		local source = fs.readFile(`{DIR}/PlaceOnObstacle.luau`)
		for _, forbidden in { "recover(", "SetAttribute", "GetTagged", "CollectionService" } do
			T.isTrue(not has(source, forbidden), `no {forbidden}`)
		end
		T.isTrue(has(source, "deps.moveTo(state, ball)"), "moves the ball like BallPlaceBehindObstacle")
		T.isTrue(has(source, "humanoid:MoveTo(rootPosition)"), "stops a running walk")
		local switches = fs.readFile(`{DIR}/StudioSwitches.luau`)
		T.isTrue(has(switches, '"BallPlaceOnObstacle"'), "switch name")
		T.isTrue(has(switches, "bindValue(PLACE_ON_SWITCH, PLACE_ON_IDLE"), "value switch: resets to idle")
		local obstacles = fs.readFile(`{DIR}/Obstacles.luau`)
		T.isTrue(has(obstacles, "knockedBox[unit] = obstacle"), "remembered when knocked over")
		local _, cleared = string.gsub(obstacles, "knockedBox%[unit%] = nil", "")
		T.equal(cleared, 2, "forgotten on the return and when its parent is gone")
	end)
end)
