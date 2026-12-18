--!strict
-- The load hint of the Simulator HUD and its place (ADR 0020 "Simulator HUD"). It stands in the top
-- row. An open window that covers that place takes it over if it shows an error itself (its
-- StatePanel says so, or its message line has the same sentence). If not, the hint moves beside the window, where the pop-ups are; while one
-- of those shows, the hint makes room. While PopupController has a message, e.g. of a travel, the hint
-- is gone: "Trying again…" and "Back to the Lobby…" would contradict each other. Display only: the text comes from the caller.

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local PopupShape = require(UiFolder:WaitForChild("PopupShape"))
local Theme = require(UiFolder:WaitForChild("Theme"))

local Ui = Theme.Config

export type LoadHint = {
	set: (text: string?) -> (),
	layout: (screen: Layout.Screen, hud: Layout.HudLayout, parts: { Layout.Rect }) -> (),
	-- The root of the window on top, or nil for none.
	setWindow: (window: Instance?) -> (),
	-- Whether PopupController has a message.
	setMessage: (hasMessage: boolean) -> (),
	-- Looks at the window and the pop-up again.
	refresh: () -> (),
}

local LoadHint = {}

-- `text` is the hint's own sentence.
local function showsError(window: Instance, text: string?): boolean
	for _, item in window:GetDescendants() do
		if not item:IsA("GuiObject") or not item.Visible then
			continue
		end
		local kind = item:GetAttribute("Kind")
		if kind == "Error" then
			return true
		end
		local message = if kind == "Warning" then item:FindFirstChild("Message") else nil
		if message and message:IsA("TextLabel") and message.Text == text then
			return true
		end
	end
	return false
end

-- `popup` is the HUD's pop-up.
function LoadHint.new(parent: Instance, popup: GuiObject): LoadHint
	local hint = Components.Hint.new("LoadHint", Ui.ZIndex.Hud)
	hint.root.Parent = parent
	local window: Instance? = nil
	local hasMessage = false
	local shown: string? = nil
	local scale = 1
	local home: Layout.Rect? = nil
	local beside: Layout.Rect? = nil -- nil where no window covers the home place

	local function refresh()
		if home == nil then
			return
		end
		local current = window
		if current and beside then
			hint.setCovered(hasMessage or popup.Visible or showsError(current, shown))
			hint.layout(beside, scale)
		else
			hint.setCovered(hasMessage)
			hint.layout(home, scale)
		end
	end
	popup:GetPropertyChangedSignal("Visible"):Connect(refresh)

	return table.freeze({
		set = function(text: string?)
			shown = text
			hint.set(text)
			refresh()
		end,
		layout = function(screen: Layout.Screen, hud: Layout.HudLayout, parts: { Layout.Rect })
			home, scale = hud.hint, hud.scale
			beside = nil
			if Layout.overlaps(hud.hint, Layout.window(screen, Ui).rect) then
				local space = Layout.popup(screen, Ui, parts, true)
				local width = math.min(space.rect.width, hud.hint.width)
				local x = PopupShape.left(space.rect, space.centre, width)
				beside = { x = x, y = space.rect.y, width = width, height = math.min(space.rect.height, hud.button) }
			end
			refresh()
		end,
		setWindow = function(next: Instance?)
			window = next
			refresh()
		end,
		setMessage = function(present: boolean)
			hasMessage = present
			refresh()
		end,
		refresh = refresh,
	})
end

return table.freeze(LoadHint)
