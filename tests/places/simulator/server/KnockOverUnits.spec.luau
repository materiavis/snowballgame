--!strict
-- Knock-over of kit templates (issue #166, ADR 0002 "Knock-over"): which unit a knock-over
-- takes out, which boxes must be clear for its return, one count per unit, and nothing of an
-- out template touched or counted. On a fake tree and the real Config; the Roblox wiring is
-- checked in the source, runtime behaviour is for the playtest.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local T = require("../../../TestKit")
local BallConfig = require("../../../../src/shared/Config/Ball")
local HitRules = require("../../../../src/places/simulator/server/BallService/HitRules")
local KnockOverUnits = require("../../../../src/places/simulator/server/BallService/KnockOverUnits")
local ObstacleRules = require("../../../../src/places/simulator/server/BallService/ObstacleRules")

local obstacleRules = ObstacleRules.new(BallConfig :: any)
local hitRules = HitRules.new(BallConfig :: any)

type Node = {
	name: string,
	class: string, -- "Workspace", "Folder", "Model", "Part"
	parent: Node?,
	box: boolean?, -- carries the Obstacle tag
	knockOverSize: number?,
}

local function node(name: string, class: string, parent: Node?, box: boolean?, size: number?): Node
	return { name = name, class = class, parent = parent, box = box, knockOverSize = size }
end

local function newTree(all: { Node }): KnockOverUnits.Tree
	return {
		parentOf = function(n: any): any?
			return (n :: Node).parent
		end,
		isTemplate = function(n: any): boolean
			return (n :: Node).class == "Model"
		end,
		boxesIn = function(unit: any): { any }
			local found = {}
			for _, candidate in all do
				local p = candidate.parent
				while p ~= nil do
					if p == unit then
						if candidate.box then
							table.insert(found, candidate)
						end
						break
					end
					p = p.parent
				end
			end
			return found
		end,
	}
end

-- The world1 layout: Workspace.Map.Placeholder with loose parts and a kit-shaped template.
local workspace = node("Workspace", "Workspace", nil)
local map = node("Map", "Folder", workspace)
local placeholder = node("Placeholder", "Folder", map)
local smallObstacle = node("SmallObstacle", "Part", placeholder, true, 1)
local largeObstacle = node("LargeObstacle", "Part", placeholder, true)
local kit = node("KitSmallObstacle", "Model", placeholder)
local kitMesh = node("Mesh", "Part", kit)
local kitFoot = node("Foot", "Part", kit, true, 1)
local kitTop = node("Top", "Part", kit, true, 1)
-- A zone built by the world builder: Zone01.Objects.<template copy>, and a fixed fir.
local zone = node("Zone01", "Folder", map)
local objects = node("Objects", "Folder", zone)
local pebble = node("Pebble_Z01_1_03", "Model", objects)
local pebbleFoot = node("Foot", "Part", pebble, true, 0.93)
local fir = node("LargeFir_1_04", "Model", objects)
local firFoot = node("Foot", "Part", fir, true)
local firTop = node("Top", "Part", fir, true)
-- A template inside a larger Model (a group): only the template goes.
local group = node("Group", "Model", objects)
local nested = node("Pebble_Z01_2_05", "Model", group)
local nestedFoot = node("Foot", "Part", nested, true, 0.93)
local looseInWorkspace = node("Loose", "Part", workspace, true, 1)

local all = {
	smallObstacle,
	largeObstacle,
	kit,
	kitMesh,
	kitFoot,
	kitTop,
	pebble,
	pebbleFoot,
	fir,
	firFoot,
	firTop,
	group,
	nested,
	nestedFoot,
	looseInWorkspace,
}
local tree = newTree(all)

local function always(_size: any): boolean
	return true
end

local function never(_size: any): boolean
	return false
end

-- Knock-over size rule stand-in: a number attribute means knock-over-able for this ball.
local function sized(size: any): boolean
	return type(size) == "number"
end

local function contact(box: Node): ObstacleRules.Contact
	return { obstacle = box, knockOverSize = box.knockOverSize, unit = KnockOverUnits.unitOf(tree, box) }
end

return T.suite("Simulator knock-over units (#166)", function(test)
	test("AC1: a box in a template Model takes the whole Model", function()
		T.equal(KnockOverUnits.unitOf(tree, kitFoot), kit, "fixture Foot")
		T.equal(KnockOverUnits.unitOf(tree, kitTop), kit, "fixture Top")
		T.equal(KnockOverUnits.unitOf(tree, pebbleFoot), pebble, "zone template copy")
		T.equal(KnockOverUnits.unitOf(tree, nestedFoot), nested, "only the template, not the group around it")
	end)

	test("AC3: a box that is not in a template Model is its own unit", function()
		T.equal(KnockOverUnits.unitOf(tree, smallObstacle), smallObstacle, "Placeholder Folder")
		T.equal(KnockOverUnits.unitOf(tree, largeObstacle), largeObstacle)
		T.equal(KnockOverUnits.unitOf(tree, looseInWorkspace), looseInWorkspace, "Workspace is no template")
		T.equal(#KnockOverUnits.boxesToClear(tree, smallObstacle, smallObstacle), 1)
		T.equal(KnockOverUnits.boxesToClear(tree, smallObstacle, smallObstacle)[1], smallObstacle)
	end)

	test("AC2: every box of the template must be clear before it returns", function()
		local boxes = KnockOverUnits.boxesToClear(tree, kit, kitFoot)
		T.equal(#boxes, 2, "Foot and Top, not the mesh")
		local seen: { [any]: boolean } = {}
		for _, box in boxes do
			seen[box] = true
		end
		T.isTrue(seen[kitFoot] and seen[kitTop])
		T.isTrue(not seen[kitMesh], "the mesh is not a box")
		local untagged = newTree({ kit, kitMesh })
		local fallback = KnockOverUnits.boxesToClear(untagged, kit, kitFoot)
		T.equal(#fallback, 1, "tag gone while out: the knocked box still counts")
		T.equal(fallback[1], kitFoot)
	end)

	test("AC4: two boxes of one template touched in one sample are one knock-over and no touch", function()
		local outcome = obstacleRules.evaluate({}, { contact(kitFoot), contact(kitTop) }, false, always)
		T.equal(#outcome.knockOvers, 1)
		T.equal(outcome.knockOvers[1], kitFoot)
		T.equal(#outcome.touches, 0, "the second box is not a touch")
		T.equal(outcome.hit, false)
		T.isTrue(outcome.contacts[kitFoot] and outcome.contacts[kitTop])
	end)

	test("AC4: a box without KnockOverSize goes with its knocked template, no collision", function()
		local fixedTop = node("Top", "Part", kit, true)
		local outcome = obstacleRules.evaluate(
			{},
			{ contact(fixedTop), contact(kitFoot) },
			false,
			sized,
			function(): boolean
				return false
			end
		)
		T.equal(#outcome.knockOvers, 1)
		T.equal(outcome.knockOvers[1], kitFoot)
		T.equal(#outcome.touches, 0)
		T.equal(outcome.hit, false)
	end)

	test("a fixed multi-box obstacle is never knocked over and still collides", function()
		local outcome = obstacleRules.evaluate({}, { contact(firFoot), contact(firTop) }, false, sized)
		T.equal(#outcome.knockOvers, 0)
		T.equal(#outcome.touches, 2)
		T.equal(outcome.hit, true)
	end)

	test("AC3: separate units are still separate knock-overs; without a unit as before", function()
		local outcome = obstacleRules.evaluate({}, { contact(smallObstacle), contact(kitFoot) }, false, always)
		T.equal(#outcome.knockOvers, 2)
		local plain = obstacleRules.evaluate(
			{},
			{ { obstacle = "a", knockOverSize = 1 }, { obstacle = "b" } },
			false,
			sized
		)
		T.equal(#plain.knockOvers, 1)
		T.equal(plain.knockOvers[1], "a")
		T.equal(plain.touches[1], "b")
		T.equal(plain.hit, true)
		local small = obstacleRules.evaluate({}, { contact(kitFoot), contact(kitTop) }, false, never)
		T.equal(#small.knockOvers, 0, "too small: both boxes are touches")
		T.equal(#small.touches, 2)
	end)

	test("AC4: a unit is taken once, released on return", function()
		local tracker = KnockOverUnits.newTracker()
		T.equal(tracker.take(kit), true)
		T.equal(tracker.take(kit), false, "second box or second ball: not again")
		T.equal(tracker.isOut(kit), true)
		T.equal(tracker.take(smallObstacle), true, "other units are independent")
		tracker.release(kit)
		T.equal(tracker.isOut(kit), false)
		T.equal(tracker.take(kit), true, "back in the world: can be knocked over again")
	end)

	test("AC4: while the template is out nothing of it is touched, remembered or counted", function()
		-- The BallStep order on a model of Obstacles: out units give no contacts and no gap.
		local tracker = KnockOverUnits.newTracker()
		local memory: HitRules.Memory = { [kitTop] = true } -- Top belonged to the last hit
		local contacts: { [any]: boolean }? = {}
		local knockOvers, hits, repeats = 0, 0, 0
		local function inWorld(box: Node): boolean
			return not tracker.isOut(KnockOverUnits.unitOf(tree, box))
		end
		local function sample(touching: { Node }, canKnockOver: (any) -> boolean)
			hitRules.forget(memory, function(box: any): number?
				return if inWorld(box) then 0 else nil
			end)
			local current = {}
			for _, box in touching do
				if inWorld(box) then
					table.insert(current, contact(box))
				end
			end
			local outcome = obstacleRules.evaluate(contacts, current, false, canKnockOver, function(o: any): boolean
				return memory[o] == true
			end)
			for _, box in outcome.knockOvers do
				if tracker.take(KnockOverUnits.unitOf(tree, box)) then
					knockOvers += 1
				end
			end
			hits += if outcome.hit then 1 else 0
			repeats += #outcome.repeats
			hitRules.remember(memory, outcome.contacts)
			contacts = outcome.contacts
		end
		sample({ kitFoot, kitTop }, always)
		T.equal(knockOvers, 1, "KnockOvers +1 for two boxes")
		for _ = 1, 5 do
			sample({ kitFoot, kitTop }, never)
		end
		T.equal(knockOvers, 1)
		T.equal(hits, 0, "no Collisions while out")
		T.equal(repeats, 0, "no SameHits while out")
		T.equal(memory[kitFoot], nil, "forgotten: gapTo is nil while out")
		T.equal(memory[kitTop], nil)
		tracker.release(kit)
		sample({}, never)
		sample({ kitFoot }, never)
		T.equal(hits, 1, "back: a ball too small for it collides as a new touch")
	end)

	test("Obstacles takes the unit out and checks every box on return (source)", function()
		local source = fs.readFile("src/places/simulator/server/BallService/Obstacles.luau")
		local function has(text: string): boolean
			return string.find(source, text, 1, true) ~= nil
		end
		T.isTrue(has("unit = unitOf(part),"), "contacts carry the unit")
		T.isTrue(has("unit.Parent = nil"), "knock-over takes the unit out")
		T.isTrue(has("unit.Parent = parent"), "and brings the unit back")
		T.isTrue(not has("obstacle.Parent = nil"), "not only the box")
		T.isTrue(has("isBallAt(KnockOverUnits.boxesToClear(tree, unit, box))"), "every box clear on return")
		T.isTrue(has("knockedOver.take(unit)"), "once per unit")
		T.isTrue(has('node:IsA("Model") and not node:IsA("WorldRoot")'), "Workspace is no template")
		local step = fs.readFile("src/places/simulator/server/BallService/BallStep.luau")
		T.isTrue(string.find(step, "if deps.obstacles.knockOver(obstacle) then", 1, true) ~= nil, "counted once")
	end)
	test("AC5: world1 has a kit-shaped knock-over fixture the switch can name", function()
		local root = roblox.deserializeModel(fs.readFile("world/world1/Placeholder.rbxmx"))[1]
		local fixture = root:FindFirstChild("KitSmallObstacle")
		T.isTrue(fixture ~= nil and fixture.ClassName == "Model", "a Model in Placeholder")
		local model = fixture :: any
		T.isTrue(model.PrimaryPart ~= nil and model.PrimaryPart.Name == "Foot", "PrimaryPart Foot, as in the kit")
		local boxes, visible = 0, 0
		for _, part in model:GetChildren() do
			if part:HasTag(BallConfig.ObstacleTag) then
				boxes += 1
				T.equal(part.Transparency, 1, `{part.Name} is an invisible box`)
				T.equal(part:GetAttribute(BallConfig.KnockOverSizeAttribute), 1, `{part.Name} KnockOverSize`)
			else
				visible += 1
				T.equal(part.Name, "Mesh")
				T.equal(part.CanCollide, false, "the visible part does not collide")
				T.isTrue(part.Transparency < 1)
				T.equal(part.ClassName, "Part", "no external asset id")
			end
		end
		T.equal(boxes, 2, "Foot and Top: a ball touches two boxes of one template")
		T.equal(visible, 1)
		local named = 0
		for _, instance in root:GetDescendants() do
			if instance.Name == "KitSmallObstacle" then
				named += 1
			end
		end
		T.equal(named, 1, "the name is unique for BallRunAtObstacle")
		-- The straight run along -Z from the spawn (x = 0) stays clear: same lane as SmallObstacle.
		local foot = model.PrimaryPart.CFrame.Position
		T.isTrue(math.abs(foot.X) >= 20, "off the spawn's -Z line")
	end)
end)
