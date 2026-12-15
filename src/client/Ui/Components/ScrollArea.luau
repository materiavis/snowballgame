--!strict
-- A vertical scrolling list in the theme's look (finding F6: no default scrollbar). The caller
-- places its rows and sets CanvasSize, like with a plain ScrollingFrame.

local Theme = require(script.Parent.Parent:WaitForChild("Theme"))

-- The straight middle piece for all three parts: a flat bar instead of Roblox's default ends.
local BAR_IMAGE = "rbxasset://textures/ui/Scroll/scroll-middle.png"

local ScrollArea = {}

-- Width the bar takes from the content, in pixels (not scaled).
ScrollArea.BAR = Theme.Tokens.Scroll.Thickness

function ScrollArea.new(name: string, zIndex: number): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.BackgroundTransparency = 1
	scroll.BackgroundColor3 = Theme.Surface
	scroll.BorderSizePixel = 0
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollBarThickness = ScrollArea.BAR
	scroll.ScrollBarImageColor3 = Theme.Colours.Edge
	scroll.TopImage = BAR_IMAGE
	scroll.MidImage = BAR_IMAGE
	scroll.BottomImage = BAR_IMAGE
	scroll.Selectable = false -- gamepad selection goes to the rows
	scroll.ZIndex = zIndex
	return scroll
end

return table.freeze(ScrollArea)
