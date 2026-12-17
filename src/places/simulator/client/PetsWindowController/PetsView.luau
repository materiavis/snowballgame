--!strict
-- What the pets window shows and where it goes (concept 7.9, 8.5, ADR 0013). Pure: catalogue,
-- rarity display, texts and sizes are passed in, so the cells, their order, their states and the
-- layout are tested headless.
--
-- Display only. Inventory, slots and multiplier come from server-written player attributes; a
-- cell's state is a hint for the button, the server decides every equip.

export type Entry = { uid: string, kind: string, equipped: boolean }

export type Cell = {
	uid: string,
	kind: string,
	name: string,
	rarity: string,
	rarityName: string,
	stars: string, -- "★★★", or "" for the rarity that shows a crown instead (8.5)
	rgb: { number }, -- readable text colour of the rarity
	bonus: number,
	bonusText: string, -- "×1.22"
	equipped: boolean,
	-- Equipped: the button unequips. Equip: a slot is free. SlotsFull: the button sends nothing.
	state: "Equipped" | "Equip" | "SlotsFull",
}

export type Header = { slots: string, multiplier: string, count: string }
export type Mode = "Loading" | "Error" | "Empty" | "Pets"

export type Rect = { x: number, y: number, width: number, height: number }

export type Grid = {
	wide: boolean, -- cells carry the pet's name
	columns: number,
	cellWidth: number,
	cellHeight: number,
	gap: number,
	inset: number,
	canvas: number, -- height of all rows
	scrolls: boolean,
}
export type Detail = { picture: Rect?, name: Rect, line: Rect, message: Rect, messageCoversName: boolean, button: Rect }

export type Deps = {
	catalogue: {
		get: (kind: string) -> { name: string, egg: number, rarity: string }?,
		bonusOf: (record: any) -> number?,
		multiplierText: (value: number, decimals: number) -> string,
	},
	rarity: {
		get: (id: string) -> { name: string, stars: number, symbol: string, rgb: { number }, rank: number },
	},
	number: (value: number) -> string, -- NumberFormat.number, for multipliers from 1,000
	text: { [string]: string }, -- Config.Ui.Text
	config: any, -- Config.PetUi.PetsWindow
}

local PetsView = {}

local function fill(template: string, values: { [string]: string }): string
	return (string.gsub(template, "{(%w+)}", function(key: string): string
		return values[key] or ""
	end))
end

local function px(base: number, scale: number): number
	return math.floor(base * scale + 0.5)
end

local function multiplierText(value: number, deps: Deps): string
	return fill(deps.text.PetsBonus, {
		value = if value < 1000
			then deps.catalogue.multiplierText(value, deps.config.MultiplierDecimals)
			else deps.number(value),
	})
end

local function usedSlots(entries: { Entry }): number
	local used = 0
	for _, entry in entries do
		if entry.equipped then
			used += 1
		end
	end
	return used
end

-- Loading until every value is there: an attribute that has not arrived is not an empty inventory.
function PetsView.mode(status: any, inventory: any, slots: any, size: any, count: number): Mode
	if status == "Failed" then
		return "Error"
	elseif status ~= "Loaded" or type(inventory) ~= "string" or type(slots) ~= "number" or type(size) ~= "number" then
		return "Loading"
	end
	return if count == 0 then "Empty" else "Pets"
end

-- Without `order`: equipped first, then rarest, strongest, name, uid. With `order` (the uids as
-- shown before) every pet stays where it is and new ones go to the end, so equipping never makes
-- a cell jump.
function PetsView.cells(entries: { Entry }, slots: number?, deps: Deps, order: { string }?): { Cell }
	local full = slots == nil or usedSlots(entries) >= slots
	local cells: { Cell } = {}
	for _, entry in entries do
		local info = deps.catalogue.get(entry.kind)
		if info then
			local rarity = deps.rarity.get(info.rarity)
			local bonus = deps.catalogue.bonusOf({ kind = entry.kind }) or 0
			table.insert(
				cells,
				{
					uid = entry.uid,
					kind = entry.kind,
					name = info.name,
					rarity = info.rarity,
					rarityName = rarity.name,
					stars = if rarity.stars > 0 then rarity.symbol else "",
					rgb = rarity.rgb,
					bonus = bonus,
					bonusText = multiplierText(1 + bonus, deps),
					equipped = entry.equipped,
					state = if entry.equipped then "Equipped" elseif full then "SlotsFull" else "Equip",
				} :: Cell
			)
		end
	end
	local place: { [string]: number } = {}
	for index, uid in order or {} do
		place[uid] = index
	end
	table.sort(cells, function(a: Cell, b: Cell): boolean
		local pa, pb = place[a.uid] or math.huge, place[b.uid] or math.huge
		if pa ~= pb then
			return pa < pb
		end
		if a.equipped ~= b.equipped then
			return a.equipped
		end
		local ra, rb = deps.rarity.get(a.rarity).rank, deps.rarity.get(b.rarity).rank
		if ra ~= rb then
			return ra > rb
		end
		if a.bonus ~= b.bonus then
			return a.bonus > b.bonus
		end
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.uid < b.uid
	end)
	return cells
