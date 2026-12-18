--!strict
-- The Lobby HUD of #196 (ADR 0020 "Lobby HUD"): both balances with icon, count-up and "+X", the load
-- hint, and the room kept for Shop, Trade and Settings, over a sweep of phones and windows.

local T = require("../../TestKit")
local Layout = require("../../../src/client/Ui/Layout")
local ScreenHarness = require("./ScreenHarness")
local TextMetrics = require("./TextMetrics")
local Economy = require("../../../src/shared/Config/Economy") :: any
local Shape = require("../../../src/shared/Config/PopupUi").Shape :: any
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

type Rect = Layout.Rect
type Size = { width: number, height: number, touch: boolean }

local SMALLEST: Size = { width = 568, height = 262, touch = true }
local PHONE: Size = { width = 844, height = 390, touch = true }
local DESKTOP: Size = { width = 1920, height = 1080, touch = false }
-- Started as a whole HUD.
local SCREENS: { Size } = {
	SMALLEST,
	{ width = 640, height = 302, touch = true },
	{ width = 667, height = 317, touch = true },
	PHONE,
	{ width = 1366, height = 800, touch = true },
	{ width = 1280, height = 570, touch = false },
	DESKTOP,
}
-- Layout only: these, upright phones and every phone in between.
local SWEEP: { Size } = table.clone(SCREENS)
for _, s in { { 568, 320 }, { 604, 310 }, { 610, 310 }, { 616, 310 }, { 375, 609 }, { 390, 788 } } do
	table.insert(SWEEP, { width = s[1], height = s[2], touch = true })
end
for width = 640, 1366, 22 do
	for height = 302, math.min(800, math.floor(width * 0.75)), 11 do
		table.insert(SWEEP, { width = width, height = height, touch = true })
	end
end

local LOADED = { DataLoadStatus = "Loaded", Coins = 1234, SnowCoins = 45 }

local function name(s: Size): string
	return `{s.width}x{s.height}`
end

local function start(size: Size, changes: { [string]: any }?): (any, any)
	local attributes: { [string]: any } = table.clone(LOADED) :: any
	for key, value in changes or {} :: { [string]: any } do
		attributes[key] = value
	end
	local screens = ScreenHarness.start("lobby", size, attributes)
	return screens, screens.gui("LobbyHud")
end

-- The size Roblox would draw a fitted label in: its box, its font's real widths and its limit.
local function drawn(screens: any, label: any, text: string?): number
	local _, _, width, height = screens.h.rect(label)
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
	local plain = string.gsub(text or label.Text, "<[^>]+>", "") -- without rich text tags
	return (TextMetrics.fit(label.Font.Name, plain, limit, width, height))
end

local function apart(a: { number }, b: { number }): boolean
	return a[1] + a[3] <= b[1] or b[1] + b[3] <= a[1] or a[2] + a[4] <= b[2] or b[2] + b[4] <= a[2]
end

local function avoided(hud: Layout.LobbyLayout, withButtons: boolean): { Rect }
	local list = table.clone(hud.taken)
	table.insert(list, hud.hint)
	for _, r in if withButtons then hud.reserved.menuButtons else {} do
		table.insert(list, r)
	end
	return list
end

