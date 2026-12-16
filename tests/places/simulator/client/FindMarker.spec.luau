--!strict
-- The find markers (#197, concept 7.7, 8.5, ADR 0026): the real FindController with the real find
-- models on the headless harness, fed like the server does. In the world every find shows its
-- rarity's colour and its stars or the crown, readable in real pixels at every distance. In the
-- ball there is no plate, no rarity colour alone, and the finds leave the snow visible.

local fs = require("@lune/fs")
local T = require("../../../TestKit")
local roblox = require("@lune/roblox") :: any
local RobloxHarness = require("../../../client/Ui/RobloxHarness")
local TextMetrics = require("../../../client/Ui/TextMetrics")
local BallConfig = require("../../../../src/shared/Config/Ball") :: any
local Finds = require("../../../../src/shared/Config/Finds") :: any
local PetUi = require("../../../../src/shared/Config/PetUi") :: any
local RarityConfig = require("../../../../src/shared/Config/Rarity") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any
local WorldRules = require("../../../../src/shared/Config/WorldRules") :: any
local ZonesConfig = require("../../../../src/shared/Config/Zones") :: any
local CameraFit = require("../../../../src/places/simulator/client/CameraController/CameraFit")
local FindView = require("../../../../src/places/simulator/client/FindController/FindView")

local Visual = Finds.Visual
local Look = PetUi.FindMarker
local names = Finds.DiagnosticAttributes
local USER = 7
local CAPTION_FLOOR = 12
local KIT = "world/kits/finds.rbxmx"

local IDS: { string } = {}
for id in Finds.Items do
	table.insert(IDS, id)
end
table.sort(IDS)

-- A signal that can be fired, as the harness has none for services.
local function signal(): any
	local callbacks: { [any]: any } = {}
	return {
		Connect = function(_self: any, callback: any)
			local connection = {}
			callbacks[connection] = callback
			function connection.Disconnect()
				callbacks[connection] = nil
			end
			return connection
		end,
		fire = function(...: any)
			for _, callback in table.clone(callbacks) do
				callback(...)
			end
		end,
	}
end

-- What the controller asks of the 3D world and lune does not have.
local ballAdded, ballRemoved = signal(), signal()
roblox.implementProperty("Folder", "ChildAdded", function()
	return ballAdded
end)
roblox.implementProperty("Folder", "ChildRemoved", function()
	return ballRemoved
end)
roblox.implementMethod("Workspace", "BulkMoveTo", function(_self: any, parts: { any }, frames: { any })
	for index, part in parts do
		part.CFrame = frames[index]
	end
end)
roblox.implementMethod("Model", "GetBoundingBox", function(model: any): (any, any)
	local mesh = model:FindFirstChild("Mesh") -- the Foot lies inside it
	return roblox.CFrame.new(mesh.CFrame.Position), mesh.Size
end)

local function start(width: number, height: number, touch: boolean, withoutKit: boolean?)
	ballAdded, ballRemoved = signal(), signal()
	local h = RobloxHarness.new()
	h.screenSize.width, h.screenSize.height = width, height
	local attributes: { [string]: any } = {}
	local playerGui = roblox.Instance.new("Folder")
	local player = {
		UserId = USER,
		SetAttribute = function(_self: any, name: string, value: any)
			attributes[name] = value
		end,
		GetAttribute = function(_self: any, name: string)
			return attributes[name]
		end,
		GetAttributeChangedSignal = signal,
		WaitForChild = function()
			return playerGui
		end,
	}
	h.services.Players = {
		LocalPlayer = player,
		PlayerAdded = signal(),
		GetPlayers = function()
			return { player }
		end,
		GetPlayerByUserId = function(_self: any, id: number)
			return if id == USER then player else nil
		end,
	}
	h.services.UserInputService = { TouchEnabled = touch }
	h.services.RunService = { Heartbeat = signal() }
	if not withoutKit then
		h.services.ReplicatedStorage.mounts[Visual.ModelsName] = roblox.deserializeModel(fs.readFile(KIT))[1]
	end
	local world = roblox.Instance.new("Workspace")
	local function child(class: string, name: string): any
		local item = roblox.Instance.new(class)
		item.Name = name
		item.Parent = world
		return item
	end
	local terrain, camera = child("Terrain", "Terrain"), child("Camera", "Camera")
	camera.CFrame = roblox.CFrame.new()
	world.CurrentCamera = camera
	local balls = child("Folder", BallConfig.FolderName)
	h.services.Workspace = world
	local update = signal()
	h.stubs["src/shared/Net/init.luau"] = {
		waitForRemote = function()
			return { OnClientEvent = update }
		end,
	}
	h.load("Client/PlaceControllers/FindController").Start()

	return {
		h = h,
		terrain = terrain,
		camera = camera,
		playerGui = playerGui,
		attributes = attributes,
		send = update.fire,
		models = function(): any
			return world:FindFirstChild(Visual.ModelFolderName)
		end,
		spawn = function(slot: number, findId: string): any
			update.fire("Spawn", slot, findId, roblox.Vector3.new(slot % 100, 0, 0))
			return terrain:FindFirstChild(`Find_{slot}`).FindBillboard
		end,
		ball = function(diameter: number): any
			local ball = roblox.Instance.new("Part")
			ball.Size = roblox.Vector3.one * diameter
			ball:SetAttribute(BallConfig.OwnerAttribute, USER)
			ball.Parent = balls
			ballAdded.fire(ball)
			return ball
		end,
	}
end

-- Puts the billboard's content on a canvas, as Roblox sizes it where one stud is `stud` pixels.
local function draw(h: any, gui: any, stud: number): any
	local size = gui.Size
	local canvas = h.screen(size.X.Scale * stud + size.X.Offset, size.Y.Scale * stud + size.Y.Offset)
	for _, child in gui:GetChildren() do
		child:Clone().Parent = canvas
	end
	h.layout(canvas)
	return canvas
end

local function find(root: any, name: string): any
	return root:FindFirstChild(name, true)
end

local function rgbOf(colour: any): { number }
	return { math.round(colour.R * 255), math.round(colour.G * 255), math.round(colour.B * 255) }
end

local function sameColour(actual: { number }, wanted: { number }, what: string?)
	T.equal(table.concat(actual, " "), table.concat(wanted, " "), what)
end

local function luminance(rgb: { number }): number
	local function channel(value: number): number
		local c = value / 255
		return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(rgb[1]) + 0.7152 * channel(rgb[2]) + 0.0722 * channel(rgb[3])
end

local function contrast(a: { number }, b: { number }): number
	local la, lb = luminance(a), luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

local function count(root: any, class: string?): number
	local n = 0
	for _, item in root:GetDescendants() do
		if class == nil or item.ClassName == class then
			n += 1
		end
	end
	return n
end

-- How the game shows a ball held in front of the character: its radius in pixels, the pixels per
-- stud at its centre and the direction to the camera. Roblox's usual zoom (12.5 studs, looking
-- 15 degrees down), or the minimum CameraController sets for a larger ball.
local function ballOnScreen(diameter: number, width: number, height: number): (number, number, { number })
	local fov, pitch, radius = 70, math.rad(-15), diameter / 2
	local hold = radius + BallConfig.HoldGap
	local zoom = math.max(
		12.5,
		CameraFit.minimumZoom(
			diameter,
			hold,
			fov,
			width / height,
			diameter * BallConfig.CameraFitClearanceShare,
			BallConfig.CameraFocusHeightMin,
			BallConfig.CameraFocusHeightMax,
			BallConfig.CameraMinZoomPitchMinDegrees,
			BallConfig.CameraMinZoomPitchMaxDegrees,
			BallConfig.CameraMinZoomStepDegrees
		)
	)
	local focus = (BallConfig.CameraFocusHeightMin + BallConfig.CameraFocusHeightMax) / 2
	-- The ball lies at x = hold; the camera looks along +x and down.
	local dx, dy = -zoom * math.cos(pitch) - hold, focus - zoom * math.sin(pitch) - radius
	local distance = math.sqrt(dx * dx + dy * dy)
	local focal = height / 2 / math.tan(math.rad(fov / 2))
	return focal * radius / math.sqrt(distance ^ 2 - radius ^ 2), focal / distance, { dx / distance, dy / distance, 0 }
