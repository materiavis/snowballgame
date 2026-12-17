--!strict
-- Rarity marker of a drawn find (concept 8.5, ADR 0016, #232): a BillboardGui that shows the
-- rarity by colour and by stars or crown, never colour alone. Placeholder: a disc in the rarity
-- colour with a white ring and the stars or crown under it in the rarity colour. Model: a small
-- plate in the rarity colour with a white ring behind white stars or crown, over the model. The
-- plate carries the colour because the crown emoji ignores TextColor3.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local FindsConfig = require(Config:WaitForChild("Finds")) :: any
local Rarity = require(Shared:WaitForChild("Rarity")) :: any

local FindView = require(script.Parent:WaitForChild("FindView"))
local Theme = require(script.Parent.Parent.Parent:WaitForChild("Ui"):WaitForChild("Theme"))

local Visual = FindsConfig.Visual

local FindMarker = {}

local function ring(parent: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(Visual.CornerShare, 0)
	corner.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = Visual.StrokeThickness
	stroke.Parent = parent
end

function FindMarker.create(findId: string, size: number, parent: Instance, slot: number?, model: boolean): BillboardGui
	local item = FindsConfig.Items[findId]
	local info = Rarity.get(item.Rarity)
	-- Text takes the readable tone, surfaces the full hue (ADR 0020).
	local colour = Rarity.color3(item.Rarity)
	local fill = Theme.RarityFill[item.Rarity]

	local gui = Instance.new("BillboardGui")
	gui.Name = "FindBillboard"
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.MaxDistance = Visual.MaxDistance
	gui:SetAttribute("FindId", findId)
	gui:SetAttribute("Rarity", item.Rarity)
	gui:SetAttribute("Slot", slot)

	local symbol = Instance.new("TextLabel")
	symbol.Name = "Symbol"
	symbol.AutoLocalize = false
	symbol.BackgroundTransparency = 1
	symbol.Text = info.symbol
	symbol.TextScaled = true
	symbol.TextStrokeTransparency = 0

	if model then
		gui.Size = UDim2.fromScale(size, FindView.markerHeight(Visual, size))
		local glyphs = utf8.len(info.symbol) or 1
		-- The plate fills the billboard as far as its aspect allows, centred, so one crown is a
		-- round disc and five stars a pill as wide as the billboard.
		local plate = Instance.new("Frame")
		plate.Name = "Plate"
		plate.AnchorPoint = Vector2.new(0.5, 0.5)
		plate.Position = UDim2.fromScale(0.5, 0.5)
		plate.Size = UDim2.fromScale(1, 1)
		plate.BackgroundColor3 = fill
		plate.BorderSizePixel = 0
		plate.ZIndex = 1
		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectRatio = FindView.plateAspect(Visual, glyphs)
		aspect.AspectType = Enum.AspectType.FitWithinMaxSize
		aspect.Parent = plate
		ring(plate)
		-- White with a dark stroke: stars in the rarity colour would vanish on the plate.
		symbol.AnchorPoint = Vector2.new(0.5, 0.5)
		symbol.Position = UDim2.fromScale(0.5, 0.5)
		symbol.Size = UDim2.fromScale(FindView.symbolWidthShare(Visual, glyphs), Visual.PlateSymbolShare)
		symbol.TextColor3 = Color3.new(1, 1, 1)
		symbol.TextStrokeColor3 = Color3.new(0, 0, 0)
		symbol.ZIndex = 2
		symbol.Parent = plate
		plate.Parent = gui
	else
		gui.Size = UDim2.fromScale(size, FindView.billboardHeight(Visual, size))
		symbol.TextColor3 = colour
		symbol.Position = UDim2.fromScale(0, 1 - Visual.SymbolHeightShare)
		symbol.Size = UDim2.fromScale(1, Visual.SymbolHeightShare)
		symbol.Parent = gui
		local disc = Instance.new("Frame")
		disc.Name = "Disc"
		disc.Size = UDim2.fromScale(1, 1 - Visual.SymbolHeightShare)
		disc.BackgroundColor3 = fill
		disc.BorderSizePixel = 0
		ring(disc)
		disc.Parent = gui
	end

	gui.Parent = parent
	return gui
end

return FindMarker
