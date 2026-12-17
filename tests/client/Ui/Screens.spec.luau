--!strict
-- The screens built before #196, run with the new components and colours: they start, open and
-- close through MenuController, keep their touch sizes and leave no Roblox default look behind.

local T = require("../../TestKit")
local ScreenHarness = require("./ScreenHarness")
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

type Size = { width: number, height: number, touch: boolean }

local SMALL: Size = { width = 667, height = 317, touch = true }
local SIZES: { Size } = {
	SMALL,
	{ width = 844, height = 390, touch = true },
	{ width = 1180, height = 820, touch = true },
	{ width = 1920, height = 1080, touch = false },
}

local LOADED = {
	DataLoadStatus = "Loaded",
	Coins = 1234567,
	SnowCoins = 25,
	ZonesUnlocked = "1,2,3",
	PetInventory = "a1:SnowHare:1;a2:RedFox:0;a3:SnowyOwl:0",
	PetSlots = 3,
	PetInventorySize = 50,
	PetMultiplier = 1.1,
}

-- window id -> its ScreenGui and root
local WINDOWS = {
	Upgrades = { "SimulatorHud", "UpgradesWindow" },
	Pets = { "PetsHud", "PetsWindow" },
	ZoneTeleport = { "ZoneHud", "ZoneTeleportWindow" },
	ZoneUnlock = { "ZoneHud", "ZoneUnlockWindow" },
}

local function root(screens: any, id: string): any
	local gui = screens.gui(WINDOWS[id][1])
	return assert(gui:FindFirstChild(WINDOWS[id][2]))
end

local function buttonsBelow(item: any): { any }
	local found = {}
	for _, child in item:GetDescendants() do
		if child:IsA("GuiButton") then
			table.insert(found, child)
		end
	end
	return found
end

return T.suite("Ui Screens with the component set", function(test)
	test("every window opens and closes with its animation", function()
		for _, size in SIZES do
			local screens = ScreenHarness.start("simulator", size, LOADED)
			for id in WINDOWS do
				local window = root(screens, id)
				local x, y, w, h = screens.h.rect(window)
				T.equal(window.Visible, false, `{id} starts closed`)
				screens.menu.open(id)
				T.equal(window.Visible, true, `{id} is open`)
				T.equal(window.Interactable, true, `{id} takes input at once`)
				screens.h.finishTweens()
				T.equal(window.OpenScale.Scale, 1, `{id} scale at rest`)
				screens.h.fire(window.Close, "Activated")
				T.equal(screens.menu.isOpen(id), false, `{id} closes with X`)
				T.equal(window.Visible, true, `{id} is still closing`)
				T.equal(window.Interactable, false, `{id} takes no press while closing`)
				screens.h.finishTweens()
				T.equal(window.Visible, false, `{id} is gone`)
				local x2, y2, w2, h2 = screens.h.rect(window)
				T.isTrue(x == x2 and y == y2 and w == w2 and h == h2, `{id} is back in its place`)
			end
			T.equal(screens.bound.MenuCloseTop, nil, "B is free again")
		end
	end)

	test("opening again while it closes keeps the window open", function()
		local screens = ScreenHarness.start("simulator", SMALL, LOADED)
		local window = root(screens, "Pets")
		screens.menu.open("Pets")
		screens.menu.close("Pets")
		screens.menu.open("Pets")
		T.equal(window.Visible, true)
		T.equal(window.Interactable, true)
		screens.h.finishTweens()
		T.equal(window.Visible, true)
		T.equal(window.OpenScale.Scale, 1)
	end)

	test("a resize in mid-animation leaves the window at its new place", function()
		local screens = ScreenHarness.start("simulator", SMALL, LOADED)
		local gui = screens.gui("PetsHud")
		local window = root(screens, "Pets")
		screens.menu.open("Pets")
		screens.h.fire(gui, "prop:AbsoluteSize")
		local position = window.Position
		screens.h.finishTweens()
		T.equal(window.Position, position)
		T.equal(window.OpenScale.Scale, 1)
	end)

	test("every button keeps the 44 px floor and the width of its window", function()
		for _, size in SIZES do
			local screens = ScreenHarness.start("simulator", size, LOADED)
			for id in WINDOWS do
				screens.menu.open(id)
				screens.h.finishTweens()
				local window = root(screens, id)
				local wx, _, ww = screens.h.rect(window)
				local buttons = buttonsBelow(window)
				T.isTrue(#buttons >= 1, `{id} has buttons`)
				for _, button in buttons do
					local x, _, w, h = screens.h.rect(button)
					local label = `{size.width}x{size.height} {id} {button.Name}: {w}x{h}`
					T.isTrue(w >= Ui.MinTouchTarget and h >= Ui.MinTouchTarget, label)
					T.isTrue(x >= wx and x + w <= wx + ww + 0.01, `{label} leaves the window`)
				end
				screens.menu.close(id)
				screens.h.finishTweens()
			end
			for _, button in buttonsBelow(screens.gui("SimulatorHud")) do
				if button.Visible and button.Parent.Name == "SimulatorHud" then
					local _, _, w, h = screens.h.rect(button)
					T.isTrue(w >= Ui.MinTouchTarget and h >= Ui.MinTouchTarget, `{button.Name}: {w}x{h}`)
				end
			end
		end
	end)

	test("an open window lies on the screen, snow included", function()
		for _, size in SIZES do
			local screens = ScreenHarness.start("simulator", size, LOADED)
			for id in WINDOWS do
				local window = root(screens, id)
				for _, name in { "SnowCap", "Header", "Close", "Title", "Content" } do
					local x, y, w, h = screens.h.rect(window:FindFirstChild(name))
					local inside = x >= 0 and y >= 0 and x + w <= size.width and y + h <= size.height
					T.isTrue(inside, `{size.width}x{size.height} {id}.{name}: {x},{y} {w}x{h}`)
				end
			end
		end
	end)

	test("no text or button keeps a Roblox default look", function()
		for _, place in { "simulator", "lobby" } do
			local screens = ScreenHarness.start(place :: any, SMALL, LOADED)
			local names = if place == "lobby" then { "LobbyHud" } else { "SimulatorHud", "PetsHud", "ZoneHud" }
			for _, name in names do
				for _, item in screens.gui(name):GetDescendants() do
					if item:IsA("TextLabel") or item:IsA("TextButton") then
						local path = item:GetFullName()
						local font = item.Font
						T.isTrue(font ~= screens.h.Enum.Font.Legacy and font ~= screens.h.Enum.Font.SourceSans, path)
						T.isTrue(item.Text ~= "Label" and item.Text ~= "Button", path)
					end
				end
			end
		end
	end)

	test("values come from the server's attributes, – before they are loaded", function()
		local screens = ScreenHarness.start("simulator", SMALL, { DataLoadStatus = "Loading" })
		local coins = screens.gui("SimulatorHud").Coins.Value
		T.equal(coins.Text, Ui.Text.Missing)
		screens.set("DataLoadStatus", "Loaded")
		screens.set("Coins", 1500)
		T.equal(coins.Text, "1.5K")
	end)

	test("window times are the configured ones", function()
		local screens = ScreenHarness.start("simulator", SMALL, LOADED)
		screens.menu.open("Pets")
		T.equal(screens.h.tweens()[1].Info.Time, UiTheme.Motion.WindowOpen)
		screens.menu.close("Pets")
		T.equal(screens.h.tweens()[1].Info.Time, UiTheme.Motion.WindowClose)
	end)
end)
