--!strict
-- The onboarding hints on the real HUDs (#198, ADR 0025): every device's symbol shows, reads well,
-- lets input through and goes away at the end of its hint and for a window.

local T = require("../../TestKit")
local HudSetup = require("./HudSetup")
local TutorialSetup = require("./TutorialSetup")
local Layout = require("../../../src/client/Ui/Layout")
local Ui = require("../../../src/shared/Config/Ui") :: any
local Tutorial = require("../../../src/shared/Config/Tutorial") :: any

local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

local roblox = require("@lune/roblox") :: any
local PHONE, SMALLEST, DESKTOP = HudSetup.PHONE, HudSetup.SMALLEST, HudSetup.DESKTOP
local EDGES = { SMALLEST, HudSetup.SMALL, PHONE, HudSetup.PORTRAIT[2], DESKTOP }
local KEYS, PAD, TOUCH = "Keyboard", "Gamepad1", "Touch"

local function start(place: any, size: any, active: string): TutorialSetup.Setup
	local attributes: { [string]: any } = table.clone(HudSetup.ATTRIBUTES)
	attributes.TutorialActive = active
	return TutorialSetup.start(place, size, attributes)
end

-- One Simulator per size with both hints, for the tests that only change the device.
local running: { [any]: TutorialSetup.Setup } = {}
local function shared(size: any, input: string): TutorialSetup.Setup
	local s = running[size] or start("simulator", size, "ZoneMove,UpgradesButton")
	running[size] = s
	s.device(input)
	s.settle()
	return s
end

local function hints(s: TutorialSetup.Setup): any
	return s.gui("TutorialHints")
end

local function rectOf(s: TutorialSetup.Setup, item: any): any
	local x, y, width, height = s.h.rect(item)
	return { x = x, y = y, width = width, height = height }
end

local function count(s: TutorialSetup.Setup): number
	s.settle()
	return #hints(s):GetChildren()
end

-- Endless animations still running on a part of the hint layer.
local function endless(s: TutorialSetup.Setup): number
	local found = 0
	for _, tween in s.h.tweens() do
		if tween.Info.RepeatCount < 0 and tween.Instance:IsDescendantOf(hints(s)) then
			found += 1
		end
	end
	return found
end

local function near(a: any, b: any): boolean
	return math.abs(a.R - b[1] / 255) < 0.01 and math.abs(a.G - b[2] / 255) < 0.01 and math.abs(a.B - b[3] / 255) < 0.01
end

local function luminance(r: number, g: number, b: number): number
	local function channel(c: number): number
		return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
end

-- Of `text` (Color3) on the config colour `on`, darkened by `shade`.
local function contrast(text: any, on: { number }, shade: number): number
	local a = luminance(text.R, text.G, text.B)
	local b = luminance(on[1] / 255 * shade, on[2] / 255 * shade, on[3] / 255 * shade)
	return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

return T.suite("Tutorial hints (ADR 0025)", function(test)
	test("how to move: the symbol of each device, redrawn on a switch, gone at the end", function()
		for _, place in { "lobby", "simulator" } do
			local id = if place == "lobby" then "LobbyMove" else "ZoneMove"
			local s = start(place, PHONE, id)
			for _, case in { { TOUCH, "Joystick" }, { KEYS, "Keys" }, { PAD, "Stick" }, { TOUCH, "Joystick" } } do
				s.device(case[1])
				T.equal(count(s), 1, `{place} {case[1]}`)
				T.equal(hints(s):FindFirstChild("Controls"):GetAttribute("Glyph"), case[2])
			end
			s.set("TutorialActive", "")
			T.equal(count(s), 0, `{place}: nothing stays`)
			T.equal(hints(s):GetAttribute("TutorialGlyph"), "")
		end
	end)

	test("the Upgrades hint: ring and symbol of each device, gone at the end", function()
		local s = start("simulator", PHONE, "UpgradesButton")
		for _, case in { { TOUCH, "Tap" }, { KEYS, "Key" }, { PAD, "DPad" } } do
			s.device(case[1])
			T.equal(count(s), 2, case[1])
			T.equal(hints(s):FindFirstChild("MenuKey"):GetAttribute("Glyph"), case[2])
		end
		s.set("TutorialActive", "")
		T.equal(count(s), 0)
		T.equal(hints(s):GetAttribute("TutorialMenuGlyph"), "")
		T.equal(#s.sent, 0, "nothing was reported")
	end)

	test("a window hides the hints and they come back; opening Upgrades is reported once", function()
		local s = start("simulator", PHONE, "ZoneMove,UpgradesButton")
		T.equal(count(s), 3)
		s.menu.open("Pets")
		T.equal(count(s), 0, "room for the window")
		T.equal(#s.sent, 0)
		s.menu.close("Pets")
		T.equal(count(s), 3)
		s.menu.open("Upgrades")
		T.equal(table.concat(s.sent, ","), "UpgradesButton")
		T.equal(count(s), 0)
		s.set("TutorialActive", "ZoneMove")
		s.menu.close("Upgrades")
		T.equal(count(s), 1)
		s.menu.open("Upgrades")
		T.equal(#s.sent, 1, "only while the hint shows")

		local swap = start("simulator", PHONE, "UpgradesButton")
		swap.menu.open("Pets")
		swap.menu.open("Upgrades")
		T.equal(table.concat(swap.sent, ","), "UpgradesButton", "also from another window")
	end)

	test("no loop keeps running once the hints are gone", function()
		local s = start("simulator", PHONE, "ZoneMove,UpgradesButton")
		T.isTrue(endless(s) > 0)
		s.set("TutorialActive", "")
		s.settle()
		T.equal(endless(s), 0)
	end)

	test("real parts at the edge sizes: on the button, off every other part, pop-ups stay away", function()
		for _, size in EDGES do
			for _, input in if size.touch then { TOUCH, KEYS, PAD } else { KEYS, PAD } do
				local s = shared(size, input)
				local hud = s.gui("SimulatorHud")
				local at = `{HudSetup.name(size)} {input}`
				local point, key = hints(s):FindFirstChild("PointAt"), hints(s):FindFirstChild("MenuKey")
				local target = rectOf(s, hud:FindFirstChild("UpgradesButton"))
				local ring = rectOf(s, point)
				T.near(ring.x, target.x, 0.6, at)
				T.near(ring.y, target.y, 0.6, at)
				T.near(ring.width, target.width, 0.6, at)
				local parts = { key = rectOf(s, key) }
				local arrow = point:FindFirstChild("Arrow")
				if arrow then
					parts.arrow = rectOf(s, arrow)
				end
				for name, r in parts :: { [string]: any } do
					T.isTrue(r.x >= 0 and r.y >= 0, `{at}: {name} on the screen`)
					for _, id in Ui.LeftButtons do
						local other = hud:FindFirstChild(`{id}Button`)
						T.isTrue(other and other.Visible, `{id} is there`)
						if id ~= "Upgrades" then
							T.equal(Layout.overlaps(r, rectOf(s, other)), false, `{at}: {name} over {id}`)
						end
					end
				end
				local message = s.popup.message({ kind = "Failed", text = "Teleport failed. You stay here." })
				s.settle()
				local popup = rectOf(s, hud:FindFirstChild("Popup"))
				for name, r in parts :: { [string]: any } do
					T.equal(Layout.overlaps(r, popup), false, `{at}: pop-up over {name}`)
				end
				message.close()
			end
		end
	end)

	test("a new menu button beside Upgrades takes the arrow away", function()
		local s = start("simulator", DESKTOP, "UpgradesButton")
		s.settle()
		T.isTrue(hints(s):FindFirstChild("Arrow", true), "free beside it")
		local phone = start("simulator", PHONE, "UpgradesButton")
		phone.settle()
		T.equal(hints(phone):FindFirstChild("Arrow", true), nil, "Teleport stands there")
	end)

	test("every part is inert, has the theme's font and colours, and letters of 14 px", function()
		local dark = Ui.Colours[Tutorial.Display.EdgeColour]
		for _, size in EDGES do
			for _, input in { TOUCH, KEYS, PAD } do
				local s = shared(size, input)
				local edges, letters = 0, 0
				for _, item in hints(s):GetDescendants() do
					local at = `{HudSetup.name(size)} {input} {item.Name}`
					if item:IsA("GuiObject") then
						T.equal(item.Active, false, at)
						T.equal(item.Selectable, false, at)
						T.equal(item.Interactable, false, at)
						T.isTrue(
							item.BackgroundTransparency == 1 or not near(item.BackgroundColor3, { 163, 162, 165 }),
							at
						)
						if item.BackgroundTransparency == 0 and near(item.BackgroundColor3, dark) then
							edges += 1
						end
					elseif item:IsA("UIStroke") and near(item.Color, dark) then
						edges += 1
					end
					if item:IsA("TextLabel") and item.Text ~= "" and item.Name ~= "Glyph" then
						letters += 1
						T.equal(item.Font.Name, Ui.Fonts.Display, at)
						local text = item.TextColor3
						local on = if near(text, Ui.Colours.TextDark) then Ui.Colours.Max else Ui.Colours.Surface
						T.isTrue(near(text, Ui.Colours.TextDark) or near(text, Ui.Colours.Text), at)
						-- On a cap also where its gradient is darkest behind the letter.
						for _, shade in { 1, UiTheme.Gradient.ButtonBottom } do
							local ratio = contrast(text, on, shade)
							T.isTrue(ratio >= 4.5, `{at}: contrast {ratio}`)
						end
						T.equal(item.AutoLocalize, false, `{at}: a key name is a symbol`)
						T.isTrue(HudSetup.drawn(s, item) >= 14, `{at}: {HudSetup.drawn(s, item)}`)
					end
				end
				-- W A S D and U; the L of the stick; nothing to read on touch.
				T.equal(letters, if input == KEYS then 5 elseif input == PAD then 1 else 0, input)
				T.isTrue(edges >= 2, `{HudSetup.name(size)} {input}: dark edges {edges}`)
			end
		end
	end)

	test("D-pad: the whole arm of the direction is lit, with 3:1 to the dark at every moment", function()
		for _, size in EDGES do
			local s = shared(size, PAD)
			local at = HudSetup.name(size)
			local pad = hints(s):FindFirstChild("DPad", true)
			local lit = rectOf(s, pad:FindFirstChild("LitRight"))
			local across, down = rectOf(s, pad:FindFirstChild("Across")), rectOf(s, pad:FindFirstChild("Down"))
			T.near(lit.x, down.x + down.width, 1e-6, `{at}: from the middle`)
			T.near(lit.x + lit.width, across.x + across.width, 1e-6, `{at}: to the end of the arm`)
			T.near(lit.y, across.y, 1e-6, at)
			T.near(lit.height, across.height, 1e-6, `{at}: full width`)
			local face, edge = rectOf(s, pad:FindFirstChild("Face")), rectOf(s, pad:FindFirstChild("LitEdge"))
			T.isTrue(edge.x + edge.width < face.x + face.width, `{at}: the white cap goes round it`)

			T.equal(pad:FindFirstChild("LitRight").BackgroundTransparency, 0, at)
			for _, tween in s.h.tweens() do
				T.equal(tween.Instance:IsDescendantOf(pad), false, `{at}: nothing on the D-pad pulses`)
			end
			T.isTrue(contrast(pad:FindFirstChild("LitRight").BackgroundColor3, Ui.Colours.Outline, 1) >= 3, at)
		end
	end)

	test("a pulsing yellow part keeps 3:1 to its dark edge at its faintest", function()
		local faint = Tutorial.Display.PulseTransparency
		local yellow, dark = Ui.Colours.Max, Ui.Colours.Outline
		local mixed = {}
		for index = 1, 3 do
			mixed[index] = (yellow[index] * (1 - faint) + dark[index] * faint) / 255
		end
		local ratio = contrast({ R = mixed[1], G = mixed[2], B = mixed[3] }, dark, 1)
		T.isTrue(ratio >= 3, `{ratio}`)
	end)

	test("the knob with its edge stays inside the yellow ring at the top of its way", function()
		for _, size in EDGES do
			for _, input in { TOUCH, PAD } do
				local s = shared(size, input)
				local knob = hints(s):FindFirstChild("Knob", true)
				local goal: any = nil
				for _, tween in s.h.tweens() do
					if tween.Instance == knob then
						goal = tween.Goal.Position
					end
				end
				T.isTrue(goal and goal.Y.Offset < 0, "moves up")
				knob.Position = goal
				-- The ring's stroke lies outside the base.
				local base, top = rectOf(s, hints(s):FindFirstChild("Base", true)), rectOf(s, knob)
				local at = `{HudSetup.name(size)} {input}: {top.y - base.y}`
				T.isTrue(top.y - Tutorial.Display.Edge >= base.y, at)
				T.isTrue(top.y - Tutorial.Display.Edge <= base.y + 2, `{at}: up to the ring`)
			end
		end
	end)

	test("comes and goes in the standard's time, and a redraw does not move", function()
		local s = start("lobby", PHONE, "")
		s.set("TutorialActive", "LobbyMove")
		local root = hints(s):FindFirstChild("Controls")
		local scale = root:FindFirstChildOfClass("UIScale")
		T.isTrue(scale.Scale < 1, "grows in")
		for _, tween in s.h.tweens() do
			if tween.Instance == scale then
				T.isTrue(tween.Info.Time >= 0.15 and tween.Info.Time <= 0.25)
			end
		end
		s.device(KEYS)
		T.equal(hints(s):FindFirstChild("Controls"):FindFirstChildOfClass("UIScale").Scale, 1)
	end)

	test("the trail to a station follows only while its hint shows, and nothing stays in the world", function()
		local s = start("simulator", PHONE, "")
		s.set("TutorialTarget", roblox.Vector3.new(60, 0, 0))
		T.equal(#s.world:GetChildren(), 1, "only the ball")
		s.set("TutorialActive", "ZoneMove")
		local push = s.world:FindFirstChild("TutorialPushArrow")
		T.equal(push:GetAttribute("Chevrons"), Tutorial.Display.PushCount, "ahead of the ball")
		s.set("TutorialActive", "EggStation")
		T.equal(#s.world:GetChildren(), 3, "trail and beacon")
		s.h.advance(Tutorial.Display.WorldRefreshSeconds + 0.01)
		T.equal(s.world:FindFirstChild("TutorialPointer"):GetAttribute("Chevrons"), Tutorial.Display.TrailCount)
		s.set("TutorialActive", "")
		s.settle()
		s.h.advance(Tutorial.Display.WorldRefreshSeconds + 0.01)
		T.equal(#s.world:GetChildren(), 1)
	end)
end)
