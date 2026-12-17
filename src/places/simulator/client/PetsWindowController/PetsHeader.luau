--!strict
-- The window's second title line: equipped slots, coin multiplier and pet count, each with its
-- icon. On narrow windows three values would get too small, so the multiplier moves up beside the
-- title, above the pet count.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PetUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")) :: any
local PetsView = require(script.Parent:WaitForChild("PetsView"))

local Style = Components.Style
local Ui = Theme.Config
local Tokens = Theme.Tokens.Window
local View = PetUi.PetsWindow

export type PetsHeader = {
	set: (header: PetsView.Header) -> (),
	-- Call after Components.applyWindow.
	layout: (scale: number) -> (),
}

local PetsHeader = {}

function PetsHeader.new(window: Components.Window): PetsHeader
	local z = window.title.ZIndex
	local beside = Style.frame("Multiplier", nil, z)
	beside.Visible = false
	beside.Parent = window.root
	local icon = Components.Icon.new("Coins", z + 1)
	icon.root.Parent = beside
	local value = Style.label("Value", "", Ui.TextSize.Hint, z + 1, { bold = true, autoLocalize = false })
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.Parent = beside

	local header: PetsView.Header? = nil

	local function render()
		local current = header
		if current == nil then
			return
		end
		local slots = { icon = "Check", text = current.slots }
		local multiplier = { icon = "Coins", text = current.multiplier }
		local count = { icon = View.CountIcon, text = current.count }
		window.setLine({ slots, multiplier, count }) -- also gives the title its full width back
		local line = window.root:FindFirstChild("Line") :: Frame
		local width, height = line.Size.X.Offset, line.Size.Y.Offset
		local fits = width <= 0 or PetsView.headerFits(current, width, height, Tokens, View)
		beside.Visible = not fits
		if fits then
			return
		end
		window.setLine({ slots, count })
		local title = window.title
		local half = math.floor((width - Tokens.LineItemGap) / 2)
		local y = title.Position.Y.Offset + math.floor((title.Size.Y.Offset - height) / 2)
		Style.place(
			beside,
			{ x = title.Position.X.Offset + half + Tokens.LineItemGap, y = y, width = half, height = height }
		)
		icon.root.Size = UDim2.fromOffset(height, height)
		local left = height + Tokens.LineIconGap
		Style.place(value, { x = left, y = 0, width = math.max(0, half - left), height = height })
		value.Text = current.multiplier
		title.Size = UDim2.fromOffset(half, title.Size.Y.Offset)
	end

	return table.freeze({
		set = function(nextHeader: PetsView.Header)
			header = nextHeader
			render()
		end,
		layout = function(scale: number)
			Style.scaleText(beside, scale)
			render()
		end,
	})
end

return table.freeze(PetsHeader)
