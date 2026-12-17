--!strict
-- Size of a pop-up and the places of its parts (ADR 0020 "Pop-ups"). Pure: pixels in, pixels out.
-- Every text has a box that depends only on the space the pop-up may use. The panel then follows
-- the width and height the text really takes in it, so text and panel never resize each other,
-- and a longer translation gets a wider or higher pop-up by itself.

export type Rect = { x: number, y: number, width: number, height: number }
export type Size = { width: number, height: number }
export type Line = { panel: Size, icon: Rect, second: Rect?, text: Rect }
export type Rarity = { panel: Size, symbol: Rect, name: Rect, detail: Rect }

local PopupShape = {}

local function rect(x: number, y: number, width: number, height: number): Rect
	return { x = x, y = y, width = math.max(0, width), height = math.max(0, height) }
end

local function px(base: number, scale: number): number
	return math.floor(base * scale + 0.5)
end

-- Icon and text. `text` is what the text takes (TextBounds); it is left aligned, centred in height.
-- With `perLine` the text has two lines, each with its own smaller icon in front of it.
function PopupShape.line(limit: Size, text: Size, shape: any, scale: number, perLine: boolean?): Line
	local left = px(shape.PaddingLeft, scale)
	local icon = math.min(px(shape.IconSize, scale), limit.height)
	local textX = left + icon + px(shape.IconGap, scale)
	local right = px(shape.PaddingRight, scale)
	local padY = px(shape.PaddingY, scale)
	local boxHeight = limit.height - 2 * padY
	local height = math.min(limit.height, math.max(px(shape.MinHeight, scale), math.ceil(text.height) + 2 * padY))
	local line = math.ceil(text.height) / 2
	local small = math.min(icon, math.floor(line))
	local smallX = left + icon - small
	return {
		panel = { width = math.min(limit.width, textX + math.ceil(text.width) + right), height = height },
		icon = if perLine
			then rect(smallX, height / 2 - (line + small) / 2, small, small)
			else rect(left, (height - icon) / 2, icon, icon),
		second = if perLine then rect(smallX, height / 2 + (line - small) / 2, small, small) else nil,
		text = rect(textX, (height - boxHeight) / 2, limit.width - textX - right, boxHeight),
	}
end

-- The length of every word of a text, in characters. "…" is as wide as two of them.
function PopupShape.words(text: string): { number }
	local words = {}
	for word in string.gmatch(text, "%S+") do
		local _, dots = string.gsub(word, "…", "")
		table.insert(words, (utf8.len(word) or #word) + dots)
	end
	return words
end

-- How wide the stars' box is. Stars and name share the row in fixed parts, so neither box depends
-- on the other's text and both shrink by the same share when the space is narrow.
function PopupShape.symbolBox(limit: Size, shape: any, scale: number): number
	local row = limit.width - 2 * px(shape.PaddingRight, scale) - px(shape.IconGap, scale)
	return math.max(0, math.floor(row * shape.SymbolShare))
end

-- A rarity: symbol and name in one centred row, and a text under it. `symbol`, `name` and `detail`
-- are the sizes the texts take; a nil detail means there is none. `symbolBox` is the width of the
-- symbol's own box. Where the height is short both lines give way, the row first, but never below
-- half: on the smallest phone each line then still has 14 px.
function PopupShape.rarity(
	limit: Size,
	symbol: Size,
	symbolBox: number,
	name: Size,
	detail: Size?,
	lineHeight: number, -- of the font, in text sizes
	shape: any,
	scale: number
): Rarity
	local pad = px(shape.PaddingRight, scale)
	local padY = px(shape.PaddingY, scale)
	local gap = px(shape.IconGap, scale)
	local room = limit.height - 2 * padY
	local detailWidth, detailHeight = 0, 0
	local head = math.min(math.ceil(px(shape.HeadSize, scale) * lineHeight), room)
	if detail then
		detailWidth, detailHeight = detail.width, math.ceil(detail.height)
		local full = math.ceil(px(shape.DetailSize, scale) * lineHeight)
		head = math.min(head, math.max(math.floor(room / 2), room - full))
	end
	local row = symbol.width + gap + name.width
	local width = math.min(limit.width, math.ceil(math.max(row, detailWidth)) + 2 * pad)
	local content = head + detailHeight
	local height = math.min(limit.height, math.max(px(shape.BannerMinHeight, scale), content + 2 * padY))
	local top = math.floor((height - content) / 2)
	local x = math.floor((width - row) / 2)
	local boxWidth = limit.width - 2 * pad
	return {
		panel = { width = width, height = height },
		symbol = rect(x, top, symbolBox, head),
		-- Left aligned, so its own box may be wider than the text.
		name = rect(x + symbol.width + gap, top, boxWidth - symbolBox - gap, head),
		-- Centred text in a box centred on the panel. It stands at the top of the box, because the
		-- box is as high as the space allows and the panel only as high as the text.
		detail = rect((width - boxWidth) / 2, top + head, boxWidth, limit.height - 2 * padY - head),
	}
end

-- Left edge of a pop-up of `width`: in the middle of the screen if `area` reaches that far, else
-- as close to it as `area` allows.
function PopupShape.left(area: Rect, centre: number, width: number): number
	local most = math.max(area.x, area.x + area.width - width)
	return math.floor(math.clamp(centre - width / 2, area.x, most))
end

return table.freeze(PopupShape)
