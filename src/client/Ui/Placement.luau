--!strict
-- Where the parts of a button and a tooltip go (ADR 0020). Pure: pixels in, pixels out, so the
-- tests check narrow phone buttons without Roblox. A label's box never depends on its own text
-- width; only the icon beside it moves. Otherwise fitted text and box would resize each other.

export type Rect = { x: number, y: number, width: number, height: number }

export type ButtonConfig = { PaddingX: number, IconFraction: number, IconGap: number }
export type PriceConfig = {
	LineHeight: number,
	LongestEms: number,
	PaddingX: number,
	IconFraction: number,
	IconGap: number,
}
export type Plain = { label: Rect, icon: Rect }
export type Priced = { label: Rect, icon: Rect, price: Rect, wide: boolean }

local Placement = {}

local function rect(x: number, y: number, width: number, height: number): Rect
	return { x = x, y = y, width = math.max(0, width), height = math.max(0, height) }
end

-- An icon and a centred text as one group in the middle of `row`. textWidth 0 means "not
-- measured yet": the icon then waits at the left edge.
local function group(row: Rect, icon: number, gap: number, textWidth: number): (Rect, Rect)
	local box = rect(row.x + icon + gap, row.y, row.width - icon - gap, row.height)
	local free = if textWidth > 0 then math.max(0, box.width - textWidth) else 0
	return box, rect(row.x + math.floor(free / 2), row.y + (row.height - icon) / 2, icon, icon)
end

-- One line: the text, with the icon directly left of it.
function Placement.plain(
	width: number,
	height: number,
	hasIcon: boolean,
	textWidth: number,
	config: ButtonConfig
): Plain
	local row = rect(config.PaddingX, 0, width - 2 * config.PaddingX, height)
	local size = height * config.IconFraction
	if not hasIcon then
		return { label = row, icon = rect((width - size) / 2, (height - size) / 2, size, size) }
	end
	local label, icon = group(row, size, config.IconGap, textWidth)
	return { label = label, icon = icon }
end

-- Two lines above the lip: the word, then the price at its full size. The currency icon stands
-- next to the price where even the longest price leaves room for it, else next to the word. That
-- depends on the button alone, not on the price, so the buttons of one list all look the same.
function Placement.priced(
	width: number,
	height: number,
	lip: number, -- px of the button's raised edge
	priceSize: number, -- text size in px
	textWidth: number,
	priceWidth: number,
	config: PriceConfig
): Priced
	local usable = height - lip
	local priceHeight = math.min(math.ceil(priceSize * config.LineHeight), usable)
	local top = usable - priceHeight
	local big = math.floor(priceHeight * config.IconFraction)
	local wide = width >= config.LongestEms * priceSize + big + config.IconGap + 2 * config.PaddingX
	local textRow = rect(config.PaddingX, 0, width - 2 * config.PaddingX, top)
	local priceRow = rect(config.PaddingX, top, width - 2 * config.PaddingX, priceHeight)
	if wide then
		local price, icon = group(priceRow, big, config.IconGap, priceWidth)
		return { label = textRow, icon = icon, price = price, wide = true }
	end
	local label, icon = group(textRow, math.floor(top * config.IconFraction), config.IconGap, textWidth)
	return { label = label, icon = icon, price = priceRow, wide = false }
end

-- A tooltip beside its target, towards the middle of the screen and never over the screen edge.
-- The side depends on the target alone, because the width is not known in the first frame
-- (pass 0). `x` is the tooltip's left edge for anchor 0 and its right edge for anchor 1.
function Placement.tooltip(
	target: Rect,
	width: number,
	height: number,
	screen: { width: number, height: number },
	gap: number,
	margin: number
): { anchor: number, x: number, y: number }
	local y = math.max(margin, math.min(target.y + (target.height - height) / 2, screen.height - margin - height))
	if target.x + target.width / 2 > screen.width / 2 then
		local right = math.min(target.x - gap, screen.width - margin)
		return { anchor = 1, x = math.max(right, margin + width), y = y }
	end
	local left = math.min(target.x + target.width + gap, screen.width - margin - width)
	return { anchor = 0, x = math.max(margin, left), y = y }
end

return table.freeze(Placement)
