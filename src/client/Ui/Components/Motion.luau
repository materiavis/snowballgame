--!strict
-- Tweens of the component set (ADR 0020). Only TweenService moves UI; nothing runs per frame.
-- Windows scale from WindowScale to 1 round their centre. A window at rest always has scale 1,
-- so the 44 px floor of Layout stays exact.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent:WaitForChild("Theme"))

local Times = Theme.Tokens.Motion

type Running = { tweens: { Tween }, rest: UDim2, finish: (() -> ())? }

local Motion = {}

-- Windows that are opening or closing right now. Weak: a destroyed window is forgotten.
local running: { [GuiObject]: Running } = setmetatable({}, { __mode = "k" }) :: any

function Motion.tween(item: Instance, seconds: number, goal: { [string]: any }): Tween
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tween = TweenService:Create(item, info, goal)
	tween:Play()
	return tween
end

-- Turns an object until the returned function is called or the object is destroyed.
function Motion.spin(gui: GuiObject): () -> ()
	gui.Rotation = 0
	local info = TweenInfo.new(Times.SpinPeriod, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1)
	local tween = TweenService:Create(gui, info, { Rotation = 360 })
	tween:Play()
	local connection: RBXScriptConnection? = nil
	local function stop()
		tween:Cancel()
		gui.Rotation = 0
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end
	connection = gui.Destroying:Connect(function()
		tween:Cancel()
	end)
	return stop
end

local function scaleOf(root: GuiObject): UIScale
	local existing = root:FindFirstChild("OpenScale")
	if existing and existing:IsA("UIScale") then
		return existing
	end
	local scale = Instance.new("UIScale")
	scale.Name = "OpenScale"
	scale.Parent = root
	return scale
end

-- Position that keeps the centre where it is while the size is multiplied by `scale`. UIScale
-- works round the anchor point, which is the top left corner for windows.
local function centred(rest: UDim2, size: UDim2, scale: number): UDim2
	local inset = (1 - scale) / 2
	return rest + UDim2.new(size.X.Scale * inset, size.X.Offset * inset, size.Y.Scale * inset, size.Y.Offset * inset)
end

-- Ends a running open or close animation at once: full size, at `rest`, its end action done.
-- Components.applyWindow calls it, so a resize in mid-animation leaves the window in place.
function Motion.settle(root: GuiObject)
	local state = running[root]
	if state == nil then
		return
	end
	running[root] = nil
	for _, tween in state.tweens do
		tween:Cancel()
	end
	scaleOf(root).Scale = 1
	root.Position = state.rest
	if state.finish then
		state.finish()
	end
end

local function animate(root: GuiObject, seconds: number, from: number, to: number, finish: (() -> ())?)
	local scale = scaleOf(root)
	local rest = root.Position
	scale.Scale = from
	root.Position = centred(rest, root.Size, from)
	local direction = if to == 1 then Enum.EasingDirection.Out else Enum.EasingDirection.In
	-- The same curve for both, so the window stays centred on the way.
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, direction)
	local grow = TweenService:Create(scale, info, { Scale = to })
	local move = TweenService:Create(root, info, { Position = centred(rest, root.Size, to) })
	local state: Running = { tweens = { grow, move }, rest = rest, finish = finish }
	running[root] = state
	grow.Completed:Connect(function()
		if running[root] == state then
			Motion.settle(root)
		end
	end)
	grow:Play()
	move:Play()
end

-- Call after the window became visible. It takes input from the first moment.
function Motion.openWindow(root: GuiObject)
	Motion.settle(root)
	root.Interactable = true
	animate(root, Times.WindowOpen, Times.WindowScale, 1, nil)
end

-- `hide` runs when the window is gone, or at once if it is not on screen. A closing window takes
-- no more presses, so a second tap cannot buy twice.
function Motion.closeWindow(root: GuiObject, hide: () -> ())
	Motion.settle(root)
	if not root.Visible then
		hide()
		return
	end
	root.Interactable = false
	animate(root, Times.WindowClose, 1, Times.WindowScale, function()
		root.Interactable = true
		hide()
	end)
end

return table.freeze(Motion)
