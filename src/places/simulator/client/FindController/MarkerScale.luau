--!strict
-- The UI scale for the find plates, which hang in the world. An empty ScreenGui gives the same
-- screen size every other screen uses; it reports only changes.

local UserInputService = game:GetService("UserInputService")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))

local MarkerScale = {}

function MarkerScale.watch(playerGui: Instance, onScale: (scale: number) -> ())
	local gui = Instance.new("ScreenGui")
	gui.Name = "FindMarkerScale"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	local last: number? = nil
	local function measure()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local screen = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
		local scale = Layout.scale(screen, Theme.Config)
		if scale ~= last then
			last = scale
			onScale(scale)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	gui.Parent = playerGui
	measure()
end

return table.freeze(MarkerScale)
