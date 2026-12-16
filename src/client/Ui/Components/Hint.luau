--!strict
-- A standing message of the HUD, e.g. "Progress not loaded. Trying again…": a panel with a warning
-- sign, so its colour is never the only cue. Orange like every other message about something that
-- did not work. Takes no input.

local UiFolder = script.Parent.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local MessageLine = require(script.Parent:WaitForChild("MessageLine"))
local Style = require(script.Parent:WaitForChild("Style"))

export type Hint = {
	root: Frame,
	-- nil hides it.
	set: (text: string?) -> (),
	-- Hides it while something else, e.g. a window, takes its place. The text stays set.
	setCovered: (covered: boolean) -> (),
	layout: (rect: Layout.Rect, scale: number) -> (),
}

local Hint = {}

function Hint.new(name: string, zIndex: number): Hint
	local root = Style.panel(name, zIndex)
	root.Active = false
	root.Visible = false
	local stroke = root:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color = Theme.Colours.Warning
	local line = MessageLine.new("Line", zIndex + 1)
	line.root.Parent = root

	local hasText, isCovered = false, false
	local function show()
		root.Visible = hasText and not isCovered
	end

	return table.freeze({
		root = root,
		set = function(text: string?)
			hasText = text ~= nil
			if text then
				line.show("Warning", text)
			else
				line.hide()
			end
			show()
		end,
		setCovered = function(covered: boolean)
			isCovered = covered
			show()
		end,
		layout = function(rect: Layout.Rect, scale: number)
			Style.place(root, rect)
			local x = Layout.px(Theme.Tokens.Message.PaddingX, scale)
			local y = Layout.px(Theme.Tokens.Message.PaddingY, scale)
			line.layout(x, y, math.max(0, rect.width - 2 * x), math.max(0, rect.height - 2 * y), scale)
		end,
	})
end

return table.freeze(Hint)
