--!strict
-- Find kit models (#232, ADR 0016): every catalogue find is drawn either as its template from
-- world/kits/finds.rbxmx or as the placeholder; PineCone stays a placeholder; only World 1
-- mounts the kit; the client clones the template, never builds mesh parts or loads assets, and
-- never writes collision.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")

local T = require("../../../TestKit")
local E = require("../../../helpers/Economy")
local FindView = require("../../../../src/places/simulator/client/FindController/FindView")

local Finds = E.Config.Finds
local Visual = Finds.Visual
local KIT = "world/kits/finds.rbxmx"
local DIR = "src/places/simulator/client/FindController"

local function code(path: string): string
	local lines = {}
	for line in string.gmatch(fs.readFile(path) .. "\n", "([^\n]*)\n") do
		table.insert(lines, (string.gsub(line, "%-%-.*$", "")))
	end
	return table.concat(lines, "\n")
end

local function kitRoot(): any
	local roots = roblox.deserializeModel(fs.readFile(KIT))
	T.equal(#roots, 1, "one root, so Rojo mounts the kit as one instance")
	return roots[1]
end

local function largest(size: any): number
	return math.max(size.X, size.Y, size.Z)
end

return T.suite("FindController kit models (#232)", function(test)
	test("AC1: every catalogue find has a template in the finds kit or is drawn as the placeholder", function()
		local root = kitRoot()
		local models, placeholders = 0, 0
		for id in Finds.Items do
			local name = FindView.templateName(Visual, id)
			if name == nil then
				placeholders += 1
				continue
			end
			models += 1
			local template = root:FindFirstChild(name)
			T.isTrue(template ~= nil, `{id}: template {name} is in {KIT}`)
			T.equal(template.ClassName, "Model", `{id}: {name} is a Model`)
			T.isTrue(template.PrimaryPart ~= nil, `{id}: {name} has a PrimaryPart`)
			local meshes = 0
			for _, part in template:GetDescendants() do
				if part:IsA("BasePart") then
					-- The client never writes collision, so the kit must ship it off.
					T.equal(part.CanCollide, false, `{id}: {name}.{part.Name} has no collision`)
				end
				if part.ClassName == "MeshPart" then
					meshes += 1
					T.near(largest(part.Size), Visual.SizeStuds, 0.05, `{id}: {name}.{part.Name} is drawn at 1:1`)
				end
			end
			T.isTrue(meshes > 0, `{id}: {name} holds a MeshPart`)
		end
		T.equal(models, 5, "five finds are drawn as models")
		T.equal(placeholders, 1, "one find is drawn as the placeholder")
		for id in Visual.Templates do
			T.isTrue(Finds.Items[id] ~= nil, `template entry {id} is a catalogue find`)
		end
	end)

	test("AC1: the five Alps and secret finds map to their kit templates; PineCone is a placeholder", function()
		T.equal(FindView.templateName(Visual, "ChocolateBar"), "ChocolateBar_1")
		T.equal(FindView.templateName(Visual, "Edelweiss"), "Edelweiss_1")
		T.equal(FindView.templateName(Visual, "RockCrystal"), "RockCrystal_1")
		T.equal(FindView.templateName(Visual, "GoldenCowbell"), "GoldenCowbell_1")
		T.equal(FindView.templateName(Visual, "YetiFootprint"), "YetiFootprint_1")
		T.equal(FindView.templateName(Visual, "PineCone"), nil, "PineCone has no model yet (#179)")
		T.equal(FindView.templateName(Visual, "Diamond"), nil)
		T.equal(FindView.templateName(Visual, 5), nil)
	end)

	test("AC1: every template's mesh is the one in the upload list", function()
		local uploads = serde.decode("json", fs.readFile("tools/kit/finds/upload-list.json"))
		local root = kitRoot()
		for _, name in Visual.Templates do
			local mesh = root:FindFirstChild(name):FindFirstChild("Mesh")
			T.isTrue(mesh ~= nil, `{name} has its Mesh`)
			T.equal(mesh.MeshContent.Uri, `rbxassetid://{uploads[name].meshId}`, `{name} mesh id`)
		end
	end)

	test("AC2: only World 1 mounts the finds kit, once, under ReplicatedStorage", function()
		local world1 = serde.decode("json", fs.readFile("places/world1.project.json"))
		local node = world1.tree.ReplicatedStorage[Visual.ModelsName]
		T.isTrue(node ~= nil, `ReplicatedStorage.{Visual.ModelsName} is mounted`)
		T.equal(node["$path"], "../" .. KIT)
		local _, mounts = string.gsub(fs.readFile("places/world1.project.json"), "kits/finds%.rbxmx", "")
		T.equal(mounts, 1, "mounted once")
		for _, place in { "lobby", "arena" } do
			local text = fs.readFile(`places/{place}.project.json`)
			T.equal(string.find(text, "kits/finds", 1, true), nil, `{place} does not mount the finds kit`)
		end
	end)

	test("AC3/AC4: model sizes, marker and place in the ball", function()
		T.near(FindView.modelScale(2.5, Visual.SizeStuds) :: number, 1, 1e-12, "the kit's 2.5 studs stay 2.5")
		T.near(FindView.modelScale(2, 3) :: number, 1.5, 1e-12)
		T.equal(FindView.modelScale(0, 2.5), nil, "a template without extent is a placeholder")
		T.equal(FindView.modelScale(math.huge, 2.5), nil)
		T.equal(FindView.modelScale(0 / 0, 2.5), nil)
		local marker = FindView.markerHeight(Visual, 2)
		T.near(marker, FindView.billboardHeight(Visual, 2) - 2, 1e-12, "stars as large as under a disc")
		T.isTrue(marker > 0)
		-- A model in a ball of 10 studs with a height of 2: its bottom lies under the surface.
		local base = FindView.inBallBase(Visual, 10, 2)
		T.near(base, 5 - 2 * Visual.InBallSinkShare, 1e-12)
		T.isTrue(base < 5 and base + 2 > 5, "it sticks in and out of the ball")
		T.equal(FindView.inBallBase(Visual, 0.5, 3), 0, "never through the centre")
		T.isTrue(Visual.InBallSinkShare > 0 and Visual.InBallSinkShare < 1)
	end)

	test("AC5: models are clones, anchored, massless, without touch, query or shadow", function()
		local models = code(`{DIR}/FindModels.luau`)
		for _, line in
			{
				"local model = template:Clone()",
				"descendant.Anchored = true",
				"descendant.Massless = true",
				"descendant.CanTouch = false",
				"descendant.CanQuery = false",
				"descendant.CastShadow = false",
				"if descendant.CanCollide then",
			}
		do
			T.isTrue(string.find(models, line, 1, true) ~= nil, line)
		end
		for _, file in { "init.luau", "FindModels.luau", "FindMarker.luau", "FindView.luau" } do
			local source = code(`{DIR}/{file}`)
			for _, banned in
				{ "CreateMeshPartAsync", "PreloadAsync", "rbxassetid", "InsertService", 'Instance.new("MeshPart")' }
			do
				T.equal(string.find(source, banned, 1, true), nil, `{file}: no {banned}`)
			end
			T.equal(string.find(source, "Weld", 1, true), nil, `{file}: nothing is welded to the ball`)
		end
		local controller = code(`{DIR}/init.luau`)
		T.isTrue(
			string.find(controller, "Workspace:BulkMoveTo(moveParts, moveFrames", 1, true) ~= nil,
			"models in the ball are moved, not attached"
		)
		T.isTrue(string.find(controller, "attachment:SetAttribute(names.ClientVisual", 1, true) ~= nil, "FindVisual")
	end)
end)