end

function PetsView.find(cells: { Cell }, uid: string?): Cell?
	for _, cell in cells do
		if cell.uid == uid then
			return cell
		end
	end
	return nil
end

-- What is chosen when the window opens: the best pet that can be equipped, else the first one.
function PetsView.firstChoice(cells: { Cell }): Cell?
	for _, cell in cells do
		if cell.state == "Equip" then
			return cell
		end
	end
	return cells[1]
end

-- Header values. Anything that is not loaded shows Text.Missing.
function PetsView.header(
	entries: { Entry },
	slots: any,
	multiplier: any,
	size: any,
	loaded: boolean,
	deps: Deps
): Header
	local missing = deps.text.Missing
	if not loaded or type(slots) ~= "number" or type(multiplier) ~= "number" or type(size) ~= "number" then
		return { slots = missing, multiplier = missing, count = missing }
	end
	local text = deps.config.Text
	return {
		slots = fill(text.Slots, { used = tostring(usedSlots(entries)), total = tostring(slots) }),
		multiplier = multiplierText(multiplier, deps),
		count = fill(text.Count, { count = tostring(#entries), size = tostring(size) }),
	}
end

-- Whether all three values fit one line of the window's title band at a readable size. Each value
-- gets an equal share of the line and has an icon as high as the line.
function PetsView.headerFits(header: Header, lineWidth: number, lineHeight: number, tokens: any, config: any): boolean
	local share = math.floor((lineWidth - 2 * tokens.LineItemGap) / 3) - lineHeight - tokens.LineIconGap
	local longest = config.Header.MinCharacters
	for _, text in { header.slots, header.multiplier, header.count } do
		longest = math.max(longest, utf8.len(text) or 0)
	end
	return share >= longest * config.Header.EmsPerCharacter * config.Header.MinTextSize
end

-- The PC window. Everything narrower is laid out like a phone.
function PetsView.isWide(width: number, scale: number, config: any): boolean
	return width >= config.Grid.WideFrom * scale
end

-- Columns and cell size for `count` cells in a box. The scrollbar (`bar` px) takes room only when
-- the cells do not fit. On very low screens the cells get flatter, so one row is always whole.
function PetsView.grid(width: number, height: number, count: number, scale: number, bar: number, config: any): Grid
	local c = config.Grid
	local wide = PetsView.isWide(width, scale, config)
	local gap, inset = c.Gap, c.Inset
	local minWidth = if wide then px(c.WideCellMinWidth, scale) else c.CellMinWidth
	local preferred = px(if wide then c.WideCellHeight else c.CellHeight, scale)
	local cellHeight = math.max(1, math.min(preferred, height - 2 * inset))

	local function build(inner: number): Grid
		local most = if wide then c.WideColumns else c.Columns
		local columns = math.clamp(math.floor((inner + gap) / (minWidth + gap)), 1, most)
		local rows = math.ceil(count / columns)
		return {
			wide = wide,
			columns = columns,
			cellWidth = math.max(1, math.floor((inner - (columns - 1) * gap) / columns)),
			cellHeight = cellHeight,
			gap = gap,
			inset = inset,
			canvas = if rows > 0 then 2 * inset + rows * cellHeight + (rows - 1) * gap else 0,
			scrolls = false,
		}
	end

	local whole = build(width - 2 * inset)
	if whole.canvas <= height then
		return whole
	end
	local narrower = build(width - 2 * inset - bar - c.BarGap)
	narrower.scrolls = true
	return narrower
end

function PetsView.cellRect(grid: Grid, index: number): Rect
	local column = (index - 1) % grid.columns
	local row = (index - 1) // grid.columns
	return {
		x = grid.inset + column * (grid.cellWidth + grid.gap),
		y = grid.inset + row * (grid.cellHeight + grid.gap),
		width = grid.cellWidth,
		height = grid.cellHeight,
	}
end

-- The picture in a cell: centred between the bonus and the stars (or the name), smaller on flat
-- cells, so it never runs into the text.
function PetsView.picture(width: number, height: number, scale: number, wide: boolean, config: any): Rect
	local c = config.Cell
	local bottom = height - px(c.StripHeight, scale) - (if wide then px(c.NameHeight, scale) else 0)
	local top = px(c.BonusHeight, scale)
	local free = math.max(0, bottom - top)
	local size = math.min(px(if wide then c.WidePicture else c.Picture, scale), free)
	return {
		x = math.floor((width - size) / 2),
		y = top + math.floor((free - size) / 2),
		width = size,
		height = size,
	}
end

-- The check mark's disc and the bonus beside it. The outline (`stroke` px) is drawn outside the
-- disc, and the bonus ends before it.
function PetsView.top(width: number, scale: number, stroke: number, config: any): (Rect, Rect)
	local c = config.Cell
	local outer, inset, left = px(c.Badge, scale), px(c.BadgeInset, scale), px(c.Padding, scale)
	local badgeLeft = width - inset - outer
	local disc = outer - 2 * stroke
	return { x = badgeLeft + stroke, y = inset + stroke, width = disc, height = disc }, {
		x = left,
		y = 1,
		width = math.max(0, badgeLeft - c.BadgeGap - left),
		height = px(c.BonusHeight, scale),
	}
end

-- Text size of the stars: `size` scaled, less where five of them would come too near the frame.
-- The same for every rarity.
function PetsView.starSize(width: number, scale: number, size: number, config: any): number
	local c = config.Cell
	local fits = math.floor((width - 2 * c.StarMargin) / (c.MostStars * c.StarEms))
	return math.max(c.StarMinSize, math.min(px(size, scale), fits))
end

-- The smallest scroll that shows the whole row of a cell with its frames.
function PetsView.scrollTo(grid: Grid, index: number, height: number): number
	local r = PetsView.cellRect(grid, index)
	return math.clamp(r.y + r.height + grid.inset - height, 0, math.max(0, grid.canvas - height))
end

-- First and last index of the rows in view, plus `buffer` rows on both sides.
function PetsView.visible(grid: Grid, scroll: number, height: number, count: number, buffer: number): (number, number)
	local step = grid.cellHeight + grid.gap
	local top = math.clamp(scroll, 0, math.max(0, grid.canvas - height)) - grid.inset
	local firstRow = math.max(0, math.floor(top / step) - buffer)
	local lastRow = math.floor((top + height) / step) + buffer
	return firstRow * grid.columns + 1, math.min(count, (lastRow + 1) * grid.columns)
end

-- The bar for the chosen pet: picture (wide only), name over stars and bonus, Equip button.
function PetsView.detail(width: number, height: number, scale: number, wide: boolean, config: any): Detail
	local c = config.Detail
	local gap = px(c.Gap, scale)
	local button = px(if wide then c.WideButtonWidth else c.ButtonWidth, scale)
	local left = 0
	local picture: Rect? = nil
	if wide then
		local size = math.min(height, px(c.Picture, scale))
		picture = { x = 0, y = math.floor((height - size) / 2), width = size, height = size }
		left = size + gap
	end
	local column = math.max(0, width - left - button - gap)
	local nameHeight = math.floor(height * c.NameShare)
	local line = { x = left, y = nameHeight, width = column, height = height - nameHeight }
	local coversName = column < c.MessageOneLineWidth
	return {
		picture = picture,
		name = { x = left, y = 0, width = column, height = nameHeight },
		line = line,
		message = if coversName then { x = left, y = 0, width = column, height = height } else line,
		messageCoversName = coversName,
		button = { x = width - button, y = 0, width = button, height = height },
	}
end

-- Colours of a cell from top to bottom, and behind the stars: the rarity's fill over `dark`.
function PetsView.cellTones(rarityFill: { number }, dark: { number }, config: any): ({ number }, { number }, { number })
	local function mix(share: number): { number }
		local out = {}
		for i = 1, 3 do
			out[i] = math.floor(rarityFill[i] * share + dark[i] * (1 - share) + 0.5)
		end
		return out
	end
	local c = config.Cell
	return mix(c.TintTop), mix(c.TintBottom), mix(c.StripTint)
end

return table.freeze(PetsView)
