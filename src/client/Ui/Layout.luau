--!strict
-- HUD and window layout math (concept 10.2, ADR 0008). Pure: the screen and Config.Ui are
-- passed in, every result is a pixel rectangle in ScreenGui space, so tests can check the
-- 44 px floor, the two-thirds limit and the clear zones without Roblox.

export type Rect = { x: number, y: number, width: number, height: number }
export type Screen = { width: number, height: number, touch: boolean }
export type Zones = { joystick: Rect?, jump: Rect?, ball: Rect }
export type HudLayout = {
	scale: number,
	button: number,
	coins: Rect,
	gain: Rect?, -- "+3.4K" right of Coins; nil where there is no room
	ballSize: Rect,
	ballCovered: number, -- how much of its right side an open window hides
	zoneName: Rect, -- right under the ball size
	hint: Rect,
	menuButtons: { Rect },
	-- Free for features that do not exist yet. Nothing draws here.
	reserved: { events: { Rect }, rebirth: Rect? },
}
export type BallPanelLayout = { caption: Rect, value: Rect, bar: Rect, goal: Rect }
export type LobbyLayout = {
	scale: number,
	button: number,
	coins: Rect,
	coinsGain: Rect?, -- "+X" right of each balance; nil where there is no room
	snowCoins: Rect,
	snowCoinsGain: Rect?,
	hint: Rect,
	-- Both balances with their "+X". Whatever else shows over the Lobby (pop-ups, the portal
	-- countdown) keeps off these.
	taken: { Rect },
	-- Free for Shop, Trade and Settings. Nothing draws here.
	reserved: { menuButtons: { Rect } },
}
export type PopupLayout = {
	rect: Rect,
	centre: number, -- where the middle of the pop-up belongs if the space reaches that far
	-- True when the screen is too small to keep the pop-up off the ball area.
	coversBall: boolean,
}
export type WindowLayout = {
	rect: Rect,
	titleHeight: number,
	closeSize: number,
	padding: number,
	-- True when the screen is too small to keep the window off the ball area.
	coversBall: boolean,
}

local Layout = {}

local function rect(x: number, y: number, width: number, height: number): Rect
	return { x = x, y = y, width = width, height = height }
end

function Layout.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.width and b.x < a.x + a.width and a.y < b.y + b.height and b.y < a.y + a.height
end

function Layout.shortSide(screen: Screen): number
	return math.min(screen.width, screen.height)
end

function Layout.isPhone(screen: Screen, ui: any): boolean
	return screen.touch and Layout.shortSide(screen) < ui.PhoneMaxShortSide
end

function Layout.scale(screen: Screen, ui: any): number
	return math.clamp(Layout.shortSide(screen) / ui.ScaleReferenceShortSide, ui.MinScale, ui.MaxScale)
end

function Layout.px(base: number, scale: number): number
	return math.floor(base * scale + 0.5)
end

-- Rounded up, so a value scaled to 43.6 never becomes a 43 px button.
function Layout.button(screen: Screen, ui: any): number
	return math.max(ui.MinTouchTarget, math.ceil(ui.ButtonBase * Layout.scale(screen, ui)))
end

-- Joystick and jump zones only exist on touch screens; the ball zone always does.
function Layout.zones(screen: Screen, ui: any): Zones
	local w, h = screen.width, screen.height
	local cz = ui.ClearZones
	local ballW, ballH = w * cz.Ball.WidthFraction, h * cz.Ball.HeightFraction
	local ball = rect(w * cz.Ball.CentreX - ballW / 2, h * cz.Ball.CentreY - ballH / 2, ballW, ballH)
	if not screen.touch then
		return { ball = ball }
	end
	local js = cz.Joystick
	local jsW = math.min(w, math.max(js.MinWidth, w * js.WidthFraction))
	local jsH = math.min(h, math.max(js.MinHeight, h * js.HeightFraction))
	local jumpSize =
		math.min(Layout.shortSide(screen), math.max(cz.Jump.MinSize, Layout.shortSide(screen) * cz.Jump.SizeFraction))
	return {
		joystick = rect(0, h - jsH, jsW, jsH),
		jump = rect(w - jumpSize, h - jumpSize, jumpSize, jumpSize),
		ball = ball,
	}
