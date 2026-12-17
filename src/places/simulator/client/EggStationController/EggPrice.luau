--!strict
-- The price of an egg with its coin, right or left aligned. Red while the egg can be bought, grey
-- when not; the reason stands in the card's message line, so colour is never the only sign.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PetUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")) :: any

local Style = Components.Style
local Ui = Theme.Config
local Config = PetUi.EggStation.Price

export type EggPrice = {
	root: Frame,
	set: (text: string, canBuy: boolean) -> (),
	-- `right` is the right edge, `middle` the vertical centre in the parent.
	layout: (right: number, middle: number, scale: number) -> (),
	width: () -> number,
}

local EggPrice = {}

-- `framed` gives it its own face; on the price pill the pill is the face. `resized` runs when the
-- width followed the text.
function EggPrice.new(zIndex: number, framed: boolean, resized: (() -> ())?): EggPrice
	local root = Style.frame("Price", if framed then Theme.Colours.Primary else nil, zIndex)
	if framed then
		Style.corner(root, Style.Round)
		Style.stroke(root, Theme.Colours.Outline, Theme.Tokens.Stroke.Normal)
		Style.gradient(root, Style.Sequence.Panel)
	end
	local coin = Components.Icon.new("Coins", zIndex + 1)
	local slot = Style.frame("IconSlot", nil, zIndex + 1)
	slot.Parent = root
	coin.root.Parent = slot
	local label = Style.label("Value", "", Ui.TextSize.KeyValue, zIndex + 1, { display = true, autoLocalize = false })
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = root

	local right, middle, scale = 0, 0, 1
	local width = 0

	local function place()
		local pad = if framed then Layout.px(Config.PaddingX, scale) else 0
		local height = Layout.px(Config.Height, scale)
		local icon, gap = Layout.px(Config.Icon, scale), Layout.px(Config.Gap, scale)
		width = 2 * pad + icon + gap + math.ceil(label.TextBounds.X)
		Style.place(root, { x = right - width, y = math.floor(middle - height / 2), width = width, height = height })
		Style.place(slot, { x = pad, y = (height - icon) / 2, width = icon, height = icon })
		-- As wide as the longest price, so text and box never resize each other.
		local box = math.ceil(Layout.px(Ui.TextSize.KeyValue, scale) * Config.LongestEms)
		Style.place(label, { x = pad + icon + gap, y = 0, width = box, height = height })
	end
	label:GetPropertyChangedSignal("TextBounds"):Connect(function()
		place()
		if resized then
			resized()
		end
	end)

	return table.freeze({
		root = root,
		set = function(text: string, canBuy: boolean)
			label.Text = text
			if framed then
				root.BackgroundColor3 = if canBuy then Theme.Colours.Primary else Theme.SurfaceRaised
			end
			root:SetAttribute("CanBuy", canBuy) -- readable for playtests
		end,
		layout = function(nextRight: number, nextMiddle: number, nextScale: number)
			right, middle, scale = nextRight, nextMiddle, nextScale
			Style.scaleText(root, scale)
			place()
		end,
		width = function(): number
			return width
		end,
	})
end

return table.freeze(EggPrice)
