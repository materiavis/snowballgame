--!strict
-- A vertical scrolling list in the theme's look (finding F6: no default scrollbar). The caller
-- places its rows, as wide as ScrollArea.contentWidth, and sets CanvasSize in pixels.

local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Style = require(script.Parent:WaitForChild("Style"))

-- The straight middle piece for all three parts: a flat bar instead of Roblox's default ends.
local BAR_IMAGE = "rbxasset://textures/ui/Scroll/scroll-middle.png"

local ScrollArea = {}

-- Width of the bar and the free space between rows and bar, in pixels (not scaled).
ScrollArea.BAR = Theme.Tokens.Scroll.Thickness
ScrollArea.GAP = Theme.Tokens.Scroll.Gap

-- How wide the rows may be in an area of `width` x `height`: all of it while the rows fit, because
-- there is no bar then, else up to the gap before the bar.
function ScrollArea.contentWidth(width: number, height: number, canvasHeight: number): number
	if canvasHeight <= height then
		return width
	end
	return math.max(0, width - ScrollArea.BAR - ScrollArea.GAP)
end

function ScrollArea.new(name: string, zIndex: number): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.BackgroundTransparency = 1
	scroll.BackgroundColor3 = Theme.Surface
	scroll.BorderSizePixel = 0
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollBarThickness = ScrollArea.BAR
	scroll.ScrollBarImageColor3 = Theme.Colours.ScrollThumb
	scroll.TopImage = BAR_IMAGE
	scroll.MidImage = BAR_IMAGE
	scroll.BottomImage = BAR_IMAGE
	scroll.Selectable = false -- gamepad selection goes to the rows
	scroll.ZIndex = zIndex

	-- The rail the thumb runs on. Roblox has none, so it is a line as long as the whole canvas: it
	-- scrolls along and looks still. Only there while the list is longer than its area.
	local rail = Style.frame("Rail", Theme.Colours.Outline, zIndex)
	rail.AnchorPoint = Vector2.new(0.5, 0)
	rail.Position = UDim2.new(1, -ScrollArea.BAR / 2, 0, 0)
	rail.Visible = false
	rail.Parent = scroll
	local function placeRail()
		local length = scroll.CanvasSize.Y.Offset
		rail.Visible = length > scroll.AbsoluteSize.Y
		rail.Size = UDim2.fromOffset(Theme.Tokens.Scroll.Rail, length)
	end
	scroll:GetPropertyChangedSignal("CanvasSize"):Connect(placeRail)
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeRail)
	return scroll
end

return table.freeze(ScrollArea)
