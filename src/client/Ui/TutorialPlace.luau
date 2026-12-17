--!strict
-- Where the screen symbols of the onboarding hints go (concept 10.1; ADR 0017, 0025). Pure: the
-- places come from Layout, which the caller passes in, so a hint follows every change of the HUD and
-- covers nothing but its own target.

export type Rect = { x: number, y: number, width: number, height: number }
export type Screen = { width: number, height: number, touch: boolean }
-- `scale` is the one the symbol is drawn with; it can be smaller than the HUD's.
export type Symbol = { x: number, y: number, width: number, height: number, scale: number }
export type Point = { x: number, y: number }
export type Button = {
	target: Rect, -- the button; the ring goes round it
	badge: Rect, -- key or D-pad, with its dark edge
	hand: { tip: Point, size: number },
	arrow: Rect?, -- nil where something else stands beside the button
	arrowNudge: number,
	area: Rect, -- round all of it
}

local TutorialPlace = {}

local function rect(x: number, y: number, width: number, height: number): Rect
	return { x = x, y = y, width = width, height = height }
end

local function px(base: number, scale: number): number
	return math.floor(base * scale + 0.5)
end

local function grown(r: Rect, by: number): Rect
	return rect(r.x - by, r.y - by, r.width + 2 * by, r.height + 2 * by)
end

local function isFree(r: Rect, taken: { Rect }): boolean
	for _, o in taken do
		if r.x < o.x + o.width and o.x < r.x + r.width and r.y < o.y + o.height and o.y < r.y + r.height then
			return false
		end
	end
	return true
end

-- How far the ring reaches over the button, with its dark edge.
function TutorialPlace.ringReach(scale: number, display: any): number
	return px(display.RingThickness, scale) + display.Edge
end

function TutorialPlace.keysSize(scale: number, display: any): (number, number)
	local key, gap = px(display.KeySize, scale), px(display.KeyGap, scale)
	return 3 * key + 2 * gap, 2 * key + gap
end

-- The "how to move" symbol. Touch: centred in the joystick zone, because it shows the joystick; the
-- symbol takes no input, so the thumb still reaches the real one. Keys and the gamepad stick:
-- bottom centre, under the ball zone and between joystick and jump button. Where that is too small
-- the symbol gets smaller. A phone held upright with a keyboard or a gamepad has too little between
-- joystick and jump button for a readable letter: only there it stands over the (then unused) touch
-- controls.
function TutorialPlace.controls(kind: string, screen: Screen, ui: any, display: any, Layout: any): Symbol
	local full = Layout.scale(screen, ui)
	local zones = Layout.zones(screen, ui)
	local joystick, jump = zones.joystick, zones.jump
	if kind == "Joystick" and joystick then
		local size = math.min(px(display.StickSize, full), joystick.width, joystick.height)
		return {
			x = joystick.x + (joystick.width - size) / 2,
			y = joystick.y + (joystick.height - size) / 2,
			width = size,
			height = size,
			scale = size / display.StickSize,
		}
	end

	local function sizeAt(scale: number): (number, number)
		if kind == "Keys" then
			return TutorialPlace.keysSize(scale, display)
		end
		local size = px(display.StickSize, scale)
		return size, size
	end
	-- The letter on a key, or the one on the knob of the stick.
	local function letterAt(scale: number): number
		local size = if kind == "Keys"
			then px(display.KeySize, scale)
			else math.floor(px(display.StickSize, scale) * display.StickKnobFraction)
		return size * display.KeyTextShare
	end
	local centre = screen.width / 2
	local margin = px(ui.Margin, full)
	local top = math.ceil(zones.ball.y + zones.ball.height + px(ui.Gap, full))
	-- The largest scale with the symbol between the ball and the bottom, `half` wide to each side.
	local function fit(half: number): number
		local scale = full
		local width, height = sizeAt(scale)
		while scale > 0.1 and (height > screen.height - margin - top or width + 2 > 2 * half) do
			scale -= 0.01
			width, height = sizeAt(scale)
		end
		return scale
	end
	local scale = fit(centre - margin)
	if joystick and jump then
		local between = math.min(centre - joystick.width, jump.x - centre)
		local narrow = if between > 0 then fit(between) else 0
		if letterAt(narrow) >= display.MinLetter then
			scale = narrow
		end
	end
	local width, height = sizeAt(scale)
	return {
		x = math.floor(centre - width / 2),
		y = math.max(top, screen.height - px(display.BottomMargin, full) - height),
		width = width,
		height = height,
		scale = scale,
	}
