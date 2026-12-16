--!strict
-- Where the parts of the two zone windows go (#198, ADR 0014). Pure: pixels and Config.ZoneUi in,
-- rectangles in the window's content box out, so the tests check small phones without Roblox.

export type Rect = { x: number, y: number, width: number, height: number }
export type Unlock = {
	-- Too little height for the badge and the zone's name: question and price share one line.
	tight: boolean,
	badge: Rect,
	question: Rect,
	name: Rect, -- also the place of a message; the question's in a tight window
	price: Rect, -- the pill at its widest; the window centres it round its text
	no: Rect,
	yes: Rect,
	height: number, -- of everything
}
export type Teleport = { rows: { Rect }, canvas: number }
export type Row = { badge: Rect, name: Rect, nameAlone: Rect, below: Rect, message: Rect, pin: Rect }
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

	if spare < 2 then
		local line = math.max(0, math.min(questionHeight, available - button))
		local y = available - button
		local split = math.floor(width / 2)
		local question = rect(0, 0, split, line)
		return {
			tight = true,
			badge = rect(0, 0, 0, 0),
			question = question,
			name = question,
			price = rect(split, 0, width - split, line),
			no = rect(0, y, half, button),
			yes = rect(width - half, y, half, button),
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
	return {
		tight = false,
		badge = rect(0, math.floor((hero - badge) / 2), badge, badge),
		question = rect(textX, textY, width - textX, questionHeight),
		name = rect(textX, textY + textHeight - nameHeight, width - textX, nameHeight),
		price = rect(0, pillY, width, pillHeight),
		no = rect(0, buttonY, half, button),
		yes = rect(width - half, buttonY, half, button),
		height = buttonY + button,
	}
end

-- How many pixels of the row after the last whole one show at the bottom of a list.
local function pieceOf(height: number, edge: number, row: number, gap: number): number
	local whole = math.floor((height - edge + gap) / (row + gap))
	return math.max(0, height - edge - whole * (row + gap))
end

-- A list that scrolls has to look like it: a cut row shows at its end. The usual sizes do that on
-- most screens. Else the rows first move together, then they grow.
local function spacing(height: number, button: number, scale: number, config: any): (number, number, number)
	local enough = px(config.Peek, scale)
	local smallest = px(config.MinGap, scale)
	for gap = px(config.Gap, scale), smallest, -1 do
		if pieceOf(height, config.Edge, button, gap) >= enough then
			return config.Edge, gap, button
		end
	end
	local row = button
	while pieceOf(height, config.TightEdge, row, smallest) < enough and row < height do
		row += 1
	end
	return config.TightEdge, smallest, row
end

-- The rows of the teleport list, in one or two columns. `contentWidth` is ScrollArea.contentWidth.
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
	local edge, gap, rowHeight = config.Edge, px(config.Gap, scale), button
	local function canvasOf(): number
		return if count > 0 then 2 * edge + lines * rowHeight + (lines - 1) * gap else 0
	end
	if canvasOf() > height then
		edge, gap, rowHeight = spacing(height, button, scale, config)
	end
	local canvas = canvasOf()
	-- With a scrollbar, the gap before it already leaves room for the ring.
	local side = config.Edge
	local right = if canvas > height then 0 else side
	local free = contentWidth(width, height, canvas) - side - right
	local columnGap = math.max(px(config.Gap, scale), 2 * side)
	local rowWidth = math.floor((free - (columns - 1) * columnGap) / columns)
	local rows = {}
	for index = 1, count do
		local column, line = (index - 1) % columns, (index - 1) // columns
		table.insert(
			rows,
			rect(side + column * (rowWidth + columnGap), edge + line * (rowHeight + gap), rowWidth, rowHeight)
		)
	end
	return { rows = rows, canvas = canvas }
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
	return {
		badge = rect(padding, math.floor((usable - badge) / 2), badge, badge),
		name = rect(x, top, textWidth - pin - gap, nameHeight),
		nameAlone = rect(x, math.floor((usable - nameHeight) / 2), textWidth - pin - gap, nameHeight),
		below = rect(x, belowY, textWidth - pin - gap, belowHeight),
		message = rect(x, belowY, textWidth, messageHeight),
		pin = rect(width - padding - pin, math.floor((usable - pin) / 2), pin, pin),
	}
end

return table.freeze(ZoneLayout)
