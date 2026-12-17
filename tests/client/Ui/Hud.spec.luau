--!strict
-- Places and text sizes of the Simulator HUD (ADR 0020 "Simulator HUD"): real text sizes over a
-- sweep of phones and short desktop windows, its share of the screen and the room kept for later.

local T = require("../../TestKit")
local Layout = require("../../../src/client/Ui/Layout")
local ScreenHarness = require("./ScreenHarness")
local HudSetup = require("./HudSetup")
local TextMetrics = require("./TextMetrics")
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any
local Zones = require("../../../src/shared/Config/Zones") :: any

type Rect = Layout.Rect
type Size = HudSetup.Size

local PHONE = HudSetup.PHONE
local SMALL = HudSetup.SMALL
local SMALLEST = HudSetup.SMALLEST
local SWEEP = HudSetup.SWEEP
local SCREENS = HudSetup.SCREENS
local PORTRAIT = HudSetup.PORTRAIT
local ATTRIBUTES = HudSetup.ATTRIBUTES
local name = HudSetup.name
local start = HudSetup.start
local drawn = HudSetup.drawn
local longer = HudSetup.longer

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

	test("+X has at least 18 px wherever it shows, up to the widest amount", function()
		local shown = 0
		for _, s in SWEEP do
			for count = 0, #Ui.LeftButtons do
				local hud = Layout.hud(s, Ui, count)
				if hud.gain then
					shown += 1
					for _, text in { "+3.4K", "+999.9K", "+222.2M", "+999.9Qa", "+222.2Qa", "+999.9Sx" } do
						local most = Layout.px(Ui.TextSize.KeyValue, hud.scale)
						local size = TextMetrics.fit("FredokaOne", text, most, hud.gain.width, hud.gain.height)
						T.isTrue(size >= 18, `{name(s)} with {count}: "{text}" {size} px`)
					end
				end
			end
		end
		T.isTrue(shown > 0)
		-- The phones of the reviews, with today's three buttons, in the running HUD.
		for _, size in { { 667, 317 }, { 740, 302 }, { 812, 317 }, { 844, 332 } } do
			local s = { width = size[1], height = size[2], touch = true }
			T.isTrue(Layout.hud(s, Ui, 3).gain ~= nil, name(s))
			local screens = ScreenHarness.start("simulator", s, ATTRIBUTES)
			local gui = screens.gui("SimulatorHud")
			screens.set("Coins", ATTRIBUTES.Coins + 999900)
			screens.h.layout(gui)
			T.equal(gui.Coins.Gain.Text, "+999.9K")
			T.equal(gui.Coins.Gain.Visible, true)
			T.isTrue(drawn(screens, gui.Coins.Gain) >= 18, `{name(s)}: {drawn(screens, gui.Coins.Gain)} px`)
		end
	end)

	test("the HUD's own texts keep their floors over the whole sweep", function()
		for _, s in SWEEP do
			local hud = Layout.hud(s, Ui, #Ui.LeftButtons)
			local inner = Layout.ballPanel(hud.ballSize.width, hud.scale, Ui, hud.ballCovered)
			local function check(font: string, text: string, base: number, width: number, height: number, floor: number)
				local size = TextMetrics.fit(font, text, Layout.px(base, hud.scale), width, height)
				T.isTrue(size >= floor, `{name(s)} "{text}": {size} px, at least {floor}`)
			end
			check("FredokaOne", "99.9 m", Ui.TextSize.Value, inner.value.width, inner.value.height, 18)
			check(
				"BuilderSansBold",
				Ui.Text.BallSizeMax,
				Ui.TextSize.Hint,
				inner.caption.width,
				inner.caption.height,
				14
			)
			check("BuilderSansBold", "99.9 m", Ui.TextSize.Caption, inner.goal.width, inner.goal.height, 12)
			local padding = 2 * Layout.px(Ui.Hud.BallPanel.PaddingX, hud.scale)
			for _, zone in Zones.Names do
				check("BuilderSansBold", zone, Ui.TextSize.Hint, hud.zoneName.width - padding, hud.zoneName.height, 14)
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
end)
