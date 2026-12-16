--!strict
-- The Simulator HUD of #196 (ADR 0020 "Simulator HUD"): real text sizes over a sweep of phones and
-- short desktop windows, its share of the screen, the room kept for later features, tooltips, badges,
-- "+X" and the load hint beside a window.

local T = require("../../TestKit")
local Layout = require("../../../src/client/Ui/Layout")
local ScreenHarness = require("./ScreenHarness")
local TextMetrics = require("./TextMetrics")
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any
local Zones = require("../../../src/shared/Config/Zones") :: any

type Rect = Layout.Rect
type Size = { width: number, height: number, touch: boolean }

local PHONE: Size = { width = 844, height = 390, touch = true }
local SMALL: Size = { width = 667, height = 317, touch = true }
local SMALLEST: Size = { width = 568, height = 262, touch = true }
local DESKTOP: Size = { width = 1920, height = 1080, touch = false }

-- Real phones and everything between them, and windows a PC player can make.
local SWEEP: { Size } = { SMALLEST, { width = 568, height = 320, touch = true } }
for _, s in { { 640, 302 }, { 640, 360 }, { 720, 302 }, { 667, 375 } } do
	table.insert(SWEEP, { width = s[1], height = s[2], touch = true })
end
for width = 667, 1366, 33 do
	for height = 302, math.min(800, math.floor(width * 0.75)), 31 do
		table.insert(SWEEP, { width = width, height = height, touch = true })
	end
end
for _, s in { { 800, 600 }, { 1280, 540 }, { 1280, 570 }, { 1280, 720 }, { 1366, 768 }, { 1920, 1080 }, { 2560, 1440 } } do
	table.insert(SWEEP, { width = s[1], height = s[2], touch = false })
end
-- A few of them for the tests that start the whole HUD.
local SCREENS: { Size } = {
	SMALLEST,
	SMALL,
	{ width = 740, height = 360, touch = true },
	PHONE,
	{ width = 932, height = 430, touch = true },
	{ width = 1366, height = 800, touch = true },
	{ width = 800, height = 600, touch = false },
	{ width = 1280, height = 570, touch = false },
	DESKTOP,
}
local PORTRAIT: { Size } = {
	{ width = 375, height = 609, touch = true },
	{ width = 390, height = 788, touch = true },
	{ width = 509, height = 848, touch = false },
}

local ATTRIBUTES = {
	DataLoadStatus = "Loaded",
	Coins = 1234,
	ZonesUnlocked = "1,2,3",
	PetInventory = "",
	BallSizeMetres = 1.8,
	BallZone = 3,
}

local function name(s: Size): string
	return `{s.width}x{s.height}`
end

local function start(size: Size, changes: { [string]: any }?): (any, any)
	local attributes: { [string]: any } = table.clone(ATTRIBUTES)
	for key, value in changes or {} :: { [string]: any } do
		attributes[key] = value
	end
	local screens = ScreenHarness.start("simulator", size, attributes)
	-- The Lobby button comes from the travel feature, which the harness does not start.
	screens.menu.registerButton({ id = "Lobby", activate = function() end })
	local gui = screens.gui("SimulatorHud")
	screens.h.layout(gui)
	return screens, gui
end

-- The size Roblox would draw a fitted label in: its box, its font's real widths and its limit.
local function drawn(screens: any, label: any, text: string?): number
	local _, _, width, height = screens.h.rect(label)
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
	local plain = string.gsub(text or label.Text, "<[^>]+>", "") -- without rich text tags
	return (TextMetrics.fit(label.Font.Name, plain, limit, width, height))
end

