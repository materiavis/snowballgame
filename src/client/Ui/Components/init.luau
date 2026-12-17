--!strict
-- The UI component set (ADR 0008: plain Instances, no framework; ADR 0020: the parts and their
-- states). Positions and sizes come from Layout, the look from Theme, texts from the callers.
--
-- Two layers: the modules (Components.Button, Components.Card ...) are for new and reworked
-- screens. The functions are the builders every screen used before #196; they keep their
-- signatures and take their look from the same modules.

local UiFolder = script.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Badge = require(script:WaitForChild("Badge"))
local Button = require(script:WaitForChild("Button"))
local Card = require(script:WaitForChild("Card"))
local CurrencyDisplay = require(script:WaitForChild("CurrencyDisplay"))
local Icon = require(script:WaitForChild("Icon"))
local IconButton = require(script:WaitForChild("IconButton"))
local MessageLine = require(script:WaitForChild("MessageLine"))
local Motion = require(script:WaitForChild("Motion"))
local Progress = require(script:WaitForChild("Progress"))
local Request = require(script:WaitForChild("Request"))
local ScrollArea = require(script:WaitForChild("ScrollArea"))
local StatePanel = require(script:WaitForChild("StatePanel"))
local Style = require(script:WaitForChild("Style"))
local Tabs = require(script:WaitForChild("Tabs"))
local Toggle = require(script:WaitForChild("Toggle"))
local Tooltip = require(script:WaitForChild("Tooltip"))
local WindowFrame = require(script:WaitForChild("Window"))

type Rect = Layout.Rect

export type Window = WindowFrame.Window
export type ProgressBar = Progress.ProgressBar
export type ValuePanel = { frame: Frame, caption: TextLabel, value: TextLabel }

local Ui = Theme.Config

-- A text button whose text and colours the caller owns. New screens use Components.Button, which
-- also has the waiting, disabled and selected states.
local function button(name: string, text: string, zIndex: number, brand: boolean?): TextButton
	local result = Instance.new("TextButton")
	result.Name = name
	result.Text = text
	result.Font = Theme.FontBold
	result.TextColor3 = Theme.Text
	result.BackgroundColor3 = if brand then Theme.Brand else Theme.SurfaceRaised
	result.ZIndex = zIndex
	Style.fitText(result, Ui.TextSize.Button)
	Button.dress(result, UDim.new(0, Theme.Tokens.Radius.Normal), { fixedColours = true })
	return result
end

-- A HUD panel with a small caption over a value, e.g. "Coins" over "1.2K". The value label is
-- not auto-translated (ADR 0008 "Text").
local function valuePanel(name: string, caption: string): ValuePanel
	local z = Ui.ZIndex.Hud
	local frame = Style.panel(name, z)
	local captionLabel = Style.label("Caption", caption, Ui.TextSize.Caption, z + 1, { muted = true })
	captionLabel.Parent = frame
	local valueLabel = Style.label("Value", Ui.Text.Missing, Ui.TextSize.Value, z + 1, {
		display = true,
		autoLocalize = false,
	})
	valueLabel.Parent = frame
	return { frame = frame, caption = captionLabel, value = valueLabel }
end

local function placeValuePanel(panel: ValuePanel, r: Rect, padding: number)
	Style.place(panel.frame, r)
	local inner = r.height - 2 * padding
	local captionH = math.floor(inner * Ui.Hud.CaptionFraction)
	Style.place(panel.caption, { x = padding, y = padding, width = r.width - 2 * padding, height = captionH })
	Style.place(panel.value, {
		x = padding,
		y = padding + captionH,
		width = r.width - 2 * padding,
		height = inner - captionH,
	})
end

-- The centre pop-up label (#90): hidden, above the HUD and below windows. It is not Active,
-- so taps go through to whatever is under it.
local function popup(name: string): TextLabel
	local label = Style.label(name, "", Ui.TextSize.Popup, Ui.ZIndex.Popup, { display = true })
	label.BackgroundTransparency = Ui.PanelTransparency
	label.Active = false
	label.Visible = false
	Style.corner(label, Style.Round)
	Style.stroke(label, Theme.Colours.Snow, Theme.Tokens.Stroke.Strong)
	return label
end

return table.freeze({
	Badge = Badge,
	Button = Button,
	Card = Card,
	CurrencyDisplay = CurrencyDisplay,
	Icon = Icon,
	IconButton = IconButton,
	MessageLine = MessageLine,
	Motion = Motion,
	Request = Request,
	ScrollArea = ScrollArea,
	StatePanel = StatePanel,
	Style = Style,
	Tabs = Tabs,
	Toggle = Toggle,
	Tooltip = Tooltip,

	place = Style.place,
	-- Rescales every fitted text below root to the current layout scale.
	scaleText = Style.scaleText,
	panel = Style.panel,
	-- autoLocalize false for numbers, so translation never touches a changing value.
	label = Style.label,
	button = button,
	valuePanel = valuePanel,
	placeValuePanel = placeValuePanel,
	progressBar = Progress.new,
	setProgress = Progress.set,
	popup = popup,
	-- A hidden window with a title band, a close button and an empty content frame.
	window = WindowFrame.new,
	applyWindow = WindowFrame.apply,
})
