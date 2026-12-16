--!strict
-- The ball size at the top centre (concept 10.2): caption and size, the bar to the zone maximum
-- with that maximum at its end, and the zone name on a red plate that hangs from the panel.
-- Display only: the texts and the share come from the caller.

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))

local Style = Components.Style
local Ui = Theme.Config
local Tokens = Theme.Tokens

export type BallPanel = {
	set: (caption: string, isMax: boolean, size: string) -> (),
	setProgress: (fraction: number?, goal: string) -> (),
	setZone: (name: string) -> (),
	layout: (hud: Layout.HudLayout) -> (),
}

local BallPanel = {}

function BallPanel.new(parent: Instance): BallPanel
	local z = Ui.ZIndex.Hud
	local plate = Style.frame("ZoneName", Theme.Colours.Primary, z - 1) -- behind the panel
	Style.corner(plate, UDim.new(0, Tokens.Radius.Normal))
	Style.stroke(plate, Theme.Colours.Outline, Tokens.Stroke.Normal)
	Style.gradient(plate, Style.Sequence.Header)
	local zone = Style.label("Value", Ui.Text.ZoneNamePlaceholder, Ui.TextSize.Hint, z, { bold = true })
	zone.Parent = plate
	plate.Parent = parent

	local panel = Style.panel("BallSize", z)
	local caption = Style.label("Caption", Ui.Text.BallSize, Ui.TextSize.Hint, z + 1, { bold = true, muted = true })
	caption.TextXAlignment = Enum.TextXAlignment.Left
	caption.Parent = panel
	local value = Style.label("Value", Ui.Text.BallSizePlaceholder, Ui.TextSize.Value, z + 1, {
		display = true,
		autoLocalize = false,
	})
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.Parent = panel
	local bar = Components.progressBar("ZoneProgress")
	bar.value.TextXAlignment = Enum.TextXAlignment.Right -- the goal stands at the end of the bar
	bar.frame.Parent = panel
	panel.Parent = parent

	return table.freeze({
		set = function(captionText: string, isMax: boolean, size: string)
			caption.Text = captionText
			caption.TextColor3 = if isMax then Theme.Max else Theme.TextMuted
			value.Text = size
		end,
		setProgress = function(fraction: number?, goal: string)
			Components.setProgress(bar, fraction, goal)
		end,
		setZone = function(name: string)
			zone.Text = name
		end,
		layout = function(hud: Layout.HudLayout)
			Style.place(panel, hud.ballSize)
			local inner = Layout.ballPanel(hud.ballSize.width, hud.scale, Ui)
			Style.place(caption, inner.caption)
			Style.place(value, inner.value)
			Style.place(bar.frame, inner.bar)
			local padding = Layout.px(Ui.Hud.BallPanel.PaddingX, hud.scale)
			Style.place(
				bar.value,
				{ x = padding, y = 0, width = inner.bar.width - 2 * padding, height = inner.bar.height }
			)
			-- The plate starts behind the panel, so only its lower corners show.
			local r, behind = hud.zoneName, Tokens.Radius.Normal
			Style.place(plate, { x = r.x, y = r.y - behind, width = r.width, height = r.height + behind })
			Style.place(zone, { x = padding, y = behind, width = r.width - 2 * padding, height = r.height })
		end,
	})
end

return table.freeze(BallPanel)