local function longer(text: string): string
	return text .. string.sub(" longer longer longer", 1, math.ceil(#text * 0.4))
end

local function parts(hud: Layout.HudLayout): { [string]: Rect }
	local result: { [string]: Rect } = {
		coins = hud.coins,
		ballSize = hud.ballSize,
		zoneName = hud.zoneName,
		hint = hud.hint,
	}
	if hud.gain then
		result.gain = hud.gain
	end
	if hud.reserved.rebirth then
		result.rebirth = hud.reserved.rebirth
	end
	for index, r in hud.menuButtons do
		result[`button{index}`] = r
	end
	for index, r in hud.reserved.events do
		result[`event{index}`] = r
	end
	return result
end

return T.suite("Ui Simulator HUD (#196)", function(test)
	test("no part, +X and reserved room included, meets another one or a clear zone", function()
		local all = table.clone(SWEEP)
		for _, s in PORTRAIT do
			table.insert(all, s)
		end
		for _, s in all do
			local zones = Layout.zones(s, Ui)
			for count = 0, #Ui.LeftButtons do
				local list = parts(Layout.hud(s, Ui, count))
				for a, r in list do
					local label = `{a} {name(s)} with {count}`
					local inside = r.x >= 0 and r.y >= 0 and r.x + r.width <= s.width and r.y + r.height <= s.height
					T.isTrue(inside, `{label} leaves the screen`)
					for index, zone in Layout.zoneList(zones) do
						T.isTrue(not Layout.overlaps(r, zone), `{label} in zone {index}`)
					end
					for b, other in list do
						if (a == "gain" and b == "hint") or (a == "hint" and b == "gain") then
							continue -- never at the same time: the hint means there is no balance
						end
						T.isTrue(a == b or not Layout.overlaps(r, other), `{label} meets {b}`)
					end
				end
			end
		end
	end)

	test("every phone in landscape keeps room for an event row and the Rebirth button", function()
		for _, s in SWEEP do
			local reserved = Layout.hud(s, Ui, #Ui.LeftButtons).reserved
			T.isTrue(#reserved.events >= 1, `{name(s)} event row`)
			T.isTrue(reserved.rebirth ~= nil, `{name(s)} Rebirth`)
		end
	end)

	test("the HUD covers at most 20 % of a phone, at most 6 buttons", function()
		T.isTrue(#Ui.LeftButtons <= 6)
		for _, s in SWEEP do
			local hud = Layout.hud(s, Ui, #Ui.LeftButtons)
			local area = 0
			for part, r in parts(hud) do
				if part ~= "hint" and part ~= "gain" and part ~= "rebirth" and not string.find(part, "event") then
					area += r.width * r.height
				end
			end
			local share = area / (s.width * s.height)
			T.isTrue(share <= 0.2, string.format("%s: %.1f %%", name(s), share * 100))
			T.isTrue(hud.button >= Ui.MinTouchTarget, name(s))
		end
	end)

	test("every text keeps its floor: values 18, texts 14, the goal 12 px", function()
		for _, s in SCREENS do
			-- The longest zone name, a late ball and the widest balance.
			local screens, gui = start(s, { BallSizeMetres = 11.9, BallZone = 10 })
			local panel = gui.BallSize
			for _, case in
				{
					{ gui.Coins.Value, 18 },
					{ panel.Value, 18 },
					{ panel.Caption, 14 },
					{ panel.ZoneProgress.Value, 12 },
				} :: { any }
			do
				local size = drawn(screens, case[1])
				T.isTrue(size >= case[2], `{name(s)} {case[1]:GetFullName()} "{case[1].Text}": {size} px`)
			end
			T.isTrue(drawn(screens, panel.Value, "999.9 m") >= 18, `{name(s)} 999.9 m`)
			T.isTrue(drawn(screens, gui.Coins.Value, "222.2Qa") >= 18, `{name(s)} 222.2Qa`)
			T.isTrue(drawn(screens, panel.Caption, Ui.Text.BallSizeMax) >= 14, `{name(s)} MAX!`)
			T.isTrue(drawn(screens, panel.Caption, longer(Ui.Text.BallSize)) >= 8, `{name(s)} caption +40 %`)
			for _, zone in Zones.Names do
				local size = drawn(screens, gui.ZoneName.Value, zone)
				T.isTrue(size >= 14, `{name(s)} {zone}: {size} px`)
				T.isTrue(drawn(screens, gui.ZoneName.Value, longer(zone)) >= 8, `{name(s)} {zone} +40 %`)
			end
		end
	end)

	test("the load hint: a panel with a warning sign, 14 px, also on the smallest phone", function()
		for _, s in SCREENS do
			local screens, gui = start(s, { DataLoadStatus = "Failed" })
			local hint = gui.LoadHint
			T.equal(hint.Visible, true)
			T.equal(hint.Line.IconSlot.Icon:GetAttribute("Icon"), "Warning")
			T.equal(hint.Line.Message.Text, Ui.Text.LoadFailed)
			T.isTrue(drawn(screens, hint.Line.Message) >= 14, `{name(s)}: {drawn(screens, hint.Line.Message)} px`)
			T.isTrue(drawn(screens, hint.Line.Message, longer(Ui.Text.LoadFailed)) >= 8, `{name(s)} +40 %`)
			T.equal(gui.Coins.Value.Text, Ui.Text.Missing)
			screens.set("DataLoadStatus", "Loaded")
			T.equal(hint.Visible, false)
		end
	end)

	test("the load hint goes while a window covers its place, and only then", function()
		for _, s in SCREENS do
			local screens, gui = start(s, { DataLoadStatus = "Failed" })
			local window = Layout.window(s, Ui).rect
			local meets = Layout.overlaps(Layout.hud(s, Ui, #screens.menu.visibleButtons()).hint, window)
			T.equal(meets, s.touch, `{name(s)}: touch windows are docked at the hint`)
			for _, id in { "Pets", "Upgrades" } do
				screens.menu.open(id)
				T.equal(gui.LoadHint.Visible, not meets, `{name(s)} {id} open`)
				screens.menu.close(id)
				T.equal(gui.LoadHint.Visible, true, `{name(s)} {id} closed`)
			end
		end
	end)

	test("pop-ups keep 14 px, values 18, on every phone and short window", function()
		local long = "Progress not loaded. Back to the Lobby…" -- as in PopupViews.spec
		local shape = require("../../../src/shared/Config/PopupUi").Shape :: any
		for _, s in SWEEP do
			for count = 0, #Ui.LeftButtons do
				local hud = Layout.hud(s, Ui, count)
				local avoid = { hud.coins, hud.ballSize, hud.zoneName, hud.hint }
				for _, r in hud.menuButtons do
					table.insert(avoid, r)
				end
				-- Beside a window, from 640 px up. On 568 x 262 the longest text has 12 px there.
				for _, open in if s.width >= 640 then { false, true } else { false } do
					local space = Layout.popup(s, Ui, avoid, open).rect
					local px = function(base: number): number
						return Layout.px(base, hud.scale)
					end
					local width = space.width
						- px(shape.PaddingLeft)
						- math.min(px(shape.IconSize), space.height)
						- px(shape.IconGap)
						- px(shape.PaddingRight)
					local height = space.height - 2 * px(shape.PaddingY)
					for _, case in { { long, 14 }, { "Need 999.9K more", 18 } } :: { any } do
						local size = TextMetrics.fit("FredokaOne", case[1], px(Ui.TextSize.Popup), width, height)
						T.isTrue(size >= case[2], `{name(s)} with {count} "{case[1]}": {size} px in {width}x{height}`)
					end
				end
			end
		end
	end)

	test("an open window, with its stroke and snow, never hides the size or the goal", function()
		local function edgeOf(s: Size, hud: Layout.HudLayout): number
			local cap = Layout.px(UiTheme.Window.CapOverhang, hud.scale)
			return Layout.window(s, Ui).rect.x - math.max(cap, UiTheme.Stroke.Strong)
		end
		for _, s in SWEEP do
			local hud = Layout.hud(s, Ui, #Ui.LeftButtons)
			local panel = hud.ballSize
			local inner = Layout.ballPanel(panel.width, hud.scale, Ui, hud.ballCovered)
			local window = Layout.window(s, Ui).rect
			local capTop = window.y + Layout.px(UiTheme.Window.CapTop, hud.scale)
			local goal = panel.x + inner.bar.x + inner.goal.x + inner.goal.width
			for part, right in { value = panel.x + inner.value.x + inner.value.width, goal = goal } do
				-- Docked windows stand beside the texts, centred ones below them.
				local clear = if s.touch
					then right <= edgeOf(s, hud)
					else panel.y + inner.bar.y + inner.bar.height <= capTop
				T.isTrue(clear, `{name(s)}: the window hides the {part}`)
			end
			-- "Size 1.8 m" still reads where the window pushes the value.
			local fitted = TextMetrics.fit("FredokaOne", "99.9 m", 99, inner.value.width, inner.value.height)
			T.isTrue(fitted >= 18, `{name(s)}: 99.9 m at {fitted} px`)
		end
		-- Against the real parts of every window the HUD can open.
		local shapes = table.clone(SCREENS)
		for _, size in { { 568, 424 }, { 628, 470 }, { 668, 500 }, { 1280, 540 } } do
			table.insert(shapes, { width = size[1], height = size[2], touch = size[1] < 1280 })
		end
		for _, s in shapes do
			local screens, gui = start(s)
			for _, case in
				{
					{ "Upgrades", "SimulatorHud", "UpgradesWindow" },
					{ "Pets", "PetsHud", "PetsWindow" },
					{ "ZoneTeleport", "ZoneHud", "ZoneTeleportWindow" },
					{ "ZoneUnlock", "ZoneHud", "ZoneUnlockWindow" },
				}
			do
				screens.menu.open(case[1])
				local windowGui = screens.gui(case[2])
				screens.h.layout(windowGui)
				screens.h.finishTweens()
				local window = windowGui:FindFirstChild(case[3])
				T.equal(window.Visible, true, `{case[1]} is open`)
				local thickness = window:FindFirstChildOfClass("UIStroke").Thickness
				for part, stroke in { [window] = thickness, [window.SnowCap] = 0 } do
					local x, y, width, height = screens.h.rect(part)
					for _, item in { gui.BallSize.Value, gui.BallSize.ZoneProgress.Value } do
						local ix, iy, iw, ih = screens.h.rect(item)
						local beside = ix >= x + width + stroke or ix + iw <= x - stroke
						local below = iy >= y + height + stroke or iy + ih <= y - stroke
						T.isTrue(beside or below, `{name(s)} {case[1]}: {part.Name} hides {item.Name}`)
					end
				end
				screens.menu.close(case[1])
			end
		end
	end)

	test("finds, banners and chest amounts stay readable beside the HUD and a window", function()
		local short: { Size } = { SMALLEST, SMALL, PHONE }
		for _, s in { { 640, 302 }, { 720, 302 }, { 640, 360 }, { 667, 375 } } do
			table.insert(short, { width = s[1], height = s[2], touch = true })
		end
		for _, s in { { 800, 600 }, { 1280, 570 }, { 1280, 540 } } do
			table.insert(short, { width = s[1], height = s[2], touch = false })
		end
		for _, s in short do
			for _, open in { false, true } do
				local screens, gui = start(s)
				local popups = screens.h.load("Client/Controllers/PopupController")
				if open then
					screens.menu.open("Pets")
				end
				local function check(item: any, floor: number)
					local size = drawn(screens, item)
					local label = `{name(s)} window={open} {item.Name} "{item.Text}"`
					T.isTrue(size >= floor, `{label}: {size} px, at least {floor}`)
				end
				for _, key in { "FindRockCrystal", "FindGoldenCowbell", "FindYetiFootprint" } do
					popups.show(key)
					screens.h.layout(gui)
					screens.h.finishTweens()
					local body = gui.Popup.Body
					if body.Symbol.Visible then
						check(body.Symbol, 12)
					end
					check(body.Rarity, 14)
					check(body.Text, 14)
					screens.h.advance(3)
					screens.h.finishTweens()
				end
				popups.show("GroupChestOpened", { 999900, 25 })
				screens.h.layout(gui)
				screens.h.finishTweens()
				-- Two lines in the 36 px of the smallest phone are 14 px, under the 18 px for values.
				check(gui.Popup.Body.Text, if s ~= SMALLEST then 18 elseif open then 12 else 14)
			end
		end
	end)

	test("the size with its bar and goal, MAX! and the placeholders", function()
		local screens, gui = start(PHONE)
		local panel = gui.BallSize
		T.equal(panel.Value.Text, "1.8 m")
		T.equal(panel.ZoneProgress.Value.Text, "3.1 m")
		T.near(panel.ZoneProgress.Fill.Size.X.Scale, 1.8 / 3.125, 1e-6)
		T.equal(gui.ZoneName.Value.Text, "Alpine Hut")
		T.equal(panel.Caption.Text, Ui.Text.BallSize)
		screens.set("BallIsMax", true)
		T.equal(panel.Caption.Text, Ui.Text.BallSizeMax)
		screens.set("BallZone", nil)
		T.equal(panel.ZoneProgress.Value.Text, Ui.Text.ProgressPlaceholder)
		T.equal(gui.ZoneName.Value.Text, Ui.Text.ZoneNamePlaceholder)
		T.equal(panel.Caption.AutoLocalize and gui.ZoneName.Value.AutoLocalize, true, "words translate")
		T.equal(panel.Value.AutoLocalize or panel.ZoneProgress.Value.AutoLocalize, false, "numbers do not")
	end)

	test("menu buttons are icons with their name and key in the tooltip", function()
		local screens, gui = start(DESKTOP)
		local move = { UserInputType = screens.h.Enum.UserInputType.MouseMovement }
		for id, keys in { Upgrades = "U", Pets = "P", ZoneTeleport = "T", Lobby = "L" } do
			local button = gui:FindFirstChild(`{id}Button`)
			T.equal(button.Visible, true, id)
			T.equal(button.Text, "", `{id} has no text`)
			T.equal(button.IconSlot.Icon:GetAttribute("Icon"), id)
			screens.h.fire(button, "InputBegan", move)
			T.equal(gui.Tooltip.Label.Text, Ui.Text[id])
			T.equal(gui.Tooltip.Key.Text, keys)
			screens.h.fire(button, "InputEnded", move)
			T.equal(gui:FindFirstChild("Tooltip"), nil, `{id} tooltip is gone`)
		end
	end)

	test("the tooltip's key follows the device", function()
		local label = start(PHONE).h.load("Client/Ui/KeyLabel")
		T.equal(label.text("KeyboardMouse", Ui.Keybinds.Pets), "P")
		T.equal(label.text("Gamepad", Ui.Keybinds.Pets), UiTheme.DPadKeys.Left)
		T.equal(label.text("Gamepad", Ui.Keybinds.Upgrades), UiTheme.DPadKeys.Right)
		T.equal(label.text("Gamepad", Ui.Keybinds.Lobby), nil, "no D-pad direction")
		T.equal(label.text("Touch", Ui.Keybinds.Pets), nil)
	end)

	test("the button of the open window is marked, from any way to open it", function()
		local screens, gui = start(PHONE)
		T.equal(gui.PetsButton:GetAttribute("State"), "Normal")
		screens.menu.open("Pets")
		T.equal(gui.PetsButton:GetAttribute("State"), "Selected")
		T.equal(gui.UpgradesButton:GetAttribute("State"), "Normal")
		screens.h.fire(gui.PetsButton, "Activated")
		T.equal(screens.menu.isOpen("Pets"), false, "a press closes it again")
		T.equal(gui.PetsButton:GetAttribute("State"), "Normal")
	end)

	test("a badge shows until the player opens the content", function()
		local screens, gui = start(PHONE)
		T.equal(gui.PetsButton.Badge.Visible, false)
		screens.menu.setBadge("Pets", 3)
		screens.menu.setBadge("Lobby", true)
		T.equal(gui.PetsButton.Badge.Visible, true)
		T.equal(gui.PetsButton.Badge.Count.Text, "3")
		T.equal(gui.LobbyButton.Badge.Visible, true)
		screens.menu.open("Upgrades")
		T.equal(gui.PetsButton.Badge.Visible, true, "another window keeps it")
		screens.menu.open("Pets")
		T.equal(gui.PetsButton.Badge.Visible, false)
		screens.h.fire(gui.LobbyButton, "Activated")
		T.equal(gui.LobbyButton.Badge.Visible, false)
		T.throws(function()
			screens.menu.setBadge("Shop", 1)
		end, "unknown button")
	end)

	test("+X shows beside Coins where there is room, but not again after a flying amount", function()
		local screens, gui = start(PHONE)
		local gain = gui.Coins.Gain
		screens.set("Coins", 4634)
		T.equal(gain.Visible, true)
		T.equal(gain.Text, "+3.4K")
		T.isTrue(drawn(screens, gain) >= 14, "+X is readable")
		screens.h.finishTweens()
		T.equal(gui.Coins.Value.Text, "4.6K")
		screens.h.advance(UiTheme.Motion.GainShow)
		T.equal(gain.Visible, false)

		local tiny, tinyGui = start(SMALLEST)
		tiny.set("Coins", 9999)
		T.equal(tinyGui.Coins.Gain.Visible, false, "the Lobby button stands there")
	end)
end)
