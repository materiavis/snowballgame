--!strict
-- Rarity marker of a drawn find (concept 8.5, ADR 0016, #232): a BillboardGui with the stars or
-- crown of the find's rarity in the rarity colour, never colour alone. Placeholder: a disc in
-- the rarity colour with a white ring and the stars or crown under it. Model: the stars or crown
-- alone, as large as under a placeholder, over the model.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local FindsConfig = require(Config:WaitForChild("Finds")) :: any
local Rarity = require(Shared:WaitForChild("Rarity")) :: any

local FindView = require(script.Parent:WaitForChild("FindView"))

local Visual = FindsConfig.Visual

local FindMarker = {}

function FindMarker.create(findId: string, size: number, parent: Instance, slot: number?, model: boolean): BillboardGui
	local item = FindsConfig.Items[findId]
	local info = Rarity.get(item.Rarity)
	local colour = Rarity.color3(item.Rarity)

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
	symbol.TextColor3 = colour
	symbol.TextStrokeTransparency = 0
	symbol.Parent = gui

	if model then
		gui.Size = UDim2.fromScale(size, FindView.markerHeight(Visual, size))
		symbol.Size = UDim2.fromScale(1, 1)
	else
		gui.Size = UDim2.fromScale(size, FindView.billboardHeight(Visual, size))
		symbol.Position = UDim2.fromScale(0, 1 - Visual.SymbolHeightShare)
		symbol.Size = UDim2.fromScale(1, Visual.SymbolHeightShare)
		local disc = Instance.new("Frame")
		disc.Name = "Disc"
		disc.Size = UDim2.fromScale(1, 1 - Visual.SymbolHeightShare)
		disc.BackgroundColor3 = colour
		disc.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(Visual.CornerShare, 0)
		corner.Parent = disc
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = Visual.StrokeThickness
		stroke.Parent = disc
		disc.Parent = gui
	end

	gui.Parent = parent
	return gui
end

return FindMarker
