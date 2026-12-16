--!strict
-- Screen sizes and helpers shared by Hud.spec and HudBehaviour.spec (#196).

local ScreenHarness = require("./ScreenHarness")
local TextMetrics = require("./TextMetrics")

export type Size = { width: number, height: number, touch: boolean }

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

return table.freeze({
	PHONE = PHONE,
	SMALL = SMALL,
	SMALLEST = SMALLEST,
	DESKTOP = DESKTOP,
	SWEEP = SWEEP,
	SCREENS = SCREENS,
	PORTRAIT = PORTRAIT,
	ATTRIBUTES = ATTRIBUTES,
	name = name,
	start = start,
	drawn = drawn,
	longer = longer,
})
