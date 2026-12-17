--!strict
-- "New" marker at the top right corner of a button: a dot, or a number up to "99+". The caller
-- clears it once the player has opened the content.

local UiFolder = script.Parent.Parent
local DisplayMath = require(UiFolder:WaitForChild("DisplayMath"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Style = require(script.Parent:WaitForChild("Style"))

local Tokens = Theme.Tokens

export type Badge = {
	root: Frame,
	-- nil, false or 0 hides it, true is a dot.
	set: (value: (number | boolean)?) -> (),
}

local Badge = {}

function Badge.new(parent: GuiObject, zIndex: number): Badge
	local config = Tokens.Badge
	local root = Style.frame("Badge", Theme.Colours.Primary, zIndex)
	root.AnchorPoint = Vector2.new(1, 0)
	root.Position = UDim2.new(1, config.Overhang, 0, -config.Overhang)
	root.Visible = false
	Style.corner(root, Style.Round)
	Style.stroke(root, Theme.Colours.Snow, Tokens.Stroke.Normal)

	local label = Style.label("Count", "", Theme.Config.TextSize.Caption, zIndex + 1, {
		bold = true,
		autoLocalize = false,
	})
	label.Size = UDim2.fromScale(1, 1)
	label.Parent = root
	root.Parent = parent

	return table.freeze({
		root = root,
		set = function(value: (number | boolean)?)
			local visible, text = DisplayMath.badge(value, config.Max)
			root.Visible = visible
			label.Text = text
			-- Wider for longer numbers, round for a dot and one digit.
			local height = if text == "" then config.Dot else config.Height
			root.Size = UDim2.fromOffset(height + math.max(0, #text - 1) * config.DigitWidth, height)
		end,
	})
end

return table.freeze(Badge)
