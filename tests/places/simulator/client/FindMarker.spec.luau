--!strict
-- The find markers (#197, concept 7.7, 8.5): the real FindController on the headless harness, fed
-- like the server does. Every rarity shows its fill colour and its stars or crown, readable in
-- real pixels at every distance, stands off from snow, and a pickup builds one marker only.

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
local FindView = require("../../../../src/places/simulator/client/FindController/FindView")

local Visual = Finds.Visual
local names = Finds.DiagnosticAttributes
local USER = 7
local CAPTION_FLOOR = 12

local IDS: { string } = {}
for id in Finds.Items do
	table.insert(IDS, id)
end
table.sort(IDS)

-- A signal that can be fired, as the harness has none for services.
local function signal(): any
	local callbacks: { any } = {}
	return {
		Connect = function(_self: any, callback: any)
			table.insert(callbacks, callback)
			return { Disconnect = function() end }
		end,
		fire = function(...: any)
			for _, callback in callbacks do
				callback(...)
			end
		end,
	}
end

local function start(width: number, height: number, touch: boolean)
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
	local terrain = roblox.Instance.new("Terrain")
	local balls: { any } = {}
	local added, removed = signal(), signal()
	local folder = {
		ChildAdded = added,
		ChildRemoved = removed,
		GetChildren = function()
			return balls
		end,
	}
	h.services.Workspace = {
		Terrain = terrain,
		WaitForChild = function()
			return folder
		end,
	}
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
		playerGui = playerGui,
		attributes = attributes,
		send = update.fire,
		spawn = function(slot: number, findId: string): any
			update.fire("Spawn", slot, findId, roblox.Vector3.new(slot, 0, 0))
			return terrain:FindFirstChild(`Find_{slot}`).FindBillboard
		end,
		ball = function(diameter: number): any
			local ball = roblox.Instance.new("Part")
			ball.Size = roblox.Vector3.one * diameter
			ball.Parent = roblox.Instance.new("Folder")
			ball:SetAttribute(BallConfig.OwnerAttribute, USER)
			balls = { ball }
			added.fire(ball)
			return ball
		end,
		removeBall = function(ball: any)
			balls = {}
			removed.fire(ball)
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

local function starSize(label: any): number
	local size = label.AbsoluteSize
	local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
	return (TextMetrics.fit(label.Font.Name, label.Text, constraint.MaxTextSize, size.X, size.Y))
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

-- Colour and stars or crown, the same rule in the world and in the ball.
local function checkRarity(root: any, findId: string)
	local rarity = Finds.Items[findId].Rarity
	local tier = RarityConfig.Tiers[rarity]
	local stars, crown, disc = find(root, "Stars"), find(root, "Crown"), find(root, "Disc")
	if tier.Stars > 0 then
		T.equal(stars.Text, string.rep("★", tier.Stars), `{findId}: stars`)
		sameColour(rgbOf(stars.TextColor3), tier.Color, `{findId}: readable rarity colour`)
		T.equal(stars.Font.Name, Ui.Fonts.Bold, "theme font")
		T.equal(stars.AutoLocalize, false, "a symbol is not translated")
		T.equal(crown, nil)
		sameColour(rgbOf(disc.BackgroundColor3), tier.FillColor, `{findId}: fill colour`)
		T.isTrue(contrast(tier.Color, Ui.Colours.Surface) >= 4.5, `{findId}: contrast`)
	else
		T.equal(stars, nil, "the crown is never text of ours")
		T.equal(crown:GetAttribute("Icon"), "Crown")
		T.equal(#disc:FindFirstChildOfClass("UIGradient").Color.Keypoints, #PetUi.EggReveal.Rainbow, "rainbow")
	end
end

return T.suite("Find markers (#197)", function(test)
	test("8.5: every rarity shows its colour and its stars or the crown, in the world and in the ball", function()
		local s = start(844, 390, true)
		local ball = s.ball(8)
		for index, id in IDS do
			local gui = s.spawn(index, id)
			checkRarity(gui, id)
			T.equal(gui:GetAttribute("FindId"), id)
			T.equal(gui:GetAttribute("Slot"), index)
			s.send("Collect", index, id)
			T.equal(s.terrain:FindFirstChild(`Find_{index}`), nil)
			checkRarity(ball:FindFirstChild(`FindInBall_{index}`).FindBillboard, id)
		end
	end)

	test("colour and stars are one billboard, so neither is seen further than the other", function()
		local s = start(844, 390, true)
		local ball = s.ball(8)
		for index, id in IDS do
			local gui = s.spawn(index, id)
			T.equal(gui.MaxDistance, Visual.MaxDistance)
			T.equal(gui.AlwaysOnTop, false, "hills hide finds")
			T.equal(gui.Active, false, "takes no clicks")
			T.equal(count(s.terrain:FindFirstChild(`Find_{index}`), "BillboardGui"), 1)
			s.send("Collect", index, id)
		end
		T.equal(count(ball, "BillboardGui"), #IDS)
		T.equal(count(s.terrain), 0)
	end)

	test("the badge keeps its pixels from near to the last stud, and its stars reach 12 px on every screen", function()
		local screens: { any } = { { 1366, 768, false }, { 1920, 1080, false }, { 2560, 1440, false } }
		-- Touch screens as the safe area leaves them; only the short side changes the badge.
		for height = 302, 800, 6 do
			table.insert(screens, { math.clamp(math.round(height * 2.1), 667, 1366), height, true })
		end
		for _, size in screens do
			local s = start(size[1], size[2], size[3])
			for index, id in IDS do
				local gui = s.spawn(index, id)
				local first: number? = nil
				for _, stud in { 60, 8, 3, 1.4 } do
					local canvas = draw(s.h, gui, stud)
					local x, y, w, height = s.h.rect(find(canvas, "Edge"))
					first = first or w
					T.equal(w, first, `{id}: the same width at every distance`)
					local tx, ty, tw, th = s.h.rect(find(canvas, "Token"))
					T.near(tw, Visual.SizeStuds * stud + PetUi.FindMarker.TokenPixels, 1e-3, `{id}: the token's studs`)
					T.near(th, tw, 1e-3, "round")
					T.isTrue(y + height <= ty - 2, `{id}: the badge is clear of the token's edge`)
					T.near(x + w / 2, tx + tw / 2, 1e-3, "one above the other")
					local stars = find(canvas, "Stars")
					if stars then
						local px = starSize(stars)
						T.isTrue(px >= CAPTION_FLOOR, `{id} at {size[1]} x {size[2]}: stars {px} px`)
						local drawn = TextMetrics.width(stars.Font.Name, stars.Text, px)
						local _, _, inner = s.h.rect(find(canvas, "Badge"))
						T.isTrue(drawn + 4 <= inner, `{id}: {drawn} px of stars in {inner}`)
					end
				end
			end
		end
	end)

	test("the badges follow a new screen size", function()
		local s = start(667, 302, true)
		local gui = s.spawn(1, "GoldenCowbell")
		local before = gui.Size
		local scaleGui = s.playerGui:FindFirstChild("FindMarkerScale")
		scaleGui.AbsoluteSize = roblox.Vector2.new(1920, 1080)
		s.h.fire(scaleGui, "prop:AbsoluteSize")
		T.isTrue(gui.Size.X.Offset > before.X.Offset)
		T.equal(gui.Size.X.Scale, before.X.Scale, "the token stays in studs")
		T.equal(s.spawn(2, "GoldenCowbell").Size, gui.Size, "new markers use the new scale")
	end)

	test("a marker stands off from snow: dark edges outside the white and the coloured line", function()
		T.isTrue(contrast(Ui.Colours.Outline, Ui.Colours.Snow) >= 3)
		local s = start(844, 390, true)
		s.ball(8)
		local world = s.spawn(1, "PineCone")
		s.send("Collect", nil, "PineCone")
		for _, item in world:GetDescendants() do
			if item.ClassName == "Frame" and item.BackgroundTransparency < 1 then
				T.isTrue(rgbOf(item.BackgroundColor3)[1] ~= 163, `{item.Name} has no default grey`)
			end
		end
		sameColour(rgbOf(find(world, "Edge").BackgroundColor3), Ui.Colours.Outline)
		local ring = find(world, "Token")
		sameColour(rgbOf(ring.BackgroundColor3), Ui.Colours.Snow)
		sameColour(rgbOf(ring:FindFirstChildOfClass("UIStroke").Color), Ui.Colours.Outline)
	end)

	test("24 finds leave the ball visible, from the smallest ball to the largest", function()
		local smallest = ZonesConfig.OpticsBase * ZonesConfig.OpticsStartFraction
		for _, diameter in { smallest, ZonesConfig.OpticsBase, 12.46, ZonesConfig.VisualCap } do
			local size = FindView.inBallSize(Visual, diameter)
			T.isTrue(size / diameter <= 0.19, `{diameter} studs: {size / diameter}`)
			-- The tokens of the half you see, against the ball's disc.
			local share = Visual.MaxInBall / 2 * (size * PetUi.FindMarker.InBall.Token / diameter) ^ 2
			T.isTrue(share <= 0.5, `{diameter} studs: {share} of the ball covered`)
		end
		T.isTrue(Visual.InBallMaxStuds * Visual.InBallLift < BallConfig.HoldGap, "in front of the character")
	end)

	test("finds in the ball resize with it, and the token stays on the surface", function()
		local s = start(844, 390, true)
		local ball = s.ball(8)
		s.send("Collect", nil, "GoldenCowbell")
		local attachment = ball:FindFirstChild("FindInBall_1")
		local gui = attachment.FindBillboard
		local before = gui.Size.X.Scale
		T.near(attachment.Position.Magnitude, 4, 1e-4)
		ball.Size = roblox.Vector3.one * 10
		s.h.fire(ball, "prop:Size")
		T.near(gui.Size.X.Scale / before, 10 / 8, 1e-5)
		T.near(attachment.Position.Magnitude, 5, 1e-4)
		-- The token's centre is SizeOffset away from the middle of the billboard.
		local canvas = draw(s.h, gui, 20)
		local _, y, _, height = s.h.rect(find(canvas, "Token"))
		T.near(y + height / 2, (0.5 + gui.SizeOffset.Y) * canvas.AbsoluteSize.Y, 0.01)
	end)

	test("a pickup adds one marker and leaves the others; past the limit it adds none", function()
		local s = start(844, 390, true)
		local ball = s.ball(8)
		s.send("Collect", nil, "PineCone")
		ball:FindFirstChild("FindInBall_1"):SetAttribute("Kept", true)
		for _ = 2, Visual.MaxInBall + 5 do
			s.send("Collect", nil, "Edelweiss")
		end
		T.equal(ball:FindFirstChild("FindInBall_1"):GetAttribute("Kept"), true, "not built again")
		T.equal(#ball:GetChildren(), Visual.MaxInBall)
		T.equal(s.attributes[names.ClientInBall], Visual.MaxInBall)
		s.removeBall(ball)
		T.equal(s.attributes[names.ClientInBall], 0)
		local nextBall = s.ball(6)
		T.equal(#nextBall:GetChildren(), Visual.MaxInBall, "a new ball part gets them all again")
		s.send("ClearBall")
		T.equal(#nextBall:GetChildren(), 0, "sold")
		T.equal(s.attributes[names.ClientInBall], 0)
	end)

	test("worst case: one billboard per find, and at most 16 instances for a starred find", function()
		local points = WorldRules.Worlds.world1.Counts.FindPoint.Max * ZonesConfig.ZonesPerWorld
		local s = start(844, 390, true)
		local ball = s.ball(8)
		for slot = 1, points do
			s.spawn(slot, "PineCone")
		end
		for _ = 1, Visual.MaxInBall do
			s.send("Collect", nil, "PineCone")
		end
		T.equal(count(s.terrain, "BillboardGui"), points)
		T.equal(count(ball, "BillboardGui"), Visual.MaxInBall)
		local world, inBall = count(s.terrain) / points, count(ball) / Visual.MaxInBall
		T.isTrue(world <= 16 and inBall <= 16, `{world} and {inBall}`)
		T.equal(#s.h.tweens(), 0, "nothing moves by itself")
	end)
end)
