--!strict
-- A cell for one item (pet, offer, zone): raised surface, optional rarity frame and glow, and a
-- mark with icon and word ("Equipped", "Owned", "Locked"). The caller adds its own content to root
-- and names the rarity in text as well (Rarity.label), never by colour alone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Rarity = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rarity")) :: any
local Icon = require(script.Parent:WaitForChild("Icon"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Card = {
	root: Frame,
	-- A Config.Rarity id, or nil for a plain card.
	setRarity: (id: string?) -> (),
	-- A stronger frame in the selection colour. The mark must say the same in words.
	setSelected: (selected: boolean) -> (),
	-- Config.Images icon and word, or nil to hide it. Top left, above the content.
	setMark: (icon: string?, text: string?) -> (),
	-- Scales the mark and every fitted text in the card.
	scale: (scale: number) -> (),
}

local Card = {}

function Card.new(name: string, zIndex: number): Card
	local config = Tokens.Card
	local root = Style.frame(name, Theme.SurfaceRaised, zIndex)
	local radius = UDim.new(0, Tokens.Radius.Normal)
	Style.corner(root, radius)
	local stroke = Style.stroke(root, Theme.Colours.Edge, Tokens.Stroke.Normal)
	Style.gradient(root, Style.Sequence.Panel)

	local glow = Style.frame("Glow", Theme.SurfaceRaised, zIndex)
	glow.Size = UDim2.fromScale(1, config.TintHeight)
	glow.Visible = false
	Style.corner(glow, radius)
	Style.gradient(glow, Style.Sequence.Plain).Transparency = NumberSequence.new(config.TintTransparency, 1)
	glow.Parent = root

	local mark = Style.frame("Mark", Theme.Colours.Outline, zIndex + 5)
	mark.AutomaticSize = Enum.AutomaticSize.X
	mark.Visible = false
	Style.corner(mark, Style.Round)
	local slot = Style.frame("IconSlot", nil, zIndex + 6)
	slot.Parent = mark
	local icon = Icon.new("Check", zIndex + 6)
	icon.root.Parent = slot
	local word = Instance.new("TextLabel")
	word.Name = "Word"
	word.Text = ""
	word.BackgroundTransparency = 1
	word.BackgroundColor3 = Theme.Colours.Outline
	word.BorderSizePixel = 0
	word.AutomaticSize = Enum.AutomaticSize.X
	word.Font = Theme.FontBold
	word.TextColor3 = Theme.Text
	word.ZIndex = zIndex + 6
	word.Parent = mark
	local padding = Instance.new("UIPadding")
	padding.Parent = word
	mark.Parent = root

	local rarityColour: Color3? = nil
	local selected = false

	local function render()
		stroke.Color = if selected then Theme.Colours.Select else rarityColour or Theme.Colours.Edge
		stroke.Thickness = if selected then Tokens.Stroke.Strong else Tokens.Stroke.Normal
	end

	local function scale(factor: number)
		local height = Layout.px(config.MarkHeight, factor)
		local inset = Layout.px(config.MarkInset, factor)
		local iconSize = Layout.px(config.MarkIcon, factor)
		mark.Position = UDim2.fromOffset(inset, inset)
		mark.Size = UDim2.fromOffset(height, height)
		slot.Position = UDim2.fromOffset(inset, math.floor((height - iconSize) / 2))
		slot.Size = UDim2.fromOffset(iconSize, iconSize)
		word.Position = UDim2.fromOffset(inset + iconSize, 0)
		word.Size = UDim2.fromOffset(0, height)
		word.TextSize = Layout.px(Ui.TextSize.Caption, factor)
		padding.PaddingLeft = UDim.new(0, math.floor(inset / 2))
		padding.PaddingRight = UDim.new(0, inset)
		Style.scaleText(root, factor)
	end
	scale(1)

	return table.freeze({
		root = root,
		setRarity = function(id: string?)
			rarityColour = if id then Rarity.color3(id) else nil
			glow.Visible = id ~= nil
			if id then
				glow.BackgroundColor3 = Theme.RarityFill[id]
			end
			render()
		end,
		setSelected = function(nextSelected: boolean)
			selected = nextSelected
			render()
		end,
		setMark = function(iconName: string?, text: string?)
			mark.Visible = iconName ~= nil
			if iconName then
				icon.set(iconName)
				word.Text = text or ""
			end
		end,
		scale = scale,
	})
end

return table.freeze(Card)
