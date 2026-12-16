--!strict
-- What a find looks like (concept 7.7, 8.5): a token in the rarity's fill colour with a white ring
-- and a dark edge, so it stands off from snow, and its stars or the crown. One BillboardGui per
-- find, so the colour can never be seen further than the stars. Instances only; sizes come from
-- FindView. There are many of these: no tweens, no per-frame work, as few instances as the look
-- allows.
--
-- The white shape on the token stands for the find until the find models or pictures are shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local FindsConfig = require(Config:WaitForChild("Finds")) :: any
local PetUi = require(Config:WaitForChild("PetUi")) :: any
local Rarity = require(Shared:WaitForChild("Rarity")) :: any
local FindView = require(script.Parent:WaitForChild("FindView"))

local Style = Components.Style
local Look = PetUi.FindMarker
local Visual = FindsConfig.Visual
local Line = Theme.Tokens.Stroke.Normal

export type WorldMarker = { gui: BillboardGui, rescale: (scale: number) -> () }
export type BallMarker = { gui: BillboardGui, resize: (size: number) -> () }

local FindMarker = {}

local rainbow: ColorSequence
do
	local stops = PetUi.EggReveal.Rainbow
	local points = {}
	for index, rgb in stops do
		local colour = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#stops - 1), colour))
	end
	rainbow = ColorSequence.new(points)
end

local function billboard(findId: string, rarity: string): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "FindBillboard"
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Active = false
	gui.ClipsDescendants = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.MaxDistance = Visual.MaxDistance
	gui:SetAttribute("FindId", findId)
	gui:SetAttribute("Rarity", rarity)
	return gui
end

local function centre(gui: GuiObject)
	gui.AnchorPoint = Vector2.new(0.5, 0.5)
	gui.Position = UDim2.fromScale(0.5, 0.5)
end

-- The caller places and sizes it.
local function token(rarity: string): Frame
	local ring = Style.frame("Token", Theme.Colours.Snow, 1)
	Style.corner(ring, Style.Round)
	Style.stroke(ring, Theme.Colours.Outline, Line)
	local isRainbow = rarity == FindsConfig.Items[FindsConfig.SecretFind].Rarity
	local disc = Style.frame("Disc", if isRainbow then Theme.Colours.Snow else Theme.RarityFill[rarity], 1)
	centre(disc)
	disc.Size = UDim2.fromScale(1 - 2 * Look.Ring, 1 - 2 * Look.Ring)
	Style.corner(disc, Style.Round)
	if isRainbow then
		Style.gradient(disc, rainbow)
	end
	disc.Parent = ring
	local gem = Style.frame("Gem", Theme.Colours.Snow, 2)
	centre(gem)
	gem.Rotation = 45
	gem.Size = UDim2.fromScale(Look.Gem, Look.Gem)
	gem.Parent = ring
	return ring
end

-- The stars in the rarity's text colour, or the crown.
local function symbol(rarity: string, textSize: number): GuiObject
	local info = Rarity.get(rarity)
	if info.stars == 0 then
		local crown = Components.Icon.new("Crown", 4).root
		crown.Name = "Crown"
		centre(crown)
		return crown
	end
	local stars = Style.label("Stars", info.symbol, textSize, 4, { bold = true, autoLocalize = false })
	stars.TextColor3 = Rarity.color3(rarity)
	centre(stars)
	return stars
end

function FindMarker.world(findId: string, slot: number, scale: number): WorldMarker
	local rarity = FindsConfig.Items[findId].Rarity
	local info = Rarity.get(rarity)
	local config = Look.Badge
	local gui = billboard(findId, rarity)
	gui:SetAttribute("Slot", slot)
	-- Its lower edge, which is the token's, stands on the attachment.
	gui.SizeOffset = Vector2.new(0, 0.5)

	local edge = Style.frame("Edge", Theme.Colours.Outline, 2)
	edge.AnchorPoint = Vector2.new(0.5, 0)
	edge.Position = UDim2.fromScale(0.5, 0)
	Style.corner(edge, Style.Round)
	edge.Parent = gui
	local badge = Style.frame("Badge", Theme.Surface, 3)
	centre(badge)
	Style.corner(badge, Style.Round)
	Style.stroke(badge, Rarity.color3(rarity), Line)
	badge.Parent = edge
	local mark = symbol(rarity, config.StarSize)
	mark.Parent = badge
	local disc = token(rarity)
	disc.AnchorPoint = Vector2.new(0.5, 1)
	disc.Position = UDim2.new(0.5, 0, 1, -Line)
	disc.Parent = gui

	local function rescale(nextScale: number)
		local size = FindView.badge(config, function(base: number): number
			return Layout.px(base, nextScale)
		end, info.stars)
		local frames = 4 * Line -- the rarity line and the dark edge, on both sides
		local width, height = size.width + frames, size.height + frames
		local above = height + size.gap + 2 * Line -- everything in the billboard that is not the token
		edge.Size = UDim2.fromOffset(width, height)
		badge.Size = UDim2.fromOffset(size.width, size.height)
		if info.stars == 0 then
			mark.Size = UDim2.fromOffset(size.crown, size.crown)
		else
			mark.Size = UDim2.new(1, 0, 1, 2 * config.LabelSlack)
		end
		-- Studs for the token plus pixels for the badge, so each keeps its own kind of size.
		gui.Size = UDim2.new(Visual.SizeStuds, width, Visual.SizeStuds, above + Look.TokenPixels)
		disc.Size = UDim2.new(1, Look.TokenPixels - width, 1, -above)
		Style.scaleText(gui, nextScale)
	end
	rescale(scale)

	return table.freeze({ gui = gui, rescale = rescale })
end

function FindMarker.inBall(findId: string): BallMarker
	local rarity = FindsConfig.Items[findId].Rarity
	local info = Rarity.get(rarity)
	local config = Look.InBall
	local shape = FindView.inBallShape(config, info.stars)
	local gui = billboard(findId, rarity)
	gui.SizeOffset = Vector2.new(0, shape.offset)

	local disc = token(rarity)
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromScale(0.5, 0.5 / shape.height)
	disc.Size = UDim2.fromScale(config.Token / shape.width, config.Token / shape.height)
	disc.Parent = gui
	local strip = Style.frame("Strip", Theme.Surface, 3)
	strip.AnchorPoint = Vector2.new(0.5, 0)
	strip.Position = UDim2.fromScale(0.5, config.StripTop / shape.height)
	strip.Size = UDim2.fromScale(shape.strip / shape.width, config.StripHeight / shape.height)
	Style.corner(strip, Style.Round)
	strip.Parent = gui
	local mark = symbol(rarity, config.MaxStarSize)
	if info.stars == 0 then
		mark.Size = UDim2.fromScale(config.Crown / shape.strip, config.Crown / config.StripHeight)
	else
		mark.Size = UDim2.fromScale(1, 1)
	end
	mark.Parent = strip

	return table.freeze({
		gui = gui,
		resize = function(size: number)
			gui.Size = UDim2.fromScale(size * shape.width, size * shape.height)
			-- Camera space: +Z is towards the viewer.
			gui.StudsOffset = Vector3.new(0, 0, size * Visual.InBallLift)
		end,
	})
end

return table.freeze(FindMarker)
