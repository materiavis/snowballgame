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
local Hint = require(script:WaitForChild("Hint"))
local Icon = require(script:WaitForChild("Icon"))
local IconButton = require(script:WaitForChild("IconButton"))
local MessageLine = require(script:WaitForChild("MessageLine"))
local Motion = require(script:WaitForChild("Motion"))
local Popup = require(script:WaitForChild("Popup"))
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
export type CurrencyDisplay = CurrencyDisplay.CurrencyDisplay
export type IconButton = IconButton.IconButton
export type ProgressBar = Progress.ProgressBar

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

return table.freeze({
	Badge = Badge,
	Button = Button,
	Card = Card,
	CurrencyDisplay = CurrencyDisplay,
	Hint = Hint,
	Icon = Icon,
	IconButton = IconButton,
	MessageLine = MessageLine,
	Motion = Motion,
	Popup = Popup,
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
	progressBar = Progress.new,
	setProgress = Progress.set,
	-- A hidden window with a title band, a close button and an empty content frame.
	window = WindowFrame.new,
	applyWindow = WindowFrame.apply,
})
