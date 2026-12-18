--!strict
-- Screen symbols of the onboarding hints (concept 10.1: arrows and symbols, no text; ADR 0017,
-- 0025): the hand on the controls (key caps, touch joystick, gamepad stick), and round a HUD button
-- a pulsing ring with the key of the device, a tapping hand or an arrow. TutorialPlace says where,
-- Config.Tutorial.Display how large, Theme gives colours and font. Every yellow part has a dark
-- edge, so it stands out on snow. Every object is inert: not Active, not Selectable, not
-- Interactable, so touches, clicks and gamepad selection pass through to the HUD and the joystick
-- underneath.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiFolder = script.Parent
local Components = UiFolder:WaitForChild("Components")
local Icon = require(Components:WaitForChild("Icon"))
local Motion = require(Components:WaitForChild("Motion"))
local Style = require(Components:WaitForChild("Style"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local TutorialPlace = require(UiFolder:WaitForChild("TutorialPlace"))
local TutorialConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Tutorial")) :: any

-- `destroy(true)` lets it shrink away like a window; without it the symbol is gone at once.
export type Handle = { root: GuiObject, destroy: (animated: boolean?) -> () }

local Display = TutorialConfig.Display
local EDGE: number = Display.Edge
local GUIDE, DARK = Theme.Colours[Display.Colour], Theme.Colours[Display.EdgeColour]
local Z = 20
local ARROW_ANGLE: number = Display.PointerAngle

local TutorialHand = {}

local function px(base: number, scale: number): number
	return math.floor(base * scale + 0.5)
end

local function loop(tweens: { Tween }, instance: Instance, goal: { [string]: any })
	local info = TweenInfo.new(Display.PulseSeconds / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	table.insert(tweens, tween)
end

local function box(name: string, parent: Instance, colour: Color3?, z: number, radius: UDim?): Frame
	local frame = Style.frame(name, colour, z)
	if radius then
		Style.corner(frame, radius)
	end
	frame.Parent = parent
	return frame
end

-- `frame` inside its parent, `inset` px from every side.
local function inset(frame: Frame, by: number)
	frame.Position = UDim2.fromOffset(by, by)
	frame.Size = UDim2.new(1, -2 * by, 1, -2 * by)
end

-- The root of a hint, centred, so it grows and shrinks round its middle.
local function newRoot(name: string, parent: Instance, r: TutorialPlace.Rect): Frame
	local root = box(name, parent, nil, Z)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromOffset(r.x + r.width / 2, r.y + r.height / 2)
	root.Size = UDim2.fromOffset(r.width, r.height)
	return root
end

local function finish(root: Frame, tweens: { Tween }, appear: boolean): Handle
	for _, item in root:GetDescendants() do
		if item:IsA("GuiObject") then
			item.Active = false
			item.Selectable = false
			item.Interactable = false
		end
	end
	root.Selectable = false
	root.Interactable = false

	local Times = Theme.Tokens.Motion
	local scale = Instance.new("UIScale")
	scale.Parent = root
	local entrance: Tween? = nil
	if appear then
		scale.Scale = Times.WindowScale
		entrance = Motion.tween(scale, Times.WindowOpen, { Scale = 1 })
	end
	local gone = false
	return {
		root = root,
		destroy = function(animated: boolean?)
			if gone then
				return
			end
			gone = true
			if entrance then
				entrance:Cancel()
			end
			for _, tween in tweens do
				tween:Cancel()
			end
			if not animated then
				root:Destroy()
				return
			end
			local leave = Motion.tween(scale, Times.WindowClose, { Scale = Times.WindowScale })
			leave.Completed:Connect(function()
				root:Destroy()
			end)
		end,
	}
end

-- The hint layer: same insets as the HUD (ADR 0008), so AbsolutePositions match.
function TutorialHand.gui(name: string, displayOrder: number, parent: Instance): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder
	gui.Parent = parent
	return gui
end

-- The hand with its fingertip at `tip` (in `parent`), moving by `move` and back.
local function hand(
	parent: Instance,
	tip: TutorialPlace.Point,
	size: number,
	turn: number,
	z: number,
	tweens: { Tween },
	move: Vector2?
): Frame
	local slot = box("Hand", parent, nil, z)
	local centre = TutorialPlace.handCentre(tip, size, turn, Display)
	local rest = UDim2.fromOffset(centre.x, centre.y)
	slot.AnchorPoint = Vector2.new(0.5, 0.5)
	slot.Position = rest
	slot.Size = UDim2.fromOffset(size, size)
	slot.Rotation = turn
	Icon.new("Hand", z).root.Parent = slot
	if move then
		loop(tweens, slot, { Position = rest + UDim2.fromOffset(move.X, move.Y) })
	end
	return slot
end

-- A key cap: dark edge, coloured line, face. A lit one is the key to press.
local function keyCap(
	name: string,
	label: string,
	parent: Instance,
	size: number,
	textShare: number,
	lit: boolean
): Frame
	local radius = px(Display.KeyRadius, size / Display.KeySize)
	local cap = box(name, parent, DARK, Z, UDim.new(0, radius))
	cap.Size = UDim2.fromOffset(size, size)
	local line = box("Line", cap, if lit then Theme.Colours.Snow else GUIDE, Z + 1, UDim.new(0, radius - EDGE))
	inset(line, EDGE)
	local face = box("Face", cap, if lit then GUIDE else Theme.Surface, Z + 2, UDim.new(0, radius - 2 * EDGE))
	inset(face, 2 * EDGE)
	Style.gradient(face, Style.Sequence.Lip)
	-- A key name is a symbol, not a sentence: never translated.
	local text = Style.label("Label", label, math.floor(size * textShare + 0.5), Z + 3, {
		display = true,
		autoLocalize = false,
	})
	text.TextColor3 = if lit then Theme.Colours.TextDark else Theme.Text
	text.Size = UDim2.fromScale(1, 1)
	text.Parent = cap
	return cap
end

-- The yellow ring with its dark edge round `parent`.
local function ring(parent: GuiObject, thickness: number, radius: UDim): UIStroke
	local edge = box("RingEdge", parent, nil, Z, radius)
	edge.Size = UDim2.fromScale(1, 1)
	Style.stroke(edge, DARK, thickness + EDGE)
	local front = box("Ring", parent, nil, Z + 1, radius)
	front.Size = UDim2.fromScale(1, 1)
	return Style.stroke(front, GUIDE, thickness)
end

-- W above, A S D below (any four keys in the same layout).
local KEY_SPOTS = table.freeze({ { 1, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } })

local function keys(root: Frame, glyph: any, scale: number, tweens: { Tween })
	local key, gap = px(Display.KeySize, scale), px(Display.KeyGap, scale)
	for index, label in glyph.keys do
		local spot = KEY_SPOTS[index]
		if spot then
			local lit = label == glyph.press
			local cap = keyCap(`Key{label}`, label, root, key, Display.KeyTextShare, lit)
			local x, y = spot[1] * (key + gap), spot[2] * (key + gap)
			cap.Position = UDim2.fromOffset(x, y)
			if lit then
				loop(tweens, cap, { Position = UDim2.fromOffset(x, y + px(Display.KeyPress, scale)) })
				local tip = { x = x + key, y = y + key / 2 }
				local nudge = Vector2.new(-px(Display.HandNudge, scale), 0)
				hand(root, tip, px(Display.HandSize, scale), Display.KeyHandTurn, Z + 5, tweens, nudge)
			end
		end
	end
end

local function stick(root: Frame, glyph: any, size: number, scale: number, tweens: { Tween })
	local thickness = px(Display.RingThickness, scale)
	local base = box("Base", root, Theme.Surface, Z, Style.Round)
	base.BackgroundTransparency = Display.StickTransparency
	inset(base, thickness + EDGE)
	ring(base, thickness, Style.Round)
	local knobSize = math.floor(size * Display.StickKnobFraction)
	local knob = box("Knob", root, GUIDE, Z + 2, Style.Round)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(0.5, 0.5)
	knob.Size = UDim2.fromOffset(knobSize, knobSize)
	Style.stroke(knob, DARK, EDGE)
	-- Up and back: "walk forward" on either stick. With its edge it stays inside the ring.
	local way = math.floor((size - knobSize) / 2) - thickness - 2 * EDGE
	loop(tweens, knob, { Position = UDim2.new(0.5, 0, 0.5, -way) })
	if glyph.kind == "Stick" then
		local cap = Style.label("Cap", glyph.cap, math.floor(knobSize * Display.KeyTextShare), Z + 3, {
			display = true,
			autoLocalize = false,
		})
		cap.Size = UDim2.fromScale(1, 1)
		cap.TextColor3 = Theme.Colours.TextDark
		cap.Parent = knob
	else
		-- In the knob, so it goes with it.
		local tip = { x = knobSize / 2, y = knobSize / 2 }
		hand(knob, tip, px(Display.HandSize, scale), Display.StickHandTurn, Z + 5, tweens)
	end
end

-- The controls symbol for `glyph` (TutorialGlyphs.controls) at `place` (TutorialPlace.controls).
function TutorialHand.controls(parent: Instance, glyph: any, place: TutorialPlace.Symbol, appear: boolean): Handle
	local root = newRoot("Controls", parent, place)
	root:SetAttribute("Glyph", glyph.kind)
	local tweens: { Tween } = {}
	if glyph.kind == "Keys" then
		keys(root, glyph, place.scale, tweens)
	else
		stick(root, glyph, place.width, place.scale, tweens)
	end
	return finish(root, tweens, appear)
end

-- A plus on a light cap; the whole arm of the direction is lit. It does not pulse: it is the only
-- sign of what to press, and the ring round the button already does.
local function dPad(root: Frame, size: number, direction: string)
	local cap = box("DPad", root, DARK, Z, UDim.new(0, px(Display.KeyRadius, size / Display.KeySize)))
	cap.Size = UDim2.fromScale(1, 1)
	local face =
		box("Face", cap, Theme.Colours.Snow, Z + 1, UDim.new(0, px(Display.KeyRadius, size / Display.KeySize) - EDGE))
	inset(face, EDGE)
	-- 3: the line round the lit arm on both sides, and some white beyond it.
	local arm = math.floor((size - 2 * EDGE - 3) / 3)
	local start = math.floor((size - 3 * arm) / 2)
	local radius = UDim.new(0, EDGE)
	local across = box("Across", cap, DARK, Z + 2, radius)
	across.Position = UDim2.fromOffset(start, start + arm)
	across.Size = UDim2.fromOffset(3 * arm, arm)
	local down = box("Down", cap, DARK, Z + 2, radius)
	down.Position = UDim2.fromOffset(start + arm, start)
	down.Size = UDim2.fromOffset(arm, 3 * arm)
	local spots: { [string]: { number } } = { Up = { 1, 0 }, Left = { 0, 1 }, Right = { 2, 1 }, Down = { 1, 2 } }
	local spot = spots[direction]
	if spot then
		local x, y = start + spot[1] * arm, start + spot[2] * arm
		-- Yellow on the white cap needs the dark line round it.
		local edge = box("LitEdge", cap, DARK, Z + 3, radius)
		edge.Position = UDim2.fromOffset(x - 1, y - 1)
		edge.Size = UDim2.fromOffset(arm + 2, arm + 2)
		local lit = box(`Lit{direction}`, cap, GUIDE, Z + 4)
		lit.Position = UDim2.fromOffset(x, y)
		lit.Size = UDim2.fromOffset(arm, arm)
	end
end

-- The symbol of a menu key (TutorialGlyphs.menuKey) at a button: the key or the D-pad on its corner,
-- or a hand that taps it.
function TutorialHand.menuKey(
	parent: Instance,
	glyph: any,
	place: TutorialPlace.Button,
	scale: number,
	appear: boolean
): Handle
	local tweens: { Tween } = {}
	local root: Frame
	if glyph.kind == "Key" or glyph.kind == "DPad" then
		root = newRoot("MenuKey", parent, place.badge)
		local size = place.badge.width
		if glyph.kind == "Key" then
			local cap = keyCap("Key", glyph.label, root, size, Display.BadgeTextShare, true)
			cap.Position = UDim2.new()
		else
			dPad(root, size, glyph.direction)
		end
	else
		local size = place.hand.size
		local r = TutorialPlace.handRect(place.hand.tip, size, Display)
		root = newRoot("MenuKey", parent, r)
		local tip = { x = place.hand.tip.x - r.x, y = place.hand.tip.y - r.y }
		hand(root, tip, size, 0, Z + 5, tweens, Vector2.new(0, -px(Display.HandNudge, scale)))
	end
	root:SetAttribute("Glyph", glyph.kind)
	return finish(root, tweens, appear)
end

-- One arm of the arrow: from the tip up or down to the right.
local function arm(
	parent: Frame,
	name: string,
	side: number,
	length: number,
	thickness: number,
	colour: Color3,
	z: number
)
	local angle = math.rad(ARROW_ANGLE)
	local line = length - thickness -- between the centres of its round ends
	local piece = box(name, parent, colour, z, Style.Round)
	piece.AnchorPoint = Vector2.new(0.5, 0.5)
	piece.Size = UDim2.fromOffset(length, thickness)
	piece.Rotation = side * ARROW_ANGLE
	piece.Position =
		UDim2.new(0, Display.Edge + thickness / 2 + line * math.cos(angle) / 2, 0.5, side * line * math.sin(angle) / 2)
end

-- A pulsing ring round a HUD button and, where `place` has room for it, an arrow at its side.
function TutorialHand.pointAt(parent: Instance, place: TutorialPlace.Button, scale: number, appear: boolean): Handle
	local target = place.target
	local root = newRoot("PointAt", parent, target)
	local tweens: { Tween } = {}
	local stroke = ring(root, px(Display.RingThickness, scale), UDim.new(0, Theme.Tokens.Radius.Normal))
	loop(tweens, stroke, { Transparency = Display.PulseTransparency })

	local spot = place.arrow
	if spot then
		local arrow = box("Arrow", root, nil, Z + 1)
		local x, y = spot.x - target.x, spot.y - target.y
		arrow.Position = UDim2.fromOffset(x, y)
		arrow.Size = UDim2.fromOffset(spot.width, spot.height)
		local length, thickness = spot.width, px(Display.PointerArmThickness, scale)
		for side, name in { [-1] = "ArmUp", [1] = "ArmDown" } do
			arm(arrow, name, side, length, thickness, GUIDE, Z + 2)
		end
		-- The edge lies under both arms, so none of it crosses the tip.
		for _, name in { "ArmUp", "ArmDown" } do
			local front = arrow:FindFirstChild(name) :: Frame
			local back = box(`{name}Edge`, arrow, DARK, Z + 1, Style.Round)
			back.AnchorPoint = front.AnchorPoint
			back.Position = front.Position
			back.Rotation = front.Rotation
			back.Size = front.Size + UDim2.fromOffset(2 * EDGE, 2 * EDGE)
		end
		loop(tweens, arrow, { Position = UDim2.fromOffset(x + place.arrowNudge, y) })
	end
	return finish(root, tweens, appear)
end

return table.freeze(TutorialHand)
