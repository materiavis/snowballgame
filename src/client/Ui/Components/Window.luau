--!strict
-- A window (concept 10.2): red title band with a cap of snow, a white close button and an empty
-- content frame. Built from Frames, so it needs no uploaded image. Opening and closing is
-- animated by MenuController through Motion; callers only set root.Visible in setOpen.

local UiFolder = script.Parent.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Button = require(script.Parent:WaitForChild("Button"))
local HeaderLine = require(script.Parent:WaitForChild("HeaderLine"))
local Motion = require(script.Parent:WaitForChild("Motion"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Window = {
	root: Frame,
	title: TextLabel,
	close: TextButton,
	content: Frame,
	-- An optional second line under the title: a text, or values with their icons, e.g.
	-- { { icon = "Check", text = "2/3" } }. nil removes it. The content box stays the same.
	setLine: (line: (string | { Chip })?) -> (),
	-- For Window.apply only.
	placeTitle: (box: TitleBox?) -> (),
}
export type Chip = HeaderLine.Chip
type TitleBox = { x: number, y: number, width: number, height: number, scale: number }

local Window = {}

local function placePart(parent: Instance?, name: string, r: Layout.Rect)
	local item = parent and parent:FindFirstChild(name)
	if item and item:IsA("GuiObject") then
		Style.place(item, r)
	end
end

local function closeButton(zIndex: number): TextButton
	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Text = ""
	close.Font = Theme.FontDisplay
	close.TextColor3 = Theme.Brand
	close.BackgroundColor3 = Theme.Colours.Snow
	close.ZIndex = zIndex
	Button.dress(close, Style.Round, { fixedColours = true, snow = true })
	for index, rotation in { 45, -45 } do
		local arm = Style.frame(`Cross{index}`, Theme.Brand, zIndex + 1)
		arm.AnchorPoint = Vector2.new(0.5, 0.5)
		arm.Position = UDim2.fromScale(0.5, 0.48)
		arm.Rotation = rotation
		Style.corner(arm, Style.Round)
		arm.Parent = close
	end
	return close
end

-- A hidden window. root.Active keeps clicks on it from falling through to the world, and the
-- selection group keeps gamepad navigation inside it.
function Window.new(name: string, titleText: string): Window
	local z = Ui.ZIndex.Window
	local radius = UDim.new(0, Tokens.Radius.Window)
	local root = Style.frame(name, Theme.Surface, z)
	root.Visible = false
	root.Active = true
	root.SelectionGroup = true
	root.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	root.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
	root.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
	root.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	Style.corner(root, radius)
	Style.stroke(root, Theme.Colours.Outline, Tokens.Stroke.Strong)

	-- The band is taller than the title by one corner radius; HeaderBase covers that rest, so the
	-- band is round at the top and straight at the bottom.
	local header = Style.frame("Header", Theme.Colours.Primary, z + 1)
	Style.corner(header, radius)
	Style.gradient(header, Style.Sequence.Header)
	header.Parent = root
	Style.frame("HeaderBase", Theme.Surface, z + 2).Parent = root
	Style.frame("HeaderLine", Theme.Colours.Outline, z + 3).Parent = root

	local cap = Style.frame("SnowCap", nil, z + 3)
	cap.Parent = root
	for index in Tokens.Window.Drips do
		local drip = Style.frame(`Drip{index}`, Theme.Colours.Snow, z + 3)
		Style.corner(drip, Style.Round)
		Style.gradient(drip, Style.Sequence.Snow)
		drip.Parent = cap
	end
	local bar = Style.frame("Bar", Theme.Colours.Snow, z + 4)
	bar.Size = UDim2.fromScale(1, 1)
	Style.corner(bar, Style.Round)
	bar.Parent = cap

	local title = Style.label("Title", titleText, Ui.TextSize.Title, z + 5, { display = true })
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = root

	local close = closeButton(z + 6)
	close.Parent = root

	local content = Style.frame("Content", nil, z + 3)
	content.ClipsDescendants = true
	content.Parent = root

	local line = HeaderLine.new(z + 5)
	line.root.Parent = root

	-- Title, second line and drips share the band, so they are placed together.
	local box: TitleBox? = nil
	local function placeTitle(nextBox: TitleBox?)
		box = nextBox or box
		if box == nil then
			return -- no layout yet
		end
		local config = Tokens.Window
		local withLine = line.root.Visible
		local titleHeight = if withLine then math.floor(box.height * config.TitleShare) else box.height
		Style.place(title, { x = box.x, y = box.y, width = box.width, height = titleHeight })
		Style.place(line.root, {
			x = box.x,
			y = box.y + titleHeight,
			width = box.width,
			height = box.height - titleHeight,
		})
		local capWidth = cap.Size.X.Offset
		for index, drip in config.Drips do
			local height = if withLine then math.min(drip[3], config.DripMaxWithLine) else drip[3]
			placePart(cap, `Drip{index}`, {
				x = math.floor(drip[1] * capWidth),
				y = Layout.px(config.DripTop, box.scale),
				width = math.floor(drip[2] * capWidth),
				height = Layout.px(height, box.scale),
			})
		end
	end

	return {
		root = root,
		title = title,
		close = close,
		content = content,
		setLine = function(nextLine: (string | { Chip })?)
			line.set(nextLine)
			placeTitle(nil)
		end,
		placeTitle = placeTitle,
	}
end

-- Positions a window and its parts from Layout.window(). The close button keeps the full 44 px
-- floor because closeSize comes from Layout.button(). The content box is
-- (width - 2 * padding) x (height - titleHeight - 2 * padding).
function Window.apply(window: Window, layout: Layout.WindowLayout, scale: number)
	local r = layout.rect
	local p = layout.padding
	local closeSize = layout.closeSize
	local config = Tokens.Window
	local root = window.root
	Motion.settle(root)
	Style.place(root, r)

	local radius = Tokens.Radius.Window
	local band = layout.titleHeight
	placePart(root, "Header", { x = 0, y = 0, width = r.width, height = band + radius })
	placePart(root, "HeaderBase", { x = 0, y = band, width = r.width, height = radius })
	placePart(root, "HeaderLine", { x = 0, y = band, width = r.width, height = Tokens.Stroke.Normal })

	local overhang = Layout.px(config.CapOverhang, scale)
	local capWidth = r.width + 2 * overhang
	placePart(root, "SnowCap", {
		x = -overhang,
		y = Layout.px(config.CapTop, scale),
		width = capWidth,
		height = Layout.px(config.CapHeight, scale),
	})
	-- Centred in the band; the title sits a little lower, clear of the snow.
	local top = math.floor(p / 2)
	Style.place(window.close, { x = r.width - top - closeSize, y = top, width = closeSize, height = closeSize })
	for index = 1, 2 do
		local arm = window.close:FindFirstChild(`Cross{index}`)
		if arm and arm:IsA("GuiObject") then
			arm.Size = UDim2.new(config.CloseCrossLength, 0, 0, Layout.px(config.CloseCrossThickness, scale))
		end
	end
	window.placeTitle({
		x = p,
		y = p,
		width = math.max(0, r.width - 2 * p - top - closeSize),
		height = closeSize,
		scale = scale,
	})
	Style.place(window.content, {
		x = p,
		y = band + p,
		width = math.max(0, r.width - 2 * p),
		height = math.max(0, r.height - band - 2 * p),
	})
	Style.scaleText(root, scale)
end

return table.freeze(Window)
