--!strict
-- The rarity of a find (concept 7.7, 8.5, ADR 0026): a plate with its stars or the crown in the
-- rarity colour, over its kit model or over the token that stands for a find without a model.
-- In the world the plate has one pixel size at every distance, so the stars stay readable. In the
-- ball everything is in studs and shrinks with the ball, so the snow stays visible.
--
-- There are many of these: one BillboardGui per find, few instances, no tweens, no per-frame work.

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

local function billboard(findId: string): BillboardGui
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
	gui:SetAttribute("Rarity", FindsConfig.Items[findId].Rarity)
	return gui
end

local function centre(gui: GuiObject, share: number)
	gui.AnchorPoint = Vector2.new(0.5, 0.5)
	gui.Position = UDim2.fromScale(0.5, 0.5)
	gui.Size = UDim2.fromScale(share, share)
end

local function circle(name: string, colour: Color3, share: number, zIndex: number, parent: Frame)
	local frame = Style.frame(name, colour, zIndex)
	centre(frame, share)
	Style.corner(frame, Style.Round)
	frame.Parent = parent
end

-- The full hue on a surface; stars and lines take the readable tone (ADR 0020). The caller places
-- and sizes it.
local function token(rarity: string, inBall: boolean): Frame
	local edge = Style.frame("Token", Theme.Colours.Outline, 1)
	Style.corner(edge, Style.Round)
	if not inBall then
		circle("Ring", Theme.Colours.Snow, Look.Token.Ring, 2, edge)
	end
	circle("Disc", Theme.RarityFill[rarity], if inBall then Look.InBall.Disc else Look.Token.Disc, 3, edge)
	local gem = Style.frame("Gem", Theme.Colours.Snow, 4)
	centre(gem, Look.Token.Gem)
	gem.Rotation = 45
	gem.Parent = edge
	return edge
end

local function addCrown(parent: Frame, share: number)
	local crown = Components.Icon.new("Crown", 3).root
	crown.Name = "Crown"
	centre(crown, share)
	crown.Parent = parent
end

local function stars(name: string, info: any, colour: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BorderSizePixel = 0
	label.Font = Theme.FontBold
	label.Text = info.symbol
	label.TextColor3 = colour
	label.AutoLocalize = false -- a symbol, not a word
	label.ZIndex = 2
	return label
end

-- The dark face on the plate. For stars the label itself is the face, which saves a frame.
local function face(info: any, colour: Color3): GuiObject
	if info.stars == 0 then
		local frame = Style.frame("Face", Theme.Surface, 2)
		addCrown(frame, Look.Plate.Crown / Look.Plate.Height)
		return frame
	end
	local label = stars("Face", info, colour)
	label.BackgroundColor3 = Theme.Surface
	return label
end

function FindMarker.world(findId: string, slot: number, hasModel: boolean, scale: number): WorldMarker
	local rarity = FindsConfig.Items[findId].Rarity
	local info = Rarity.get(rarity)
	local colour = Rarity.color3(rarity)
	local gui = billboard(findId)
	gui:SetAttribute("Slot", slot)
	-- Its lower edge stands on the attachment: the plate over the model's top, the token on the snow.
	gui.SizeOffset = Vector2.new(0, 0.5)

	-- The plate's own colour shows only as the line round the face.
	local plate = Style.frame("Plate", colour, 1)
	plate.AnchorPoint = Vector2.new(0.5, 0)
	plate.Position = UDim2.new(0.5, 0, 0, Line)
	Style.corner(plate, Style.Round)
	Style.stroke(plate, Theme.Colours.Outline, Line)
	local inner = face(info, colour)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.new(1, -2 * Line, 1, -2 * Line)
	Style.corner(inner, Style.Round)
	inner.Parent = plate
	plate.Parent = gui

	local disc: Frame? = nil
	if not hasModel then
		local created = token(rarity, false)
		created.AnchorPoint = Vector2.new(0.5, 1)
		created.Position = UDim2.fromScale(0.5, 1)
		created.Parent = gui
		disc = created
	end

	local function rescale(nextScale: number)
		local height = Layout.px(Look.Plate.Height, nextScale)
		local width = math.ceil(height * FindView.plateAspect(Visual, info.stars))
		plate.Size = UDim2.fromOffset(width + 2 * Line, height + 2 * Line)
		if inner:IsA("TextLabel") then
			inner.TextSize = Layout.px(Look.Plate.StarSize, nextScale)
		end
		local outerWidth, outerHeight = width + 4 * Line, height + 4 * Line
		if disc then
			-- Studs for the token plus pixels for the plate, so each keeps its own kind of size.
			local above = outerHeight + Layout.px(Look.Plate.Gap, nextScale)
			local extra = Look.Token.Pixels
			gui.Size = UDim2.new(Visual.SizeStuds, outerWidth, Visual.SizeStuds, above + extra)
			disc.Size = UDim2.new(1, extra - outerWidth, 1, -above)
		else
			gui.Size = UDim2.fromOffset(outerWidth, outerHeight)
		end
	end
	rescale(scale)

	return table.freeze({ gui = gui, rescale = rescale })
end

-- A find in the own ball. Everything is a share of the billboard, so only that changes its size.
function FindMarker.inBall(findId: string, hasModel: boolean): BallMarker
	local rarity = FindsConfig.Items[findId].Rarity
	local info = Rarity.get(rarity)
	local look = Look.InBall
	local gui = billboard(findId)

	local plate = Style.frame("Plate", Theme.Colours.Outline, 4)
	Style.corner(plate, Style.Round)
	if info.stars == 0 then
		plate.BackgroundColor3 = Theme.RarityFill[rarity]
		circle("Face", Theme.Colours.Outline, look.CrownFace, 2, plate)
		addCrown(plate, look.Crown)
	else
		local label = stars("Stars", info, Rarity.color3(rarity))
		label.BackgroundTransparency = 1
		label.TextScaled = true -- in studs there is no pixel size to set
		label.Size = UDim2.fromScale(1, 1) -- the line height leaves about a fifth free, as in the world
		label.Parent = plate
	end
	plate.Parent = gui

	if hasModel then
		plate.Size = UDim2.fromScale(1, 1)
		return table.freeze({
			gui = gui,
			resize = function(size: number)
				local studs = FindView.inBallPlate(Visual, look, size, info.stars)
				gui.Size = UDim2.fromScale(studs.width, studs.height)
			end,
		})
	end

	local pair = FindView.inBallPair(Visual, look, info.stars)
	local width = look.TokenPlate * FindView.plateAspect(Visual, info.stars)
	plate.AnchorPoint = Vector2.new(0.5, 0)
	plate.Position = UDim2.fromScale(0.5, 0)
	plate.Size = UDim2.fromScale(width / pair.width, look.TokenPlate / pair.height)
	local disc = token(rarity, true)
	disc.AnchorPoint = Vector2.new(0.5, 1)
	disc.Position = UDim2.fromScale(0.5, 1)
	disc.Size = UDim2.fromScale(1 / pair.width, 1 / pair.height)
	disc.Parent = gui
	-- The token's centre, not the pair's, sits on the attachment.
	gui.SizeOffset = Vector2.new(0, 0.5 - 0.5 / pair.height)
	return table.freeze({
		gui = gui,
		resize = function(size: number)
			gui.Size = UDim2.fromScale(size * pair.width, size * pair.height)
		end,
	})
end

return table.freeze(FindMarker)
