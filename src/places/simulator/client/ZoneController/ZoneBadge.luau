--!strict
-- The round snow badge with a zone's number, in the teleport list and the unlock window.

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Theme = require(UiFolder:WaitForChild("Theme"))

local Style = Components.Style

export type ZoneBadge = { root: Frame, set: (zone: number) -> () }

local ZoneBadge = {}

function ZoneBadge.new(textSize: number, zIndex: number): ZoneBadge
	local root = Style.frame("Badge", Theme.Colours.Snow, zIndex)
	Style.corner(root, Style.Round)
	Style.gradient(root, Style.Sequence.Snow)
	Style.stroke(root, Theme.Colours.Outline, Theme.Tokens.Stroke.Normal)
	local number = Style.label("Number", "", textSize, zIndex + 1, { display = true, autoLocalize = false })
	number.TextColor3 = Theme.Colours.TextDark
	number.Size = UDim2.fromScale(1, 1)
	number.Parent = root
	return table.freeze({
		root = root,
		set = function(zone: number)
			number.Text = tostring(zone)
		end,
	})
end

return table.freeze(ZoneBadge)