end

-- Share of the visible ball under 24 tokens, edges counted, drawn pixel by pixel.
local function covered(diameter: number, width: number, height: number): (number, number)
	local radius, stud, view = ballOnScreen(diameter, width, height)
	local token = FindView.inBallToken(Look.InBall, FindView.inBallSize(Visual, diameter), diameter)
	local up = { -view[1] * view[2], 1 - view[2] ^ 2, 0 }
	local length = math.sqrt(up[1] ^ 2 + up[2] ^ 2)
	local spots = {}
	for index = 1, Visual.MaxInBall do
		local d = FindView.inBallDirection(index, Visual.MaxInBall)
		if d.x * view[1] + d.y * view[2] > 0 then
			table.insert(spots, {
				x = d.z * token.distance * stud,
				y = (d.x * up[1] + d.y * up[2]) / length * token.distance * stud,
			})
		end
	end
	local all, hidden = 0, 0
	for x = -radius, radius, 0.5 do
		for y = -radius, radius, 0.5 do
			if x * x + y * y <= radius * radius then
				all += 1
				for _, spot in spots do
					if (x - spot.x) ^ 2 + (y - spot.y) ^ 2 <= (token.size * stud / 2) ^ 2 then
						hidden += 1
						break
					end
				end
			end
		end
	end
	return hidden / all, radius * 2
