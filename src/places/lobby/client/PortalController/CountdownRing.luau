--!strict
-- The countdown of a portal as a ring that empties clockwise from its end, with the seconds in it
-- (concept 7.1, ADR 0024). It draws only: the caller says how much time is left.
--
-- The ring is two halves, each clipped to its side. In each half a gradient with a hard edge shows
-- one half of the circle, and one linear tween turns that edge. So a countdown costs two tweens and
-- three text changes, and no code runs per frame. The gradient turns, not the frame, because a
-- turned object is not clipped.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local LobbyConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Lobby")) :: any
local PortalText = require(script.Parent:WaitForChild("PortalText"))

export type CountdownRing = {
	root: Frame,
	place: (rect: { x: number, y: number, width: number, height: number }, scale: number) -> (),
	-- Shows `left` of `total` seconds and runs down to 0 by itself. Calling it again restarts it.
	start: (left: number, total: number) -> (),
	stop: () -> (),
}

type Half = { clip: Frame, gradient: UIGradient }

local config = LobbyConfig.Display.Countdown
local Style = Components.Style
local HALF = 180 -- degrees

-- Opaque up to the middle, nothing after it.
local EDGE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.499, 0),
	NumberSequenceKeypoint.new(0.501, 1),
	NumberSequenceKeypoint.new(1, 1),
})

local CountdownRing = {}

function CountdownRing.new(name: string, zIndex: number): CountdownRing
	local root = Style.frame(name, nil, zIndex)
	root.Visible = false

	local disc = Style.frame("Disc", Theme.Surface, zIndex)
	disc.BackgroundTransparency = Theme.Config.PanelTransparency
	disc.Size = UDim2.fromScale(1, 1)
	Style.corner(disc, Style.Round)
	Style.stroke(disc, Theme.Colours.Outline, Theme.Tokens.Stroke.Normal)
	disc.Parent = root

	local strokes: { UIStroke } = {}
	local function circle(circleName: string, parent: Instance, colour: Color3, layer: number): (Frame, UIStroke)
		local frame = Style.frame(circleName, nil, layer)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		Style.corner(frame, Style.Round)
		local stroke = Style.stroke(frame, colour, 1)
		table.insert(strokes, stroke)
		frame.Parent = parent
		return frame, stroke
	end
	local track = circle("Track", root, Theme.ProgressTrack, zIndex + 1)
	track.Position = UDim2.fromScale(0.5, 0.5)
	track.Size = UDim2.fromScale(config.Ring, config.Ring)

	-- `side` is 0 for the left half, 1 for the right one.
	local function half(halfName: string, side: number): Half
		local clip = Style.frame(halfName, nil, zIndex + 2)
		clip.ClipsDescendants = true
		clip.Position = UDim2.fromScale(side / 2, 0)
		clip.Size = UDim2.fromScale(0.5, 1)
		clip.Parent = root
		local frame, stroke = circle("Ring", clip, Theme.Colours.Snow, zIndex + 2)
		frame.Position = UDim2.fromScale(1 - side, 0.5) -- the middle of the whole ring
		frame.Size = UDim2.fromScale(2 * config.Ring, config.Ring)
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = EDGE
		gradient.Parent = stroke
		return { clip = clip, gradient = gradient }
	end
	-- The time left runs clockwise from the top: first the left half empties, then the right one.
	local left, right = half("Left", 0), half("Right", 1)

	local number = Style.label("Seconds", "", config.NumberSize, zIndex + 3, { display = true, autoLocalize = false })
	number.AnchorPoint = Vector2.new(0.5, 0.5)
	number.Position = UDim2.fromScale(0.5, 0.5)
	number.Size = UDim2.fromScale(config.Ring, config.NumberHeight)
	number.Parent = root

	local token = 0
	local running: Tween? = nil

	local function cancel()
		token += 1
		local tween = running
		running = nil
		if tween then
			tween:Cancel()
		end
	end

	local function turn(part: Half, to: number, seconds: number, after: (() -> ())?)
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
		local tween = TweenService:Create(part.gradient, info, { Rotation = to })
		running = tween
		local mine = token
		tween.Completed:Connect(function(state: Enum.PlaybackState)
			if mine == token and state == Enum.PlaybackState.Completed then
				part.clip.Visible = false -- an empty half could still show a hairline
				if after then
					after()
				end
			end
		end)
		tween:Play()
	end

	local function start(seconds: number, total: number)
		cancel()
		local mine = token
		local time = math.clamp(seconds, 0, total)
		local degrees = 2 * HALF * time / total -- still white
		left.gradient.Rotation = math.max(degrees, HALF) - 2 * HALF
		right.gradient.Rotation = math.min(degrees, HALF)
		left.clip.Visible = degrees > HALF
		right.clip.Visible = true
		local halfTime = total / 2
		local function empty(rest: number)
			turn(right, 0, rest)
		end
		if time > halfTime then
			turn(left, -HALF, time - halfTime, function()
				empty(halfTime)
			end)
		else
			empty(time)
		end

		local shown = math.max(1, PortalText.secondsShown(time, 0))
		number.Text = tostring(shown)
		-- The last second stays until the server says what happens next.
		for value = shown - 1, 1, -1 do
			task.delay(time - value, function()
				if mine == token then
					number.Text = tostring(value)
				end
			end)
		end
		root.Visible = true
	end

	root.Destroying:Connect(cancel)

	return table.freeze({
		root = root,
		place = function(rect: { x: number, y: number, width: number, height: number }, scale: number)
			Style.place(root, rect)
			for _, stroke in strokes do
				stroke.Thickness = math.max(1, math.floor(config.RingWidth * rect.width + 0.5))
			end
			Style.scaleText(root, scale)
		end,
		start = start,
		stop = function()
			cancel()
			root.Visible = false
		end,
	})
end

return table.freeze(CountdownRing)
