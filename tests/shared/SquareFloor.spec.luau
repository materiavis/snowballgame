--!strict
-- SquareFloor (#236 owner instruction, #246 AC3, ADR 0024): the rule "this contact point is on the
-- village square floor", checked headless on the real kit template of main (deco01 set,
-- world/kits/world1.rbxmx) and on the names the world builder gives placed copies.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local T = require("../TestKit")
local MapConfig = require("../../src/shared/Config/Map")
local SquareFloor = require("../../src/shared/SquareFloor")

local SETTINGS = MapConfig.SquareFloor :: any
local PREFIX = SETTINGS.TemplatePrefix
local KIT = "world/kits/world1.rbxmx"

local function kitTemplate(name: string): any
	for _, template in roblox.deserializeModel(fs.readFile(KIT))[1]:GetChildren() do
		if template.Name == name then
			return template
		end
	end
	return nil
end

return T.suite("Shared SquareFloor (#236, #246)", function(test)
	test("the kit template and every copy the world builder places are recognised", function()
		T.isTrue(SquareFloor.isFloorName("SquareFloor_1", PREFIX), "kit template")
		-- tools/world/Builder.luau names a copy string.format("%s_%02d", template, index);
		-- zone 1 of #243 places it as SquareFloor_1_40.
		T.isTrue(SquareFloor.isFloorName(string.format("%s_%02d", "SquareFloor_1", 40), PREFIX), "placed copy")
		T.isTrue(SquareFloor.isFloorName("SquareFloor_1_Test", PREFIX), "Studio stand-in")
		T.isTrue(SquareFloor.isFloorName(MapConfig.TrailTest.FloorName, PREFIX), "the BallTrailTestGeometry stand-in")
		for _, other in { "Scale_1", "SquareFloor", "Square_Floor_1", "DecoSquareFloor_1", "" } do
			T.equal(SquareFloor.isFloorName(other, PREFIX), false, other)
		end
		T.equal(SquareFloor.isFloorName("SquareFloor_1", ""), false, "an empty prefix matches nothing")
	end)

	test("the kit template on main: Foot is the base, round, not queryable and not colliding", function()
		local template = kitTemplate("SquareFloor_1")
		T.isTrue(template ~= nil, `SquareFloor_1 is in {KIT}`)
		T.isTrue(template:IsA("Model"), "a Model")
		local foot = template:FindFirstChild(SETTINGS.FootName)
		T.isTrue(foot ~= nil and foot:IsA("BasePart"), "has a Foot part")
		T.equal(template.PrimaryPart, foot, "Foot is the PrimaryPart (the base the builder places)")
		T.equal(foot.Size.X, foot.Size.Z, "round plate: Foot as wide as deep")
		-- The reason the rule is needed at all: every ground ray passes through the plate.
		T.equal(foot.CanQuery, false, "Foot not queryable")
		T.equal(foot.CanCollide, false, "Foot not colliding")
		local mesh = template:FindFirstChild("Mesh")
		T.isTrue(mesh ~= nil, "has its Mesh")
		T.equal(mesh.CanQuery, false, "Mesh not queryable")
		T.near(mesh.Size.X, foot.Size.X, 1e-3, "the Foot is the plate's width")
		T.isTrue(SquareFloor.isFoot(foot, SETTINGS), "isFoot finds it")
		T.equal(SquareFloor.isFoot(mesh, SETTINGS), false, "the Mesh is not the Foot")
		local scale = kitTemplate("Scale_1")
		local scaleFoot = scale and scale:FindFirstChild(SETTINGS.FootName)
		if scaleFoot then
			T.equal(SquareFloor.isFoot(scaleFoot, SETTINGS), false, "another template's Foot is no floor")
		end
	end)

	test("a contact point is on the plate inside the circle, not in the corners of the box", function()
		local d, h, m = 74, 0.148, SETTINGS.HeightMargin
		local r = d / 2
		-- The contact point on the snow ground lies at the Foot's underside (local Y = -h / 2).
		local y = -h / 2
		T.isTrue(SquareFloor.insideRound(0, y, 0, d, h, d, m), "centre")
		T.isTrue(SquareFloor.insideRound(r - 0.01, y, 0, d, h, d, m), "just inside the rim")
		T.isTrue(SquareFloor.insideRound(0, y, -(r - 0.01), d, h, d, m), "just inside the rim, other axis")
		T.equal(SquareFloor.insideRound(r + 0.01, y, 0, d, h, d, m), false, "just outside the rim")
		T.equal(SquareFloor.insideRound(r * 0.8, y, r * 0.8, d, h, d, m), false, "corner of the box")
		T.isTrue(SquareFloor.insideRound(r * 0.7, y, r * 0.7, d, h, d, m), "inside the circle diagonally")
		-- Height: the ground below the plate counts, a bridge above it or a cave below does not.
		T.isTrue(SquareFloor.insideRound(0, -h / 2 - m + 0.01, 0, d, h, d, m), "within the margin below")
		T.equal(SquareFloor.insideRound(0, -h / 2 - m - 0.01, 0, d, h, d, m), false, "too far below")
		T.equal(SquareFloor.insideRound(0, h / 2 + m + 0.01, 0, d, h, d, m), false, "too far above")
		-- A non-square box uses its narrower width.
		T.equal(SquareFloor.insideRound(45, y, 0, 100, h, 80, m), false, "narrower width decides")
		T.equal(SquareFloor.insideRound(0 / 0, y, 0, d, h, d, m), false, "NaN is never on the plate")
	end)

	test("the Studio stand-in matches the zone 1 placement and the rule", function()
		local layout = MapConfig.TrailTest :: any
		T.equal(layout.FloorDiameter, 74, "zone 1 places the floor at scale 0.74 of 100 studs (#243)")
		-- The stand-in's Foot lies just under the ground top (round 2, F5): rays hit the snow, as
		-- with the kit's non-colliding plate, and the snow's top is within the margin above it.
		T.isTrue(layout.FloorSink > 0, "the Foot's top is below the ground: rays hit the snow first")
		T.isTrue(layout.FloorSink <= SETTINGS.HeightMargin, "the ground above the stand-in counts")
		T.isTrue(layout.DiscRise > 0 and layout.DiscRise < 0.05 + 1e-9, "the disc shows just above the snow")
		T.isTrue(layout.PatchRise <= 0.05 + 1e-9, "patches stick out no more than the zone's deep snow")
		local tags = {}
		for _, patch in layout.Patches do
			table.insert(tags, patch.Tag)
		end
		T.equal(table.concat(tags, ","), "Ice,Grass,DeepSnow", "AC1 and AC4 surfaces in walking order")
	end)
end)
