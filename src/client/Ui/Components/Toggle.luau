--!strict
-- An on/off switch with the word on it, so colour is never the only cue. It shows what it was
-- told with set() and asks for a change through onRequest; it never flips by itself, because the
-- server or the owning controller decides.

local UiFolder = script.Parent.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Motion = require(script.Parent:WaitForChild("Motion"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Toggle = {
	root: TextButton,
	set: (on: boolean) -> (),
	onRequest: (callback: (wanted: boolean) -> ()) -> (),
	-- `button` is Layout.button(): the pressable area keeps the 44 px floor, the track is slimmer.
	layout: (x: number, y: number, button: number, scale: number) -> (),
}

local Toggle = {}

function Toggle.new(name: string, zIndex: number): Toggle
	local config = Tokens.Toggle
	local root = Instance.new("TextButton")
	root.Name = name
	root.Text = ""
	root.Font = Theme.FontBold
	root.TextColor3 = Theme.Text
	root.AutoLocalize = false
	root.AutoButtonColor = false
	root.BackgroundTransparency = 1
	root.BackgroundColor3 = Theme.Surface
	root.BorderSizePixel = 0
	root.ZIndex = zIndex
	Style.selection(root, Style.Round)

	local track = Style.frame("Track", Theme.ProgressTrack, zIndex + 1)
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.Position = UDim2.fromScale(0, 0.5)
	Style.corner(track, Style.Round)
	Style.stroke(track, Theme.Colours.Edge, Tokens.Stroke.Normal)
	track.Parent = root
	local label = Style.label("Label", Tokens.Text.Off, Ui.TextSize.Hint, zIndex + 2, { bold = true })
	label.Parent = track
	local knob = Style.frame("Knob", Theme.Colours.Snow, zIndex + 3)
	knob.AnchorPoint = Vector2.new(0, 0.5)
	Style.corner(knob, Style.Round)
	Style.gradient(knob, Style.Sequence.Snow)
	knob.Parent = track

	local on = false
	local knobSize, inset = config.Knob, config.Inset

	local function render(animated: boolean)
		track.BackgroundColor3 = if on then Theme.Colours.Confirm else Theme.ProgressTrack
		label.Text = if on then Tokens.Text.On else Tokens.Text.Off
		label.TextColor3 = if on then Theme.Text else Theme.TextMuted
		label.Position = UDim2.fromOffset(if on then 2 * inset else knobSize + inset, 0)
		label.Size = UDim2.new(1, -knobSize - 3 * inset, 1, 0)
		local position = if on then UDim2.new(1, -inset - knobSize, 0.5, 0) else UDim2.new(0, inset, 0.5, 0)
		if animated then
			Motion.tween(knob, Tokens.Motion.Toggle, { Position = position })
		else
			knob.Position = position
		end
		root:SetAttribute("On", on)
	end
	render(false)

	return table.freeze({
		root = root,
		set = function(nextOn: boolean)
			if nextOn ~= on then
				on = nextOn
				render(true)
			end
		end,
		onRequest = function(callback: (wanted: boolean) -> ())
			root.Activated:Connect(function()
				callback(not on)
			end)
		end,
		layout = function(x: number, y: number, button: number, scale: number)
			knobSize, inset = Layout.px(config.Knob, scale), Layout.px(config.Inset, scale)
			local width = math.max(button, Layout.px(config.Width, scale))
			Style.place(root, { x = x, y = y, width = width, height = button })
			track.Size = UDim2.new(1, 0, 0, Layout.px(config.TrackHeight, scale))
			knob.Size = UDim2.fromOffset(knobSize, knobSize)
			render(false)
			Style.scaleText(root, scale)
		end,
	})
end

return table.freeze(Toggle)
