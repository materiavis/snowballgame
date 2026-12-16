--!strict
-- The rarity of a find in the world (concept 7.7, 8.5, ADR 0026): a plate with its stars or the
-- crown and a line in the rarity colour, over its kit model or over the token that stands for a
-- find without a model. The plate has one pixel size at every distance, so the stars stay
-- readable. In the ball there is no plate, and the token is neutral: the rarity is never shown by
-- colour alone.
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
export type BallToken = { gui: BillboardGui, resize: (size: number) -> () }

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

-- The caller places and sizes it.
local function token(fill: Color3): Frame
	local edge = Style.frame("Token", Theme.Colours.Outline, 1)
	Style.corner(edge, Style.Round)
	for index, layer in
		{
			{ name = "Ring", colour = Theme.Colours.Snow, share = Look.Token.Ring },
			{ name = "Disc", colour = fill, share = Look.Token.Disc },
		}
	do
		local circle = Style.frame(layer.name, layer.colour, 1 + index)
		centre(circle, layer.share)
		Style.corner(circle, Style.Round)
		circle.Parent = edge
	end
	local gem = Style.frame("Gem", Theme.Colours.Snow, 4)
	centre(gem, Look.Token.Gem)
	gem.Rotation = 45
	gem.Parent = edge
	return edge
end

-- The dark face on the plate. For stars the label itself is the face, which saves a frame.
local function face(info: any, colour: Color3): GuiObject
	if info.stars == 0 then
		local frame = Style.frame("Face", Theme.Surface, 2)
		local crown = Components.Icon.new("Crown", 3).root
		crown.Name = "Crown"
		centre(crown, Look.Plate.Crown / Look.Plate.Height)
		crown.Parent = frame
		return frame
	end
	local label = Instance.new("TextLabel")
	label.Name = "Face"
	label.BackgroundColor3 = Theme.Surface
	label.BorderSizePixel = 0
	label.Font = Theme.FontBold
	label.Text = info.symbol
	label.TextColor3 = colour
	label.AutoLocalize = false -- a symbol, not a word
	label.ZIndex = 2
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
		-- The full hue on the surface; the line and the stars take the readable tone (ADR 0020).
		local created = token(Theme.RarityFill[rarity])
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

-- A find without a model in the own ball.
function FindMarker.inBall(findId: string): BallToken
	local gui = billboard(findId)
	local disc = token(Theme.Colours.Secondary)
	disc.Size = UDim2.fromScale(1, 1)
	disc.Parent = gui
	return table.freeze({
		gui = gui,
		resize = function(size: number)
			gui.Size = UDim2.fromScale(size, size)
		end,
	})
end

return table.freeze(FindMarker)