end

-- The hand's square for a fingertip at `tip`, unturned.
function TutorialPlace.handRect(tip: Point, size: number, display: any): Rect
	return rect(tip.x - display.HandTip[1] * size, tip.y - display.HandTip[2] * size, size, size)
end

-- The centre of the hand's square, turned by `turn` degrees with the fingertip staying at `tip`.
-- Roblox turns an object round its centre.
function TutorialPlace.handCentre(tip: Point, size: number, turn: number, display: any): Point
	local dx, dy = (0.5 - display.HandTip[1]) * size, (0.5 - display.HandTip[2]) * size
	local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	return { x = tip.x + dx * cos - dy * sin, y = tip.y + dx * sin + dy * cos }
end

-- The hint at menu button `index` of `hud` (Layout.hud).
function TutorialPlace.button(screen: Screen, hud: any, index: number, ui: any, display: any, Layout: any): Button
	local scale = hud.scale
	local target = hud.menuButtons[index]
	-- Everything else on the screen, each HUD part with its own stroke.
	local taken = Layout.zoneList(Layout.zones(screen, ui))
	local function take(r: Rect?)
		if r then
			table.insert(taken, grown(r, ui.StrokeThickness))
		end
	end
	for _, r in { hud.coins, hud.ballSize, hud.zoneName, hud.hint } do
		take(r)
	end
	take(hud.gain)
	for _, r in hud.reserved.events do
		take(r)
	end
	for other, r in hud.menuButtons do
		if other ~= index then
			take(r)
		end
	end

	-- On the corner, as far out as the screen edge and the part above let it.
	local side = px(display.BadgeSize, scale)
	local over = px(display.BadgeOverhang, scale)
	local badge = rect(math.max(display.Edge, target.x - over), target.y - over, side, side)
	while badge.y < target.y and not isFree(badge, taken) do
		badge = rect(badge.x, badge.y + 1, side, side)
	end

	-- From below, as large as the place up to the next part allows. It taps upwards.
	local tip = {
		x = target.x + target.width * display.ButtonTip[1],
		y = target.y + target.height * display.ButtonTip[2],
	}
	local nudge = px(display.HandNudge, scale)
	local size = px(display.HandSize, scale)
	local function handArea(): Rect
		local r = TutorialPlace.handRect(tip, size, display)
		return rect(r.x, r.y - nudge, r.width, r.height + nudge)
	end
	while size > 1 and not isFree(handArea(), taken) do
		size -= 1
	end

	local reach = TutorialPlace.ringReach(scale, display)
	local length = px(display.PointerArmLength, scale)
	local arrowNudge = px(display.PointerGap, scale)
	local arrow: Rect? = rect(
		target.x + target.width + reach + arrowNudge,
		math.floor(target.y + target.height / 2 - length),
		length,
		2 * length
	)
	local arrowArea = rect((arrow :: Rect).x, (arrow :: Rect).y, length + arrowNudge, 2 * length)
	if not isFree(arrowArea, taken) or arrowArea.x + arrowArea.width > screen.width then
		arrow = nil
	end

	local area = grown(target, reach)
	local function include(r: Rect)
		local right, bottom =
			math.max(area.x + area.width, r.x + r.width), math.max(area.y + area.height, r.y + r.height)
		local x, y = math.min(area.x, r.x), math.min(area.y, r.y)
		area = rect(x, y, right - x, bottom - y)
	end
	include(badge)
	include(handArea())
	if arrow then
		include(arrowArea)
	end
	return {
		target = target,
		badge = badge,
		hand = { tip = tip, size = size },
		arrow = arrow,
		arrowNudge = arrowNudge,
		area = area,
	}
end

return table.freeze(TutorialPlace)
