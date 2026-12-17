--!strict
-- A bar with a fill and its value as text on top (#90), so the fill is never the only cue.

local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config

export type ProgressBar = { frame: Frame, fill: Frame, value: TextLabel }

local Progress = {}

function Progress.new(name: string): ProgressBar
	local z = Ui.ZIndex.Hud
	local frame = Style.frame(name, Theme.ProgressTrack, z)
	frame.ClipsDescendants = true
	Style.corner(frame, Style.Round)
	Style.stroke(frame, Theme.Colours.Outline, Theme.Tokens.Stroke.Normal)

	local fill = Style.frame("Fill", Theme.ProgressFill, z + 1)
	fill.Size = UDim2.fromScale(0, 1)
	Style.corner(fill, Style.Round)
	Style.gradient(fill, Style.Sequence.Progress)
	fill.Parent = frame

	local value = Style.label("Value", Ui.Text.ProgressPlaceholder, Ui.TextSize.Caption, z + 2, {
		bold = true,
		autoLocalize = false,
	})
	value.Size = UDim2.fromScale(1, 1)
	value.Parent = frame
	return { frame = frame, fill = fill, value = value }
end

-- fraction 0..1, or nil for an empty bar. A full bar turns green; its text says so as well.
function Progress.set(bar: ProgressBar, fraction: number?, text: string)
	local share = math.clamp(fraction or 0, 0, 1)
	bar.fill.Size = UDim2.fromScale(share, 1)
	bar.fill.BackgroundColor3 = if share >= 1 then Theme.Colours.Confirm else Theme.ProgressFill
	bar.value.Text = text
end

return table.freeze(Progress)