end

function Layout.zoneList(zones: Zones): { Rect }
	local list = { zones.ball }
	if zones.joystick then
		table.insert(list, zones.joystick)
	end
	if zones.jump then
		table.insert(list, zones.jump)
	end
	return list
end

-- Left-edge buttons (#90): squares in one column under the coins. If the column would reach yLimit
-- (the joystick zone on touch screens), they wrap into more columns. Order runs down a column, then
-- to the next one. `beside` is the row of Coins: where only one row fits, the button after the
-- first `rowMax` goes there.
local function menuGrid(
	count: number,
	first: { x: number, y: number },
	beside: { x: number, y: number },
	button: number,
	gap: number,
	yLimit: number,
	rowMax: number
): { Rect }
	local step = button + gap
	local rowsFit = math.max(1, math.floor((yLimit - first.y + gap) / step))
	local up = if rowsFit == 1 and count > rowMax then 1 else 0
	local rows = math.min(count - up, rowsFit)
	local result = {}
	for index = 1, count do
		if up == 1 and index == rowMax + 1 then
			table.insert(result, rect(beside.x, beside.y, button, button))
			continue
		end
		local place = if up == 1 and index > rowMax then index - 2 else index - 1
		table.insert(result, rect(first.x + place // rows * step, first.y + place % rows * step, button, button))
	end
	return result
end

-- Coins top left, ball size top centre with the zone name under it, the load hint in the top row
-- against the right margin, menu buttons down the left edge under the coins (concept 10.2).
-- menuButtonCount is the number of visible (registered) buttons.
function Layout.hud(screen: Screen, ui: any, menuButtonCount: number): HudLayout
	local scale = Layout.scale(screen, ui)
	local button = Layout.button(screen, ui)
	local margin = Layout.px(ui.Margin, scale)
	local gap = Layout.px(ui.Gap, scale)
	local hud = ui.Hud
	local w, h = screen.width, screen.height
	local zones = Layout.zones(screen, ui)

	local coins = rect(margin, margin, math.min(Layout.px(hud.CoinsWidth, scale), w - 2 * margin), button)
	local secondRow = margin + button + gap
	local right = coins.x + coins.width -- of the parts in the top row so far
	local menuButtons = menuGrid(
		menuButtonCount,
		{ x = margin, y = secondRow },
		{ x = right + gap, y = margin },
		button,
		gap,
		if zones.joystick then zones.joystick.y else h - margin,
		hud.MenuRowMax
	)
	local coinsRight = right
	for _, r in menuButtons do
		if r.y == margin then
			right = r.x + r.width
		end
	end

	-- The ball size stays centred. It gives way to its left neighbour down to its smallest width,
	-- then it takes the second row.
	local ballW = Layout.px(hud.BallSizeWidth, scale)
	local room = math.floor(2 * (w / 2 - right - gap))
	local ballY = margin
	if room < ballW then
		if room >= Layout.px(hud.BallSizeMinWidth, scale) then
			ballW = room
		else
			ballY = secondRow
		end
	end
	local inner = hud.BallPanel
	local ballH = Layout.px(inner.Top, scale)
		+ Layout.px(inner.Value, scale)
		+ Layout.px(inner.Bar, scale)
		+ Layout.px(inner.Bottom, scale)
	local ballSize = rect(math.floor((w - ballW) / 2), ballY, ballW, ballH)
	local inset = Layout.px(hud.ZoneNameInset, scale)
	local zoneName = rect(ballSize.x + inset, ballY + ballH, ballW - 2 * inset, Layout.px(hud.ZoneNameHeight, scale))

	-- A docked window may reach over the panel's edge; with its stroke and snow.
	local ballCovered = 0
	if screen.touch then
		local edge = Layout.window(screen, ui).rect.x - Layout.px(hud.WindowEdge, scale)
		ballCovered = math.max(0, ballSize.x + ballSize.width - edge)
	end

	local hintLeft = (if ballY == margin then ballSize.x + ballSize.width else right) + gap
	local hintW = math.max(0, math.min(Layout.px(hud.HintWidth, scale), w - margin - hintLeft))
	local hint = rect(w - margin - hintW, margin, hintW, button)

	-- Up to the next part in the row. The hint does not count: it only shows without a balance.
	local gain: Rect? = nil
	if right == coinsRight then
		local nextX = if ballY == margin then ballSize.x else w - margin + gap
		local gainW = math.min(Layout.px(hud.GainWidth, scale), nextX - right - 2 * gap)
		if gainW >= Layout.px(hud.GainMinWidth, scale) then
			gain = rect(right + gap, margin, gainW, button)
		end
	end

	-- Event rows as in #46: under the top row (and under the ball size where that has the second
	-- row), against the right margin. As many as fit.
	local reserved = hud.Reserved
	local events = {}
	local eventW = Layout.px(reserved.EventWidth, scale)
	local eventY = if ballY == margin then secondRow else zoneName.y + zoneName.height + gap
	for index = 0, reserved.EventRows - 1 do
		local y = eventY + index * (button + Layout.px(reserved.EventRowGap, scale))
		local row = rect(w - margin - eventW, y, eventW, button)
		local blocked = false
		for _, zone in Layout.zoneList(zones) do
			blocked = blocked or Layout.overlaps(row, zone)
		end
		if not blocked then
			table.insert(events, row)
		end
	end
	local half = Layout.px(reserved.RebirthWidth, scale) / 2
	if zones.joystick and zones.jump then
		half = math.min(half, w / 2 - zones.joystick.width - gap, zones.jump.x - gap - w / 2)
	end
	half = math.floor(half)
	local rebirth = if 2 * half >= button then rect(w / 2 - half, h - margin - button, 2 * half, button) else nil

	return {
		scale = scale,
		button = button,
		coins = coins,
		gain = gain,
		ballSize = ballSize,
		ballCovered = ballCovered,
		zoneName = zoneName,
		hint = hint,
		menuButtons = menuButtons,
		reserved = { events = events, rebirth = rebirth },
	}
end

-- Inside the ball size panel, from its top left corner: caption left and value right on one line,
-- the bar under them, and the goal at the end of the bar (its rect is inside the bar). The value
-- ends above the goal, and both end before the part that an open window hides (`covered`).
function Layout.ballPanel(width: number, scale: number, ui: any, covered: number?): BallPanelLayout
	local inner = ui.Hud.BallPanel
	local padding = Layout.px(inner.PaddingX, scale)
	local top, line = Layout.px(inner.Top, scale), Layout.px(inner.Value, scale)
	local full = width - 2 * padding
	local words = width - 2 * padding - math.max(2 * padding, covered or 0)
	local caption = math.floor(words * inner.CaptionShare)
	return {
		caption = rect(2 * padding, top, caption, line),
		value = rect(2 * padding + caption, top, words - caption, line),
		bar = rect(padding, top + line, full, Layout.px(inner.Bar, scale)),
		goal = rect(padding, 0, words, Layout.px(inner.Bar, scale)),
	}
end

-- Lobby (#90, #196): Coins and Snow Coins top left, one under the other, the menu buttons to come
-- under them; the load hint top centre, pushed right of the balances where the centre is too close.
-- Where the buttons would not fit above the joystick any more, Snow Coins stands beside Coins.
function Layout.lobbyHud(screen: Screen, ui: any): LobbyLayout
	local scale = Layout.scale(screen, ui)
	local button = Layout.button(screen, ui)
	local margin = Layout.px(ui.Margin, scale)
	local gap = Layout.px(ui.Gap, scale)
	local hud = ui.Hud
	local w = screen.width
	local joystick = Layout.zones(screen, ui).joystick
	local yLimit = if joystick then joystick.y else screen.height - margin

	local coinsW = math.max(button, math.min(Layout.px(hud.CoinsWidth, scale), w - 2 * margin))
	local coins = rect(margin, margin, coinsW, button)
	local step = button + gap
	local stacked = margin + 2 * step + button <= yLimit
	local snowCoins = if stacked
		then rect(margin, margin + step, coinsW, button)
		else rect(margin + coinsW + gap, margin, coinsW, button)

	local leftLimit = (if stacked then coins.x else snowCoins.x) + coinsW + gap
	local hintW = math.max(0, math.min(Layout.px(hud.HintWidth, scale), w - leftLimit - margin))
	local hint = rect(math.max(leftLimit, math.floor((w - hintW) / 2)), margin, hintW, button)

	-- The hint does not count: it only shows without a balance, and then there is no "+X".
	local function gainOf(r: Rect): Rect?
		local x = r.x + r.width + gap
		local width = math.min(Layout.px(hud.GainWidth, scale), w - margin - x)
		return if width >= Layout.px(hud.GainMinWidth, scale) then rect(x, r.y, width, button) else nil
	end

	local coinsGain = if stacked then gainOf(coins) else nil
	local snowCoinsGain = gainOf(snowCoins)
	local taken = { coins, snowCoins }
	for _, r in { coinsGain or false, snowCoinsGain or false } :: { any } do
		if r then
			table.insert(taken, r)
		end
	end

	local first = { x = margin, y = if stacked then margin + 2 * step else margin + step }
	return {
		scale = scale,
		button = button,
		coins = coins,
		coinsGain = coinsGain,
		snowCoins = snowCoins,
		snowCoinsGain = snowCoinsGain,
		hint = hint,
		taken = taken,
		reserved = {
			menuButtons = menuGrid(hud.Reserved.LobbyButtons, first, first, button, gap, yLimit, hud.MenuRowMax),
		},
	}
end

-- Centre pop-up (#90, ADR 0020 "Pop-ups"): the space it may use. The pop-up itself is as large as
-- its text, stands at the top of this space and as close to `centre` as it can (PopupShape.left).
-- The space sits below every HUD part that crosses the vertical centre line, just above the ball
-- zone where there is room (else as high as allowed, and coversBall reports the overlap). It ends
-- above the joystick and stays clear of the HUD parts beside it and of the jump zone.
-- With `windowOpen` it also keeps off Layout.window: beside a docked window it moves left, and
-- round a centred one it goes above, or below where the screen has no room above.
-- `needed` is the height (base pixels) its content needs to be readable, default one line: with
-- less room than that above the ball it rather covers the top of the ball zone.
function Layout.popup(screen: Screen, ui: any, avoid: { Rect }, windowOpen: boolean?, needed: number?): PopupLayout
	local scale = Layout.scale(screen, ui)
	local margin = Layout.px(ui.Margin, scale)
	local gap = Layout.px(ui.Gap, scale)
	local p = ui.Popup
	local windowGap = Layout.px(p.WindowGap, scale)
	local zones = Layout.zones(screen, ui)
	local centre = screen.width / 2
	local window = if windowOpen then Layout.window(screen, ui).rect else nil

	local maxWidth = math.min(Layout.px(p.Width, scale), screen.width - 2 * margin)
	local minWidth = math.min(Layout.px(p.MinWidth, scale), maxWidth)
	local height = Layout.px(p.Height, scale)
	local minHeight = Layout.px(p.MinHeight, scale)

	local top = margin
	for _, r in avoid do
		-- A part that ends right at the line counts too: nothing fits between it and the next one.
		if r.x - gap < centre and r.x + r.width + gap > centre then
			top = math.max(top, r.y + r.height + gap)
		end
	end
	-- Flatter rather than into the ball, as long as one line fits.
	local room = math.floor(zones.ball.y - gap) - top
	if room >= Layout.px(needed or p.LineHeight, scale) then
		height = math.min(height, room)
	end
	local y = math.max(top, math.floor(zones.ball.y - gap - height))
	if window and not screen.touch then
		-- A gap more above: the snow on the window's edge stands out.
		local above = window.y - windowGap - gap - height
		y = if above >= top then math.min(y, above) else window.y + window.height + windowGap
		height = math.max(minHeight, math.min(height, screen.height - margin - y))
	end
	local joystick = zones.joystick
	if joystick and joystick.y > y then
		height = math.max(minHeight, math.min(height, math.floor(joystick.y - y)))
	end

	local left, right = margin, screen.width - margin
	local function keepClear(r: Rect?)
		if r == nil or not (r.y < y + height and y < r.y + r.height) then
			return
		end
		if r.x + r.width <= centre then
			left = math.max(left, r.x + r.width + gap)
		elseif r.x >= centre then
			right = math.min(right, r.x - gap)
		end
	end
	for _, r in avoid do
		keepClear(r)
	end
	keepClear(zones.joystick)
	keepClear(zones.jump)
	left = math.ceil(left)

	local result: Rect
	if window and screen.touch then
		right = math.floor(math.min(right, window.x - windowGap))
		local width = math.max(minWidth, math.min(maxWidth, right - left))
		-- If there is not even room for the smallest pop-up, it rather covers a menu button than
		-- the window the player is using.
		local x = math.max(margin, math.min(math.max(left, math.floor(centre - width / 2)), right - width))
		result = rect(x, y, width, height)
	else
		local half = math.min(maxWidth / 2, centre - left, right - centre)
		local width = math.max(minWidth, math.floor(2 * half))
		local x = math.floor(centre - width / 2)
		if width < Layout.px(p.CentredMinWidth, scale) then
			-- Off centre rather than narrow: a part close to the middle moves a long text aside
			-- instead of making it small. A short text still stands in the middle (PopupShape.left).
			width = math.max(minWidth, math.min(maxWidth, math.floor(right - left)))
			x = math.max(left, math.min(math.floor(centre - width / 2), math.floor(right) - width))
		end
		result = rect(x, y, width, height)
	end
	return { rect = result, centre = centre, coversBall = Layout.overlaps(result, zones.ball) }
end

-- Touch screens: docked to the right edge, right of the ball area and above the jump button,
-- so the joystick, the ball and jumping stay usable. Other screens: centred.
function Layout.window(screen: Screen, ui: any): WindowLayout
	local scale = Layout.scale(screen, ui)
	local button = Layout.button(screen, ui)
	local margin = Layout.px(ui.Margin, scale)
	local padding = Layout.px(ui.Window.Padding, scale)
	local w, h = screen.width, screen.height
	local maxW = math.min(Layout.px(ui.Window.MaxWidth, scale), math.floor(w * ui.WindowMaxFraction))
	local maxH = math.min(Layout.px(ui.Window.MaxHeight, scale), math.floor(h * ui.WindowMaxFraction))
	local minW = math.min(Layout.px(ui.Window.MinWidth, scale), maxW)
	local minH = math.min(Layout.px(ui.Window.MinHeight, scale), maxH)

	local zones = Layout.zones(screen, ui)
	local r: Rect
	if not screen.touch then
		r = rect(math.floor((w - maxW) / 2), math.floor((h - maxH) / 2), maxW, maxH)
	else
		local joystick = zones.joystick :: Rect
		local jump = zones.jump :: Rect
		local right = w - margin
		local width = math.min(maxW, math.floor(right - (zones.ball.x + zones.ball.width + margin)))
		if width < minW then
			-- Too narrow to avoid the ball: keep a usable width but never reach the joystick.
			width = math.min(minW, math.floor(right - (joystick.x + joystick.width + margin)))
		end
		local top = margin
		local height = math.max(minH, math.min(maxH, math.floor(jump.y - margin - top)))
		r = rect(right - width, top, width, height)
	end

	return {
		rect = r,
		titleHeight = button + padding,
		closeSize = button,
		padding = padding,
		coversBall = Layout.overlaps(r, zones.ball),
	}
end

return table.freeze(Layout)
