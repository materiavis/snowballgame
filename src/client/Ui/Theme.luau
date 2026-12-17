--!strict
-- Config.Ui and Config.UiTheme as Roblox values (ADR 0008, ADR 0020). The configs stay pure data
-- so the tests can load them; this is the one place that turns them into Color3 and Enum.Font.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local RarityConfig = require(Config:WaitForChild("Rarity")) :: any
local UiConfig = require(Config:WaitForChild("Ui")) :: any
local UiTheme = require(Config:WaitForChild("UiTheme")) :: any

local function colour(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function font(name: string): Enum.Font
	return (Enum.Font :: any)[name] :: Enum.Font
end

-- Every Config.Ui.Colours key, e.g. Theme.Colours.Warning.
local colours: { [string]: Color3 } = {}
for key, rgb in UiConfig.Colours do
	colours[key] = colour(rgb)
end

local rarityFills: { [string]: Color3 } = {}
local fillByText: { [string]: Color3 } = {}
for id, tier in RarityConfig.Tiers do
	rarityFills[id] = colour(tier.FillColor)
	fillByText[table.concat(tier.Color, " ")] = rarityFills[id]
end

local Theme = {
	Config = UiConfig,
	Tokens = UiTheme,
	Colours = table.freeze(colours),
	-- Rarity glows and fills. The readable text and stroke colour is Rarity.color3(id).
	RarityFill = table.freeze(rarityFills),
	-- The fill of the tier with this text colour, for a view that only carries Rarity.get(id).rgb.
	rarityFillOf = function(rgb: { number }): Color3
		return fillByText[table.concat(rgb, " ")] or colour(rgb)
	end,
	-- Short names for the colours existing screens use.
	Brand = colours.Brand,
	Surface = colours.Surface,
	SurfaceRaised = colours.SurfaceRaised,
	Text = colours.Text,
	TextMuted = colours.TextMuted,
	Max = colours.Max,
	ProgressTrack = colours.ProgressTrack,
	ProgressFill = colours.ProgressFill,
	FontRegular = font(UiConfig.Fonts.Regular),
	FontBold = font(UiConfig.Fonts.Bold),
	-- Titles, numbers and component buttons.
	FontDisplay = font(UiConfig.Fonts.Display),
}

return table.freeze(Theme)
