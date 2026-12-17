--!strict
-- The name of an icon button, beside it, while the mouse is over it or the gamepad has it
-- selected. Never on touch: a finger cannot hover. Exists only while it shows.

local UiFolder = script.Parent.Parent
local Placement = require(UiFolder:WaitForChild("Placement"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Spec = {
	text: string,
	key: (() -> string?)?,
	-- Connects `changed` to whatever changes the key, e.g. another input device, and returns a
	-- disconnect function. `hide` true takes the tooltip away (touch has none).
	onKeyChanged: ((changed: (hide: boolean?) -> ()) -> () -> ())?,
	autoLocalize: boolean?, -- false when the text carries a value
}

local Tooltip = {}

local function build(spec: Spec): Frame
	local config = Tokens.Tooltip
	local z = config.ZIndex
	local root = Style.frame("Tooltip", Theme.Colours.Outline, z)
	root.AutomaticSize = Enum.AutomaticSize.X
	root.Size = UDim2.fromOffset(0, config.Height)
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

	text("Label", spec.text, Ui.TextSize.Hint, 1).AutoLocalize = spec.autoLocalize ~= false
	local key = spec.key and spec.key()
	if key then
		local cap = text("Key", key, Ui.TextSize.Caption, 2)
		cap.AutoLocalize = false -- a key name is a symbol
		cap.TextColor3 = Theme.Colours.TextDark
		cap.BackgroundTransparency = 0
		cap.Size = UDim2.fromOffset(config.KeyHeight, config.KeyHeight)
		Style.corner(cap, UDim.new(0, Tokens.Radius.Small))
		if utf8.len(key) ~= 1 then
			-- One letter stands in the middle of a square cap, a longer name needs room beside it.
			local capPadding = Instance.new("UIPadding")
			capPadding.PaddingLeft = UDim.new(0, config.KeyPaddingX)
			capPadding.PaddingRight = UDim.new(0, config.KeyPaddingX)
			capPadding.Parent = cap
		end
	end
	return root
end

-- Returns a function that shows another text at the same place for `seconds`, on every device,
-- e.g. why a tapped button does nothing.
function Tooltip.attach(target: GuiObject, spec: Spec): (text: string, seconds: number, autoLocalize: boolean?) -> ()
	local shown: Frame? = nil
	local isName = false -- shows the name, not a reason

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
		local function place()
			local corner = target.AbsolutePosition - layer.AbsolutePosition
			local size, screen = target.AbsoluteSize, layer.AbsoluteSize
			local spot = Placement.tooltip(
				{ x = corner.X, y = corner.Y, width = size.X, height = size.Y },
				created.AbsoluteSize.X,
				Tokens.Tooltip.Height,
				{ width = screen.X, height = screen.Y },
				Tokens.Tooltip.Gap,
				Ui.Gap
			)
			created.AnchorPoint = Vector2.new(spot.anchor, 0)
			created.Position = UDim2.fromOffset(spot.x, spot.y)
		end
		place()
		-- Its width follows the (translated) text and is only known once Roblox has laid it out.
		created:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		created.Parent = layer
		shown = created
		isName = content == spec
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
	if spec.onKeyChanged then
		target.Destroying:Connect(spec.onKeyChanged(function(gone: boolean?)
			if shown and isName then
				if gone then
					hide()
				else
					show(spec)
				end
			end
		end))
	end

	return function(text: string, seconds: number, autoLocalize: boolean?)
		show({ text = text, autoLocalize = autoLocalize })
		local mine = shown
		task.delay(seconds, function()
			if shown == mine then
				hide()
			end
		end)
	end
end

return table.freeze(Tooltip)
