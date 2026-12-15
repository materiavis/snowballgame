--!strict
-- The name of an icon button, right of it, while the mouse is over it or the gamepad has it
-- selected. Never on touch: a finger cannot hover. Exists only while it shows.

local UiFolder = script.Parent.Parent
local Theme = require(UiFolder:WaitForChild("Theme"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Spec = { text: string, key: (() -> string?)? }

local Tooltip = {}

local function build(spec: Spec): Frame
	local config = Tokens.Tooltip
	local z = config.ZIndex
	local root = Style.frame("Tooltip", Theme.Colours.Outline, z)
	root.AutomaticSize = Enum.AutomaticSize.X
	root.Size = UDim2.fromOffset(0, config.Height)
	root.AnchorPoint = Vector2.new(0, 0.5)
	Style.corner(root, UDim.new(0, Tokens.Radius.Small))
	Style.stroke(root, Theme.Colours.Edge, Tokens.Stroke.Normal)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, config.PaddingX)
	padding.PaddingRight = UDim.new(0, config.PaddingX)
	padding.Parent = root
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, config.Gap)
	list.Parent = root

	local function text(name: string, value: string, size: number, order: number): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.Text = value
		label.BackgroundTransparency = 1
		label.BackgroundColor3 = Theme.Colours.Snow
		label.BorderSizePixel = 0
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, config.KeyHeight)
		label.Font = Theme.FontBold
		label.TextSize = size
		label.TextColor3 = Theme.Text
		label.LayoutOrder = order
		label.ZIndex = z + 1
		label.Parent = root
		return label
	end

	text("Label", spec.text, Ui.TextSize.Hint, 1)
	local key = spec.key and spec.key()
	if key then
		local cap = text("Key", key, Ui.TextSize.Caption, 2)
		cap.AutoLocalize = false -- a key name is a symbol
		cap.TextColor3 = Theme.Colours.TextDark
		cap.BackgroundTransparency = 0
		cap.Size = UDim2.fromOffset(config.KeyHeight, config.KeyHeight)
		Style.corner(cap, UDim.new(0, Tokens.Radius.Small))
	end
	return root
end

-- Returns a function that shows another text at the same place for `seconds`, on every device,
-- e.g. why a tapped button does nothing.
function Tooltip.attach(target: GuiObject, spec: Spec): (text: string, seconds: number) -> ()
	local shown: Frame? = nil

	local function hide()
		if shown then
			shown:Destroy()
			shown = nil
		end
	end

	local function show(content: Spec)
		hide()
		local layer = target:FindFirstAncestorWhichIsA("ScreenGui")
		if layer == nil then
			return
		end
		local created = build(content)
		-- In the ScreenGui, so no window or list clips it.
		local corner = target.AbsolutePosition - layer.AbsolutePosition
		local size = target.AbsoluteSize
		created.Position = UDim2.fromOffset(corner.X + size.X + Tokens.Tooltip.Gap, corner.Y + size.Y / 2)
		created.Parent = layer
		shown = created
	end

	target.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			show(spec)
		end
	end)
	target.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			hide()
		end
	end)
	target.SelectionGained:Connect(function()
		show(spec)
	end)
	target.SelectionLost:Connect(hide)
	target:GetPropertyChangedSignal("Visible"):Connect(hide)
	target.Destroying:Connect(hide)

	return function(text: string, seconds: number)
		show({ text = text })
		local mine = shown
		task.delay(seconds, function()
			if shown == mine then
				hide()
			end
		end)
	end
end

return table.freeze(Tooltip)
