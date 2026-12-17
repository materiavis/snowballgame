--!strict
-- The optional second line of a window's title band: a text, or values with their icons.

local UiFolder = script.Parent.Parent
local Theme = require(UiFolder:WaitForChild("Theme"))
local Icon = require(script.Parent:WaitForChild("Icon"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Chip = { icon: string, text: string }
export type HeaderLine = {
	root: Frame,
	set: (line: (string | { Chip })?) -> (),
}

local HeaderLine = {}

type ChipView = { root: Frame, icon: Icon.Icon, label: TextLabel }

function HeaderLine.new(zIndex: number): HeaderLine
	local root = Style.frame("Line", nil, zIndex)
	root.Visible = false
	root.ClipsDescendants = true

	local text = Style.label("Text", "", Ui.TextSize.Hint, zIndex + 1, { bold = true })
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Size = UDim2.fromScale(1, 1)
	text.Parent = root

	local row = Style.frame("Chips", nil, zIndex + 1)
	row.Size = UDim2.fromScale(1, 1)
	row.Parent = root

	local views: { ChipView } = {}
	local shown = 0

	-- Equal shares of the line, so a longer value shrinks instead of pushing the others out.
	local function place()
		local size = root.AbsoluteSize
		if shown == 0 or size.X <= 0 then
			return
		end
		local gap = Tokens.Window.LineItemGap
		local each = math.floor((size.X - (shown - 1) * gap) / shown)
		local iconSize = size.Y
		for index = 1, shown do
			local view = views[index]
			Style.place(view.root, { x = (index - 1) * (each + gap), y = 0, width = each, height = size.Y })
			view.icon.root.Size = UDim2.fromOffset(iconSize, iconSize)
			local left = iconSize + Tokens.Window.LineIconGap
			Style.place(view.label, { x = left, y = 0, width = math.max(0, each - left), height = size.Y })
		end
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)

	local function chip(index: number): ChipView
		local frame = Style.frame(`Chip{index}`, nil, zIndex + 1)
		frame.Parent = row
		local icon = Icon.new("Check", zIndex + 2)
		icon.root.Parent = frame
		local label = Style.label("Value", "", Ui.TextSize.Hint, zIndex + 2, { bold = true, autoLocalize = false })
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = frame
		local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
		local reference = text:FindFirstChildOfClass("UITextSizeConstraint")
		if constraint and reference then
			-- A chip made after the last layout takes the scale that layout gave the text.
			constraint.MaxTextSize = reference.MaxTextSize
		end
		return { root = frame, icon = icon, label = label }
	end

	return table.freeze({
		root = root,
		set = function(line: (string | { Chip })?)
			root.Visible = line ~= nil
			text.Visible = type(line) == "string"
			row.Visible = type(line) == "table"
			shown = 0
			if type(line) == "string" then
				text.Text = line
			elseif type(line) == "table" then
				shown = #line
				for index, value in line do
					views[index] = views[index] or chip(index)
					views[index].icon.set(value.icon)
					views[index].label.Text = value.text
				end
			end
			for index, view in views do
				view.root.Visible = index <= shown
			end
			place()
		end,
	})
end

return table.freeze(HeaderLine)
