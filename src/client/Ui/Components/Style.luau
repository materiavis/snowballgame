--!strict
-- Look helpers every component uses: corner, stroke, gradients, fitted text, placing. Values come
-- from Theme only, so no component leaves a Roblox default (ADR 0020).

local UiFolder = script.Parent.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))

type Rect = Layout.Rect

local Ui = Theme.Config
local Tokens = Theme.Tokens
local Gradient = Tokens.Gradient

local Style = {}

local function grey(value: number): Color3
	return Color3.new(value, value, value)
end

-- A vertical gradient that keeps the colour at the top and darkens it to `bottom`.
local function fade(top: number, bottom: number): ColorSequence
	return ColorSequence.new(grey(top), grey(bottom))
end

-- Snow shades to ice blue instead of grey, so the face under it has to be Colours.Snow.
local function snow(hold: number, fadeEnd: number): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colours.Snow),
		ColorSequenceKeypoint.new(hold, Theme.Colours.Snow),
		ColorSequenceKeypoint.new(fadeEnd, Theme.Colours.Ice),
		ColorSequenceKeypoint.new(1, Theme.Colours.Ice),
	})
end

local LIP = ColorSequence.new({
	ColorSequenceKeypoint.new(0, grey(1)),
	ColorSequenceKeypoint.new(1 - Gradient.LipFraction - 0.01, grey(Gradient.ButtonBottom)),
	ColorSequenceKeypoint.new(1 - Gradient.LipFraction, grey(Gradient.Lip)),
	ColorSequenceKeypoint.new(1, grey(Gradient.Lip)),
})

Style.Sequence = table.freeze({
	Panel = fade(1, Gradient.PanelBottom),
	Lip = LIP,
	Pressed = fade(Gradient.PressedTop, Gradient.ButtonBottom),
	Header = fade(1, Gradient.HeaderBottom),
	Snow = snow(Gradient.SnowHold, 0.99),
	SnowLip = snow(1 - Gradient.LipFraction - 0.01, 1 - Gradient.LipFraction),
	SnowPressed = ColorSequence.new(Theme.Colours.Ice, Theme.Colours.Snow),
	Progress = fade(1, Gradient.ProgressBottom),
	Plain = fade(1, 1),
})

function Style.corner(gui: GuiObject, radius: UDim): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = gui
	return corner
end

-- Half the short side: pills and circles.
Style.Round = UDim.new(0.5, 0)

function Style.stroke(gui: GuiObject, colour: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = colour
	stroke.Thickness = thickness
	stroke.Parent = gui
	return stroke
end

function Style.gradient(gui: GuiObject, sequence: ColorSequence): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90 -- top to bottom
	gradient.Color = sequence
	gradient.Parent = gui
	return gradient
end

-- The dark outline that keeps text readable straight over the 3D world.
function Style.worldText(label: TextLabel)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Color = Theme.Colours.Outline
	stroke.Thickness = Tokens.Stroke.Strong
	stroke.Parent = label
end

-- A frame that never takes input: clicks go through to the world or the button under it.
function Style.frame(name: string, colour: Color3?, zIndex: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.ZIndex = zIndex
	if colour then
		frame.BackgroundColor3 = colour
	else
		frame.BackgroundTransparency = 1
	end
	return frame
end

-- Text that shrinks to fit (translated strings can be longer) but never grows past its size.
function Style.fitText(label: TextLabel | TextButton, baseSize: number)
	label.TextScaled = true
	label.TextWrapped = true
	label:SetAttribute("BaseTextSize", baseSize)
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = baseSize
	constraint.Parent = label
end

-- Rescales every fitted text below root to the current layout scale.
function Style.scaleText(root: Instance, scale: number)
	for _, item in root:GetDescendants() do
		if item:IsA("UITextSizeConstraint") and item.Parent then
			local base = item.Parent:GetAttribute("BaseTextSize")
			if type(base) == "number" then
				item.MaxTextSize = Layout.px(base, scale)
			end
		end
	end
end

function Style.place(gui: GuiObject, r: Rect)
	gui.Position = UDim2.fromOffset(r.x, r.y)
	gui.Size = UDim2.fromOffset(r.width, r.height)
end

export type LabelOptions = {
	bold: boolean?,
	display: boolean?, -- titles and numbers; wins over bold
	muted: boolean?,
	-- False for numbers, so translation never touches a changing value.
	autoLocalize: boolean?,
}

function Style.label(name: string, text: string, textSize: number, zIndex: number, options: LabelOptions?): TextLabel
	local opts: LabelOptions = options or {}
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.BackgroundTransparency = 1
	-- Seen only where a caller makes the background visible.
	label.BackgroundColor3 = Theme.Surface
	label.BorderSizePixel = 0
	label.Font = if opts.display then Theme.FontDisplay elseif opts.bold then Theme.FontBold else Theme.FontRegular
	label.TextColor3 = if opts.muted then Theme.TextMuted else Theme.Text
	label.AutoLocalize = opts.autoLocalize ~= false
	label.ZIndex = zIndex
	Style.fitText(label, textSize)
	return label
end

-- An unseen label in the display font that measures a text on one line (TextBounds). Its owner sets
-- Text and TextSize. It stays Visible: what is hidden may not be measured.
function Style.ruler(name: string): TextLabel
	local ruler = Instance.new("TextLabel")
	ruler.Name = name
	ruler.Text = ""
	ruler.Font = Theme.FontDisplay
	ruler.TextColor3 = Theme.Text
	ruler.TextTransparency = 1
	ruler.BackgroundColor3 = Theme.Surface
	ruler.BackgroundTransparency = 1
	ruler.BorderSizePixel = 0
	return ruler
end

-- The ring round whatever the gamepad has selected. One per button, so it follows its corner.
function Style.selection(button: GuiObject, radius: UDim)
	local focus = Tokens.Stroke.Focus
	local ring = Instance.new("Frame")
	ring.Name = "Selection"
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.Position = UDim2.fromOffset(-focus, -focus)
	ring.Size = UDim2.new(1, 2 * focus, 1, 2 * focus)
	Style.corner(ring, if radius.Scale > 0 then radius else UDim.new(0, radius.Offset + focus))
	Style.stroke(ring, Theme.Colours.Select, focus)
	button.SelectionImageObject = ring
end

function Style.panel(name: string, zIndex: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = Theme.Surface
	frame.BackgroundTransparency = Ui.PanelTransparency
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex
	Style.corner(frame, UDim.new(0, Tokens.Radius.Normal))
	Style.stroke(frame, Theme.Colours.Outline, Tokens.Stroke.Normal)
	Style.gradient(frame, Style.Sequence.Panel)
	return frame
end

return table.freeze(Style)