return T.suite("Ui Lobby HUD (#196)", function(test)
	test("no part, +X and the three reserved places included, meets another one or a clear zone", function()
		for _, s in SWEEP do
			local hud = Layout.lobbyHud(s, Ui)
			local parts: { [string]: Rect } = { coins = hud.coins, snowCoins = hud.snowCoins, hint = hud.hint }
			for key, r in { coinsGain = hud.coinsGain, snowCoinsGain = hud.snowCoinsGain } :: { [string]: any } do
				parts[key] = r
			end
			T.equal(#hud.reserved.menuButtons, 3, "Shop, Trade, Settings")
			for index, r in hud.reserved.menuButtons do
				parts[`button{index}`] = r
				T.isTrue(r.width >= Ui.MinTouchTarget and r.height >= Ui.MinTouchTarget, `{name(s)} button {index}`)
			end
			for a, r in parts do
				local label = `{a} {name(s)}`
				local inside = r.x >= 0 and r.y >= 0 and r.x + r.width <= s.width and r.y + r.height <= s.height
				T.isTrue(inside, `{label} leaves the screen`)
				for index, zone in Layout.zoneList(Layout.zones(s, Ui)) do
					T.isTrue(not Layout.overlaps(r, zone), `{label} in zone {index}`)
				end
				for b, other in parts do
					-- A hint means there is no balance, so there is no "+X" either.
					local never = (a == "hint" and string.find(b, "Gain")) or (b == "hint" and string.find(a, "Gain"))
					T.isTrue(a == b or never ~= nil or not Layout.overlaps(r, other), `{label} meets {b}`)
				end
			end
		end
	end)

	test("Coins stands where the Simulator has it, Snow Coins under it or beside it", function()
		for _, s in SWEEP do
			local hud, simulator = Layout.lobbyHud(s, Ui), Layout.hud(s, Ui, 1)
			for _, side in { "x", "y", "width", "height" } do
				T.equal((hud.coins :: any)[side], (simulator.coins :: any)[side], `{name(s)} {side}`)
			end
		end
		local phone, smallest = Layout.lobbyHud(PHONE, Ui), Layout.lobbyHud(SMALLEST, Ui)
		T.equal(phone.snowCoins.x, phone.coins.x)
		T.equal(smallest.snowCoins.y, smallest.coins.y, "no third row above the joystick")
	end)

	test("the HUD covers at most 20 % of a phone, the buttons to come included", function()
		for _, s in SWEEP do
			local hud = Layout.lobbyHud(s, Ui)
			local area = hud.coins.width * hud.coins.height + hud.snowCoins.width * hud.snowCoins.height
			for _, r in hud.reserved.menuButtons do
				area += r.width * r.height
			end
			local share = area / (s.width * s.height)
			T.isTrue(share <= 0.2, string.format("%s: %.1f %%", name(s), share * 100))
		end
	end)

	test("both balances have their own icon and 18 px, up to the widest number", function()
		for _, s in SCREENS do
			local screens, gui = start(s)
			for _, id in { "Coins", "SnowCoins" } do
				local panel = gui:FindFirstChild(id)
				T.equal(panel.IconSlot.Icon:GetAttribute("Icon"), id)
				T.isTrue(drawn(screens, panel.Value) >= 18, `{name(s)} {id} "{panel.Value.Text}"`)
				T.isTrue(drawn(screens, panel.Value, "222.2Qa") >= 18, `{name(s)} {id} 222.2Qa`)
				T.equal(panel.Value.AutoLocalize, false, "a number is no text to translate")
			end
		end
	end)

	test("each balance counts up with its own +X", function()
		local screens, gui = start(PHONE)
		T.equal(gui.Coins.Value.Text, "1.2K")
		T.equal(gui.SnowCoins.Value.Text, "45")
		screens.set("SnowCoins", 145)
		T.equal(gui.SnowCoins.Gain.Visible, true)
		T.equal(gui.SnowCoins.Gain.Text, "+100")
		T.equal(gui.Coins.Gain.Visible, false, "Coins did not change")
		screens.set("Coins", 4634)
		T.equal(gui.Coins.Gain.Text, "+3.4K")
		for _, id in { "Coins", "SnowCoins" } do
			T.isTrue(drawn(screens, gui:FindFirstChild(id).Gain) >= 18, `{id} +X is readable`)
		end
		screens.h.finishTweens()
		T.equal(gui.SnowCoins.Value.Text, "145")
		T.equal(gui.Coins.Value.Text, "4.6K")
		screens.h.advance(UiTheme.Motion.GainShow)
		T.equal(gui.Coins.Gain.Visible or gui.SnowCoins.Gain.Visible, false)
		screens.set("Coins", 634)
		T.equal(gui.Coins.Gain.Visible, false, "spending shows no +X")

		local tiny, tinyGui = start(SMALLEST)
		tiny.set("Coins", 9999)
		T.equal(tinyGui.Coins.Gain.Visible, false, "Snow Coins stands there")
		tiny.set("SnowCoins", 99)
		T.equal(tinyGui.SnowCoins.Gain.Visible, true)
	end)

	test("the widest +X has 18 px wherever one shows", function()
		for _, s in SWEEP do
			local hud = Layout.lobbyHud(s, Ui)
			for _, r in { hud.coinsGain or false, hud.snowCoinsGain or false } :: { any } do
				if r then
					local limit = Layout.px(Ui.TextSize.KeyValue, hud.scale)
					local size = TextMetrics.fit("FredokaOne", "+222.2Qa", limit, r.width, r.height)
					T.isTrue(size >= 18, `{name(s)}: {size} px in {r.width}`)
				end
			end
		end
	end)

	test("– until loaded and after a failure, never 0 or an old value, and no +X at the first one", function()
		local screens, gui = start(PHONE, { DataLoadStatus = "Loading", Coins = 0, SnowCoins = 0 })
		T.equal(gui.Coins.Value.Text, Ui.Text.Missing)
		T.equal(gui.SnowCoins.Value.Text, Ui.Text.Missing)
		T.equal(gui.LoadHint.Visible, false, "loading is normal")
		screens.set("Coins", 500)
		screens.set("DataLoadStatus", "Loaded")
		T.equal(gui.Coins.Value.Text, "500")
		T.equal(gui.SnowCoins.Value.Text, "0")
		T.equal(gui.Coins.Gain.Visible, false)
		screens.set("DataLoadStatus", "Failed")
		T.equal(gui.Coins.Value.Text, Ui.Text.Missing)
		T.equal(gui.SnowCoins.Value.Text, Ui.Text.Missing)
		T.equal(gui.LoadHint.Visible, true)
	end)

	test("the load hint: a panel with a warning sign, 14 px, also on the smallest phone", function()
		for _, s in SCREENS do
			local screens, gui = start(s, { DataLoadStatus = "Failed" })
			local line = gui.LoadHint.Line
			T.equal(line.IconSlot.Icon:GetAttribute("Icon"), "Warning")
			T.equal(line.Message.Text, Ui.Text.LoadFailed)
			T.isTrue(drawn(screens, line.Message) >= 14, `{name(s)}: {drawn(screens, line.Message)} px`)
			local longer = Ui.Text.LoadFailed .. string.sub(" longer longer longer", 1, #Ui.Text.LoadFailed * 0.4)
			T.isTrue(drawn(screens, line.Message, longer) >= 8, `{name(s)} +40 %`)
		end
	end)

	test("nothing takes a click: there is no button until a feature works", function()
		local _, gui = start(PHONE, { DataLoadStatus = "Failed" })
		for _, item in gui:GetDescendants() do
			T.isTrue(not item:IsA("GuiButton"), item:GetFullName())
			T.isTrue(not (item:IsA("GuiObject") and item.Active), item:GetFullName())
		end
	end)

	test("messages keep 14 px, also once the three buttons stand there", function()
		-- The longest pop-up of the game, as in PopupViews.spec. It does not show in the Lobby: with the
		-- buttons it would have 12 px on 640 x 302, so there the longest one of the Lobby counts.
		local longest, lobby = "Progress not loaded. Back to the Lobby…", "Teleport failed. Trying again…"
		for _, s in SWEEP do
			if s.width < 568 then
				continue -- upright phones: not a supported way to hold it
			end
			local hud = Layout.lobbyHud(s, Ui)
			for _, withButtons in { false, true } do
				local space = Layout.popup(s, Ui, avoided(hud, withButtons)).rect
				local px = function(base: number): number
					return Layout.px(base, hud.scale)
				end
				local width = space.width
					- px(Shape.PaddingLeft)
					- math.min(px(Shape.IconSize), space.height)
					- px(Shape.IconGap)
					- px(Shape.PaddingRight)
				local height = space.height - 2 * px(Shape.PaddingY)
				local text = if withButtons then lobby else longest
				local size = TextMetrics.fit("FredokaOne", text, px(Ui.TextSize.Popup), width, height)
				T.isTrue(size >= 14, `{name(s)} buttons={withButtons}: {size} px in {width}x{height}`)
			end
		end
	end)

	test("the chest: its pop-up is readable and covers no balance and no +X, at every size", function()
		-- Each size as a phone or tablet. From a usual height on every fifth one also as a window on a
		-- computer, where only the touch zones differ.
		local sizes: { Size } = {
			{ width = 592, height = 360, touch = true },
			{ width = 592, height = 360, touch = false },
			{ width = 800, height = 600, touch = true },
			{ width = 800, height = 600, touch = false },
		}
		for index, s in SWEEP do
			if s.width >= 568 then
				table.insert(sizes, s)
				if s.height >= 320 and index % 5 == 0 then
					table.insert(sizes, { width = s.width, height = s.height, touch = false })
				end
			end
		end
		local coins, snowCoins = Economy.GroupChestCoins, Economy.GroupChestSnowCoins
		local values = { Coins = LOADED.Coins + coins, SnowCoins = LOADED.SnowCoins + snowCoins }
		for _, touch in { true, false } do
			local screens, gui = start({ width = PHONE.width, height = PHONE.height, touch = touch })
			screens.set("Coins", values.Coins)
			screens.set("SnowCoins", values.SnowCoins)
			screens.h.load("Client/Controllers/PopupController").show("GroupChestOpened", { coins, snowCoins })
			screens.h.finishTweens()
			for _, s in sizes do
				if s.touch ~= touch then
					continue
				end
				screens.h.resize(gui, s.width, s.height)
				local label = `{name(s)} touch={touch}`
				local size = drawn(screens, gui.Popup.Body.Text)
				T.isTrue(size >= 18, `{label} chest: {size} px`)
				local popup = { screens.h.rect(gui.Popup) }
				for _, id in { "Coins", "SnowCoins" } do
					local panel = gui:FindFirstChild(id)
					T.isTrue(apart(popup, { screens.h.rect(panel) }), `{label} covers {id}`)
					local gain = panel.Gain
					if gain.Visible then
						local x, y, _, h = screens.h.rect(gain)
						local width = TextMetrics.width(gain.Font.Name, gain.Text, drawn(screens, gain))
						T.isTrue(apart(popup, { x, y, width, h }), `{label} covers {gain.Text}`)
					end
				end
			end
		end
	end)

	test("a balance that goes takes its +X along, so nothing stands under the hint", function()
		local screens, gui = start({ width = 667, height = 375, touch = true })
		screens.set("SnowCoins", 145)
		T.equal(gui.SnowCoins.Gain.Visible, true)
		screens.set("DataLoadStatus", "Failed")
		T.equal(gui.SnowCoins.Gain.Visible, false)
		T.equal(gui.LoadHint.Visible, true)
	end)

	test("what else shows over the Lobby can read the places to keep free", function()
		for _, s in SWEEP do
			local hud = Layout.lobbyHud(s, Ui)
			local expected = 2 + (if hud.coinsGain then 1 else 0) + (if hud.snowCoinsGain then 1 else 0)
			T.equal(#hud.taken, expected, name(s))
			for _, r in { hud.coins, hud.snowCoins, hud.coinsGain or hud.coins, hud.snowCoinsGain or hud.coins } do
				T.isTrue(table.find(hud.taken, r) ~= nil, name(s))
			end
		end
	end)
end)
