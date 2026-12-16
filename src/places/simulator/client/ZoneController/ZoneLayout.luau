--!strict
-- Where the parts of the two zone windows go (#198, ADR 0014). Pure: pixels and Config.ZoneUi in,
-- rectangles in the window's content box out, so the tests check small phones without Roblox.

export type Rect = { x: number, y: number, width: number, height: number }
export type Unlock = {
	-- Full: badge, question, name, price. Short: no room for badge and name. Split: question and
	-- price share one line as well (screens below the supported phones).
	mode: "Full" | "Short" | "Split",
	badge: Rect,
	question: Rect,
	name: Rect,
	price: Rect, -- the pill at its widest; the window centres it round its text
	message: Rect, -- where "No answer" goes: the name's place, or the price's
	messageOnPrice: boolean,
	notice: Rect, -- everything above the buttons, for "still loading"
	no: Rect,
	yes: Rect,
	height: number, -- of everything
}
export type Teleport = { rows: { Rect }, canvas: number, width: number }
export type Row = {
	badge: Rect,
	name: Rect,
	nameAlone: Rect,
	below: Rect,
	message: Rect,
	nameAbove: Rect, -- the name while a message shows
	messageAlone: boolean, -- the message needs the badge's place too
	pin: Rect,
	pinOnBadge: boolean, -- no room for a pin: only the spinner shows, in the badge's place
}
type Window = { rect: Rect, titleHeight: number, closeSize: number, padding: number, coversBall: boolean }

local ZoneLayout = {}

local function px(base: number, scale: number): number
	return math.floor(base * scale + 0.5)
end

local function rect(x: number, y: number, width: number, height: number): Rect
	return { x = x, y = y, width = math.max(0, width), height = math.max(0, height) }
end

-- Layout.window's result for a window as high as its content, never higher than before. A docked
-- window (touch) keeps its top edge, a centred one its centre.
function ZoneLayout.fit(window: Window, contentHeight: number, centred: boolean): Window
	local r = window.rect
	local height = math.min(r.height, math.ceil(window.titleHeight + 2 * window.padding + contentHeight))
	local fitted = table.clone(window)
	fitted.rect = rect(r.x, if centred then r.y + math.floor((r.height - height) / 2) else r.y, r.width, height)
	return fitted
end

-- What "No answer. Try again." needs with its sign.
function ZoneLayout.messageWidth(scale: number, zoneUi: any, textSize: any): number
	return math.ceil(px(textSize.Hint, scale) * zoneUi.MessageEms) + px(zoneUi.MessageSign, scale)
end

-- BillboardGui.DistanceUpperLimit of the barrier sign: the distance from which it keeps its size on
-- a screen of `viewHeight` pixels with this vertical field of view, in degrees.
function ZoneLayout.signLimit(viewHeight: number, fieldOfView: number, config: any): number
	local distance = viewHeight / (2 * config.StudPixels * math.tan(math.rad(fieldOfView / 2)))
	return math.max(config.DistanceLowerLimit, distance)
end

-- From top to bottom: badge with question and name, price, "No" and "Yes". `available` is the most
-- height there is.
function ZoneLayout.unlock(
	width: number,
	available: number,
	button: number,
	scale: number,
	zoneUi: any,
	textSize: any
): Unlock
	local config = zoneUi.UnlockWindow
	local questionHeight = math.ceil(px(textSize.KeyValue, scale) * zoneUi.DisplayLine)
	local nameHeight = math.ceil(px(textSize.Body, scale) * zoneUi.TextLine)
	local priceHeight = questionHeight -- same font and size
	local badge = px(config.Badge, scale)
	local textHeight = questionHeight + nameHeight - px(config.LineOverlap, scale)
	local hero = math.max(badge, textHeight)

	local spare = available - hero - priceHeight - button
	local wanted = 2 * px(config.Gap, scale) + 2 * px(config.PillPadding, scale)
	local half = math.floor((width - px(config.ButtonGap, scale)) / 2)

	local y = available - button
	local no, yes = rect(0, y, half, button), rect(width - half, y, half, button)
	if spare < px(config.MinSpare, scale) then
		local none = rect(0, 0, 0, 0)
		local free = y - questionHeight - priceHeight
		if free >= 2 then
			local most = px(config.Gap, scale)
			local pad = math.min(px(config.PillPadding, scale), math.floor(free / 8))
			local rest = free - 2 * pad
			local gap = math.min(most, math.floor(rest / 4))
			local below = math.min(most, rest - gap) -- more here, for the buttons' outline
			local pillBottom = questionHeight + gap + priceHeight + 2 * pad
			no.y, yes.y = pillBottom + below, pillBottom + below
			local pill = rect(0, questionHeight + gap, width, priceHeight + 2 * pad)
			return {
				mode = "Short",
				badge = none,
				question = rect(0, 0, width, questionHeight),
				name = none,
				price = pill,
				message = pill,
				messageOnPrice = true,
				notice = rect(0, 0, width, pillBottom),
				no = no,
				yes = yes,
				height = no.y + button,
			}
		end
		local line = math.max(0, math.min(questionHeight, y))
		local split = math.floor(width / 2)
		return {
			mode = "Split",
			badge = none,
			question = rect(0, 0, split, line),
			name = none,
			price = rect(split, 0, width - split, line),
			message = rect(split, 0, width - split, line),
			messageOnPrice = true,
			notice = rect(0, 0, width, line),
			no = no,
			yes = yes,
			height = available,
		}
	end

	local share = math.min(1, spare / wanted)
	local gap = math.floor(px(config.Gap, scale) * share)
	local padding = math.floor(px(config.PillPadding, scale) * share)
	local textX = badge + px(config.BadgeGap, scale)
	local textY = math.floor((hero - textHeight) / 2)
	local pillY = hero + gap
	local pillHeight = priceHeight + 2 * padding
	local buttonY = pillY + pillHeight + gap
	local name = rect(textX, textY + textHeight - nameHeight, width - textX, nameHeight)
	local onPrice = name.width < ZoneLayout.messageWidth(scale, zoneUi, textSize)
	local price = rect(0, pillY, width, pillHeight)
	return {
		mode = "Full",
		badge = rect(0, math.floor((hero - badge) / 2), badge, badge),
		question = rect(textX, textY, width - textX, questionHeight),
		name = name,
		price = price,
		message = if onPrice then price else name,
		messageOnPrice = onPrice,
		notice = rect(0, 0, width, pillY + pillHeight),
		no = rect(0, buttonY, half, button),
		yes = rect(width - half, buttonY, half, button),
		height = buttonY + button,
	}
end

-- Whether a list of `height` ends inside a row, with `enough` of it shown and `enough` missing.
local function endsInRow(height: number, edge: number, row: number, gap: number, enough: number): boolean
	local whole = math.floor((height - edge + gap) / (row + gap))
	local shown = height - edge - whole * (row + gap)
	return shown >= enough and row - shown >= enough
end

-- A list that scrolls has to look like it: it ends inside a row. The usual sizes do that on most
-- screens. Else the rows first move together, then they grow.
local function spacing(height: number, button: number, scale: number, config: any): (number, number)
	local enough = px(config.Peek, scale)
	for gap = math.max(config.MinGap, px(config.Gap, scale)), config.MinGap, -1 do
		if endsInRow(height, config.Edge, button, gap, enough) then
			return gap, button
		end
	end
	local row = button
	while not endsInRow(height, config.Edge, row, config.MinGap, enough) and row < height do
		row += 1
	end
	return config.MinGap, row
end

-- The rows of the teleport list, in one or two columns, `Edge` px inside the
-- list. `contentWidth` is ScrollArea.contentWidth. The result's `width` is the list's own.
function ZoneLayout.teleport(
	count: number,
	width: number,
	height: number,
	button: number,
	scale: number,
	config: any,
	contentWidth: (width: number, height: number, canvasHeight: number) -> number
): Teleport
	local columns = if width >= config.TwoColumnsFrom then 2 else 1
	local lines = math.ceil(count / columns)
	local edge = config.Edge
	local gap, rowHeight = math.max(config.MinGap, px(config.Gap, scale)), button
	local function canvasOf(): number
		return if count > 0 then 2 * edge + lines * rowHeight + (lines - 1) * gap else 0
	end
	if canvasOf() > height then
		gap, rowHeight = spacing(height, button, scale, config)
	end
	local canvas = canvasOf()
	-- With a scrollbar, the gap before it already leaves room for the ring.
	local scrolls = canvas > height
	local listWidth = if scrolls then width - edge + config.BarEdge else width
	local free = contentWidth(listWidth, height, canvas) - edge - (if scrolls then 0 else edge)
	local columnGap = math.max(px(config.Gap, scale), 2 * edge)
	local rowWidth = math.floor((free - (columns - 1) * columnGap) / columns)
	local rows = {}
	for index = 1, count do
		local column, line = (index - 1) % columns, (index - 1) // columns
		table.insert(
			rows,
			rect(edge + column * (rowWidth + columnGap), edge + line * (rowHeight + gap), rowWidth, rowHeight)
		)
	end
	return { rows = rows, canvas = canvas, width = listWidth }
end

-- Where the list has to scroll to so that row `index` stands near the middle. Only whole rows, so
-- the same piece of the next row shows at the end as at the top of the list.
function ZoneLayout.scrollTo(list: Teleport, index: number, height: number): number
	local row = list.rows[index]
	if row == nil then
		return 0
	end
	local first = list.rows[1]
	local step = row.height
	for _, other in list.rows do
		if other.y > first.y then
			step = other.y - first.y
			break
		end
	end
	local rowsUp = math.floor((row.y - (height - row.height) / 2) / step + 0.5)
	return math.clamp(rowsUp * step, 0, math.max(0, list.canvas - height))
end

-- Inside one row, above the button's lip: badge, name, the line under it, pin.
function ZoneLayout.row(width: number, height: number, lip: number, scale: number, zoneUi: any, textSize: any): Row
	local config = zoneUi.TeleportWindow
	local usable = height - lip
	local padding, gap = px(config.PaddingX, scale), px(config.PartGap, scale)
	local badge, pin = px(config.Badge, scale), px(config.Pin, scale)
	local nameHeight = math.ceil(px(textSize.Body, scale) * zoneUi.TextLine)
	local belowHeight = math.ceil(px(textSize.Caption, scale) * zoneUi.TextLine)
	local messageHeight = math.ceil(px(textSize.Hint, scale) * zoneUi.TextLine)
	local x = padding + badge + gap
	local textWidth = width - x - padding
	-- Placed for the higher of the two lines, so the name stays where it is when a message comes.
	local top = math.max(0, math.floor((usable - nameHeight - messageHeight) / 2))
	local belowY = top + nameHeight
	local badgeSpot = rect(padding, math.floor((usable - badge) / 2), badge, badge)
	local pinOnBadge = textWidth - pin - gap < config.NameWidth
	local nameWidth = if pinOnBadge then textWidth else textWidth - pin - gap
	local alone = textWidth < ZoneLayout.messageWidth(scale, zoneUi, textSize)
	local messageX = if alone then padding else x
	local messageWidth = width - messageX - padding
	return {
		badge = badgeSpot,
		name = rect(x, top, nameWidth, nameHeight),
		nameAlone = rect(x, math.floor((usable - nameHeight) / 2), nameWidth, nameHeight),
		below = rect(x, belowY, nameWidth, belowHeight),
		-- A little into the padding, so the text never touches the end of its plate.
		message = rect(messageX, belowY, messageWidth + math.floor(padding / 2), messageHeight),
		nameAbove = rect(messageX, top, messageWidth, nameHeight),
		messageAlone = alone,
		pin = if pinOnBadge
			then rect(badgeSpot.x + (badge - pin) / 2, badgeSpot.y + (badge - pin) / 2, pin, pin)
			else rect(width - padding - pin, math.floor((usable - pin) / 2), pin, pin),
		pinOnBadge = pinOnBadge,
	}
end

return table.freeze(ZoneLayout)