end

return T.suite("Find markers (#197, ADR 0026)", function(test)
	test("8.5: over every find in the world the plate shows the rarity's colour and its stars or the crown", function()
		for _, withoutKit in { false, true } do
			local s = start(844, 390, true, withoutKit)
			for slot, id in IDS do
				local gui = s.spawn(slot, id)
				local rarity = Finds.Items[id].Rarity
				local tier = RarityConfig.Tiers[rarity]
				local plate, face = find(gui, "Plate"), find(gui, "Face")
				sameColour(rgbOf(plate.BackgroundColor3), tier.Color, `{id}: the line round the face`)
				sameColour(rgbOf(plate:FindFirstChildOfClass("UIStroke").Color), Ui.Colours.Outline, "dark edge")
				sameColour(rgbOf(face.BackgroundColor3), Ui.Colours.Surface)
				if tier.Stars > 0 then
					T.equal(face.Text, string.rep("★", tier.Stars), `{id}: stars`)
					sameColour(rgbOf(face.TextColor3), tier.Color, `{id}: readable rarity colour`)
					T.equal(face.Font.Name, Ui.Fonts.Bold, "theme font")
					T.equal(face.AutoLocalize, false, "a symbol is not translated")
					T.isTrue(contrast(tier.Color, Ui.Colours.Surface) >= 4.5, `{id}: contrast`)
				else
					T.equal(find(face, "Crown"):GetAttribute("Icon"), "Crown", "never as text of ours")
				end
				local isModel = not withoutKit and Visual.Templates[id] ~= nil
				T.equal(gui.Parent:GetAttribute(names.ClientVisual), if isModel then "Model" else "Placeholder")
				T.equal(find(gui, "Token") == nil, isModel, `{id}: a token only without a model`)
				if not isModel then
					sameColour(rgbOf(find(gui, "Disc").BackgroundColor3), tier.FillColor, `{id}: the full hue`)
				end
				T.equal(gui:GetAttribute("FindId"), id)
				T.equal(gui:GetAttribute("Slot"), slot)
				T.equal(gui.Active, false, "takes no clicks")
				T.equal(gui.AlwaysOnTop, false, "hills hide finds")
			end
		end
	end)

	test("snow: every outermost surface is the dark edge", function()
		T.isTrue(contrast(Ui.Colours.Outline, Ui.Colours.Snow) >= 4.5)
		local s = start(844, 390, true)
		sameColour(rgbOf(find(s.spawn(1, "PineCone"), "Token").BackgroundColor3), Ui.Colours.Outline)
		s.ball(8)
		s.send("Collect", 1, "PineCone")
	end)

	test("the plate keeps its pixels from near to the last stud, and its stars are 12 px or more", function()
		local screens: { any } = { { 1366, 768, false }, { 1920, 1080, false }, { 2560, 1440, false } }
		-- Touch screens as the safe area leaves them; only the short side changes the plate.
		for height = 302, 800, 6 do
			table.insert(screens, { math.clamp(math.round(height * 2.1), 667, 1366), height, true })
		end
		for _, size in screens do
			local s = start(size[1], size[2], size[3])
			for slot, id in IDS do
				local gui = s.spawn(slot, id)
				local first: number? = nil
				for _, stud in { 60, 8, 1.4 } do
					local canvas = draw(s.h, gui, stud)
					local x, y, w, height = s.h.rect(find(canvas, "Plate"))
					first = first or w
					T.equal(w, first, `{id}: the same width at every distance`)
					T.isTrue(x >= 2 and y >= 2, `{id}: the edge is inside the billboard`)
					local token = find(canvas, "Token")
					if token then
						local tx, ty, tw, th = s.h.rect(token)
						T.near(tw, Visual.SizeStuds * stud + Look.Token.Pixels, 1e-3, `{id}: the token's studs`)
						T.near(th, tw, 1e-3, "round")
						T.isTrue(y + height + 2 <= ty, `{id}: the plate is clear of the token`)
						T.near(x + w / 2, tx + tw / 2, 1e-3, "one above the other")
					else
						T.equal(y + height + 2, canvas.AbsoluteSize.Y, "ends at the model's top")
					end
					local face = find(canvas, "Face")
					if face.ClassName == "TextLabel" then
						T.isTrue(face.TextSize >= CAPTION_FLOOR, `{id} at {size[1]} x {size[2]}: {face.TextSize} px`)
						local drawn = TextMetrics.width(face.Font.Name, face.Text, face.TextSize)
						local _, _, inner = s.h.rect(face)
						T.isTrue(drawn + 2 <= inner, `{id}: {drawn} px of stars in {inner}`)
					end
				end
			end
		end
	end)

	test("the plates follow a new screen size", function()
		local s = start(667, 302, true)
		local gui = s.spawn(1, "GoldenCowbell")
		local before = gui.Size
		local scaleGui = s.playerGui:FindFirstChild("FindMarkerScale")
		scaleGui.AbsoluteSize = roblox.Vector2.new(1920, 1080)
		s.h.fire(scaleGui, "prop:AbsoluteSize")
		T.isTrue(gui.Size.X.Offset > before.X.Offset)
		T.equal(s.spawn(2, "GoldenCowbell").Size, gui.Size, "new markers use the new scale")
	end)

	test("plate and model share one distance, and the plate stands on the model's top", function()
		local s = start(844, 390, true)
		local gui = s.spawn(1, "RockCrystal")
		T.equal(gui.MaxDistance, Visual.MaxDistance)
		T.near(gui.Parent.WorldPosition.Y, Visual.SizeStuds + Visual.MarkerGap, 1e-3)
		T.equal(gui.SizeOffset.Y, 0.5, "its lower edge is the anchor")
		T.equal(#s.models():GetChildren(), 1)
		s.camera.CFrame = roblox.CFrame.new(0, 0, Visual.MaxDistance + 5)
		s.h.advance(Visual.CullInterval)
		T.equal(#s.models():GetChildren(), 0, "the model is culled as before")
		s.camera.CFrame = roblox.CFrame.new(0, 0, Visual.MaxDistance - 5)
		s.h.advance(Visual.CullInterval)
		T.equal(#s.models():GetChildren(), 1)
		s.send("Remove", 1)
		T.equal(#s.models():GetChildren(), 0)
		T.equal(#s.terrain:GetChildren(), 0)
	end)

	test("in the ball: models without a plate, tokens without a rarity colour", function()
		local s = start(844, 390, true)
		local ball = s.ball(8)
		for _, id in IDS do
			s.send("Collect", nil, id)
		end
		T.equal(#s.models():GetChildren(), 5, "Jan's models stay in the ball")
		local guis = 0
		for index, id in IDS do
			local attachment = ball:FindFirstChild(`FindInBall_{index}`)
			T.equal(attachment:GetAttribute("FindId"), id)
			local gui = attachment:FindFirstChildOfClass("BillboardGui")
			T.equal(gui == nil, Visual.Templates[id] ~= nil, `{id}: a billboard only without a model`)
			if gui then
				guis += 1
				T.equal(find(gui, "Plate"), nil)
				sameColour(rgbOf(find(gui, "Disc").BackgroundColor3), Ui.Colours.Secondary, "neutral")
			end
		end
		T.equal(guis, 1)
		s.send("ClearBall")
		T.equal(#ball:GetChildren(), 0, "sold")
		T.equal(#s.models():GetChildren(), 0)
		T.equal(s.attributes[names.ClientInBall], 0)
	end)

	test("in the ball: a token grows with the ball and stays a round share of it", function()
		local s = start(844, 390, true)
		local smallest = ZonesConfig.OpticsBase * ZonesConfig.OpticsStartFraction
		local ball = s.ball(smallest)
		s.send("Collect", nil, "PineCone")
		local attachment = ball:FindFirstChild("FindInBall_1")
		for _, diameter in { smallest, 4, 12.46, ZonesConfig.VisualCap } do
			ball.Size = roblox.Vector3.one * diameter
			s.h.fire(ball, "prop:Size")
			local size = attachment.FindBillboard.Size
			T.equal(size.X.Scale, size.Y.Scale)
			T.isTrue(size.X.Scale <= Look.InBall.MaxShare * diameter + 1e-4, `{diameter}: {size.X.Scale} studs`)
			local out = attachment.Position.Magnitude - diameter / 2
			T.isTrue(out > 0 and out < BallConfig.HoldGap, `{diameter}: {out} studs out, short of the character`)
		end
	end)

	test("in the ball: 24 tokens with their edges leave two thirds of the snow, at the game's camera", function()
		for _, screen in { { 667, 302 }, { 844, 390 }, { 1366, 800 }, { 1920, 1080 } } do
			for _, diameter in
				{ ZonesConfig.OpticsBase * ZonesConfig.OpticsStartFraction, 4, 12.46, ZonesConfig.VisualCap }
			do
				local share, pixels = covered(diameter, screen[1], screen[2])
				T.isTrue(share <= 1 / 3, `{diameter} studs, {pixels} px on {screen[1]} x {screen[2]}: {share}`)
			end
		end
		-- Nothing in a token is a fixed number of pixels, so this holds at every size.
		local s = start(667, 302, true)
		local ball = s.ball(4)
		s.send("Collect", nil, "PineCone")
		for _, item in ball:GetDescendants() do
			T.isTrue(item.ClassName ~= "UIStroke", "no pixel edge")
			if item:IsA("GuiObject") then
				T.equal(item.Size.X.Offset + item.Size.Y.Offset, 0, item.Name)
			end
		end
	end)

	-- If one of these grows, the numbers in ADR 0026 grow with it.
	test("worst case: one billboard per find in the world, and the instances with the models", function()
		local points = WorldRules.Worlds.world1.Counts.FindPoint.Max * ZonesConfig.ZonesPerWorld
		-- Every find the same: without a model, with stars, with the crown.
		for id, expected in { PineCone = 1896, Edelweiss = 1296, YetiFootprint = 1776 } do
			local s = start(844, 390, true)
			local ball = s.ball(8)
			for slot = 1, points do
				s.spawn(slot, id)
			end
			for _ = 1, Visual.MaxInBall + 5 do
				s.send("Collect", nil, id)
			end
			T.equal(count(s.terrain, "BillboardGui"), points)
			T.equal(count(ball, "BillboardGui"), if id == "PineCone" then Visual.MaxInBall else 0)
			T.equal(s.attributes[names.ClientInBall], Visual.MaxInBall)
			local models = if s.models() then count(s.models()) else 0
			T.equal(count(s.terrain) + count(ball) + models, expected, id)
			T.equal(#s.h.tweens(), 0, "nothing moves by itself")
		end
	end)
end)
