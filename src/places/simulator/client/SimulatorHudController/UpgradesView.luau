--!strict
-- What each row of the Upgrades window shows (concept 7.8, ADR 0010). Pure: levels, coins and
-- the load status come from server-written player attributes and are passed in, so a headless
-- spec checks every text. Display only: whether a purchase happens is decided on the server.

export type Input = {
	-- Config.Upgrades: Order, MaxLevel, Locked
	upgrades: any,
	-- Formulas.Upgrades: cost(id, level), effect(id, level)
	formulas: any,
	-- NumberFormat.price
	formatPrice: (value: number) -> string,
	-- { Text = Config.Ui.Text, UpgradeRows = Config.UpgradeUi.UpgradeRows }
	ui: any,
	-- DataLoadStatus attribute
	status: any,
	-- Coins attribute
	coins: any,
	-- Upgrade<Id>Level attribute per id
	levels: { [string]: any },
}

-- Buy: can be bought now. TooFewCoins: the next level costs more than the balance (button
-- greyed, a tap shows missingText). Max: at MaxLevel. Locked: Config.Upgrades.Locked, shown as
-- "Coming soon" without a buy button. Unavailable: profile not loaded, no valid level yet or no
-- valid balance.
export type State = "Buy" | "TooFewCoins" | "Max" | "Locked" | "Unavailable"

export type Row = {
	id: string,
	name: string,
	icon: string, -- Config.Images name
	levelText: string,
	-- The effect now, ending in the arrow when nextText follows with the effect after the next level.
	effectText: string,
	nextText: string?,
	unitText: string,
	priceText: string,
	state: State,
	-- True only for "Buy": the client sends the request only then.
	canBuy: boolean,
	-- TooFewCoins only: coins still needed (price - Coins) and its message, e.g.
	-- "Need 1.2K more". Same price value as priceText, formatted with the same price rounding.
	missing: number?,
	missingText: string?,
}

local UpgradesView = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isLevel(value: any, maxLevel: number): boolean
	return isFinite(value) and value % 1 == 0 and value >= 0 and value <= maxLevel
end

-- Prefix .. value, value = effect * Scale at Decimals decimals ("16.16").
function UpgradesView.effectValue(format: any, effect: number): string
	return `{format.Prefix}{string.format(`%.{format.Decimals}f`, effect * format.Scale)}`
end

-- Text.UpgradeNeedMore with {amount} replaced. The amount uses price rounding (up), so the
-- message never shows less than is really missing.
function UpgradesView.missingText(template: string, amountText: string): string
	return (string.gsub(template, "{amount}", function()
		return amountText
	end))
end

function UpgradesView.row(input: Input, id: string): Row
	local ui = input.ui
	local text = ui.Text
	local format = ui.UpgradeRows[id]
	local maxLevel = input.upgrades.MaxLevel
	local level = input.levels[id]
	local locked = input.upgrades.Locked ~= nil and input.upgrades.Locked[id] == true

	local row: Row = {
		id = id,
		name = format.Name,
		icon = format.Icon,
		levelText = text.Missing,
		effectText = text.Missing,
		nextText = nil,
		unitText = format.Unit,
		priceText = text.Missing,
		state = "Unavailable",
		canBuy = false,
		missing = nil,
		missingText = nil,
	}
	local loaded = input.status == "Loaded" and isLevel(level, maxLevel)
	if loaded then
		row.levelText = `{level}/{maxLevel}`
	end
	if locked then
		-- Visible, never buyable (the server refuses with Locked as well).
		row.state = "Locked"
		row.priceText = text.UpgradeComingSoon
		if loaded then
			row.effectText = UpgradesView.effectValue(format, input.formulas.effect(id, level))
		end
		return row
	end
	if not loaded then
		return row
	end

	local now = UpgradesView.effectValue(format, input.formulas.effect(id, level))
	if level >= maxLevel then
		row.effectText = now
		row.priceText = text.UpgradeMax
		row.state = "Max"
		return row
	end

	-- The space after the arrow is the gap between the two labels.
	row.effectText = (string.gsub(`{now}{text.UpgradeArrow}`, "%s+$", ""))
	row.nextText = UpgradesView.effectValue(format, input.formulas.effect(id, level + 1))
	-- One price value feeds both the shown price and the missing amount.
	local price = input.formulas.cost(id, level + 1)
	row.priceText = input.formatPrice(price)
	local coins = input.coins
	if not isFinite(coins) or coins < 0 then
		row.priceText = text.Missing
		return row
	end
	-- The real coin check is on the server; this only says whether a click can succeed.
	if coins >= price then
		row.state = "Buy"
		row.canBuy = true
	else
		row.state = "TooFewCoins"
		row.missing = price - coins
		row.missingText = UpgradesView.missingText(text.UpgradeNeedMore, input.formatPrice(price - coins))
	end
	return row
end

function UpgradesView.rows(input: Input): { Row }
	local rows = {}
	for _, id in input.upgrades.Order do
		table.insert(rows, UpgradesView.row(input, id))
	end
	return rows
end

export type Rect = { x: number, y: number, width: number, height: number }
-- Wide: effect and unit on one line. Compact: the unit under the effect. Narrow: also no picture
-- column; the picture stands before the name and the level before the unit.
export type Mode = "Wide" | "Compact" | "Narrow"
export type ListLayout = {
	mode: Mode,
	x: number,
	y: number,
	width: number,
	height: number, -- of one row
	step: number, -- from one row to the next
	canvas: number,
	gap: number, -- between texts on one line
	dot: number,
	-- Inside a row. The texts start at their rect's left edge.
	picture: Rect,
	name: Rect,
	level: Rect,
	effect: Rect,
	unit: Rect, -- wide: the line of the effect, the unit follows the numbers
	message: Rect,
	buy: Rect,
	max: Rect, -- "MAX" instead of the button; narrower in narrow lists
}
export type ListInput = {
	-- The window's content box.
	width: number,
	height: number,
	button: number, -- Layout.button, at least MinTouchTarget
	scale: number,
	rows: number,
	config: any, -- Config.UpgradeUi.UpgradesWindow
	textSize: any, -- Config.Ui.TextSize
	bar: number, -- width of the scrollbar
}

local function rect(x: number, y: number, width: number, height: number): Rect
	return { x = x, y = y, width = math.max(0, width), height = math.max(0, height) }
end

-- How much higher every card gets so the list is cut inside a card, see Config Peek.
function UpgradesView.stretch(shown: number, height: number, gap: number, peek: number): number
	local full = math.floor(shown / (height + gap))
	local rest = shown - full * (height + gap)
	if full > 0 and rest < peek then
		-- Too little of the next card: cut the one before it instead.
		full -= 1
		rest += height + gap
	end
	-- Every card above moves the cut one down, and the cut one grows as well.
	return math.max(0, math.ceil((rest - height + peek) / (full + 1)))
end

-- The list and the parts of one row. The buy button is as high as Layout.button, so it keeps the
-- 44 px floor; a window too narrow for its width gives it half the row.
function UpgradesView.layout(input: ListInput): ListLayout
	local config, scale, button = input.config, input.scale, input.button
	local function px(base: number): number
		return math.floor(base * scale + 0.5)
	end
	local function line(base: number): number
		return math.ceil(px(base) * config.LineHeight)
	end
	local nameH = line(input.textSize.Body)
	local effectH = line(input.textSize.Hint)
	local captionH = line(input.textSize.Caption)
	local padding, column = px(config.RowPadding), px(config.ColumnGap)
	local edge = config.Edge

	local listWidth = input.width - 2 * edge
	local scrollWidth = input.width - edge - config.ScrollGap - input.bar
	local mode: Mode = if listWidth >= px(config.CompactBelow)
		then "Wide"
		elseif scrollWidth >= px(config.NarrowBelow) then "Compact"
		else "Narrow"
	local wide, narrow = mode == "Wide", mode == "Narrow"

	-- How far down the next line starts. Only compact cards set their lines closer than the boxes are
	-- high; the boxes then overlap by `lap`, which is empty in both.
	local function pitch(base: number, box: number): number
		return if mode == "Compact" then math.floor(px(base) * config.LinePitch + 0.5) else box
	end
	local nameStep, effectStep = pitch(input.textSize.Body, nameH), pitch(input.textSize.Hint, effectH)
	local captionStep = pitch(input.textSize.Caption, captionH)
	local lap = math.floor((effectH - effectStep) / 2)
	-- The message under the name has two lines where the window is narrow.
	local message = if wide
		then effectH
		elseif narrow then 2 * effectH
		else math.ceil(2 * config.MessageFloor * config.LineHeight)
	local block = nameStep + effectStep + (if wide then 0 else captionStep)
	local messageEnd = nameStep - lap + message
	local height = if mode == "Compact"
		then math.max(math.max(button, block) + 2 * padding, messageEnd + lap)
		else math.max(button, block, messageEnd) + 2 * padding
	local rowGap = px(if mode == "Compact" then config.CompactRowGap else config.RowGap)
	-- The bar takes room only where the rows really scroll.
	local scrolls = input.rows * (height + rowGap) - rowGap + 2 * edge > input.height
	if scrolls then
		height += UpgradesView.stretch(input.height - edge, height, rowGap, config.Peek)
	end
	local width = if scrolls then scrollWidth else listWidth
	local step = height + rowGap
	local canvas = input.rows * step - rowGap + 2 * edge

	local inset = px(config.ButtonInset)
	local function right(size: number): Rect
		local clamped = math.max(button, math.min(size, math.floor(width / 2)))
		return rect(width - inset - clamped, math.floor((height - button) / 2), clamped, button)
	end
	local columnWidth = px(config.PictureColumn)
	local info = padding + column + (if narrow then 0 else columnWidth + (if wide then 2 * column else 0))
	local buy = right(math.floor(config.BuyEms * px(input.textSize.KeyValue) + 0.5))
	local effectWidth = config.EffectEms * px(input.textSize.Hint) + px(config.TextGap)
	if narrow or buy.x - column - info < effectWidth then
		buy = right(px(config.NarrowBuyWidth))
	end
	if not narrow then
		local spare = math.floor(buy.x - 2 * column - info - effectWidth)
		local grow = math.clamp(spare, 0, px(config.PictureSpare))
		columnWidth += grow
		info += grow
	end
	local max = if narrow then right(px(config.NarrowMaxWidth)) else buy

	-- The first line's top, high enough for the message to end inside the card.
	local top =
		math.min(math.floor((height - math.max(block, if narrow then messageEnd else 0)) / 2), height - messageEnd)
	local nameY = math.max(0, top - math.floor((nameH - nameStep) / 2))
	local effectY = top + nameStep - lap
	local captionY = top + nameStep + effectStep - math.floor((captionH - captionStep) / 2)
	local picture: Rect
	local level: Rect
	if narrow then
		local size = px(config.NarrowPicture)
		picture = rect(info, nameY + math.floor((nameH - size) / 2), size, size)
		level = rect(info, captionY, buy.x - column - info, captionH)
	else
		local size = px(config.Picture)
		local pictureTop = math.floor((height - size - captionH) / 2)
		picture = rect(padding + math.floor((columnWidth - size) / 2), pictureTop, size, size)
		-- The longest levels use the padding too.
		level = rect(1, pictureTop + size, padding + columnWidth - 1, captionH)
	end
	local nameX = if narrow then picture.x + picture.width + column else info
	local infoWidth = buy.x - column - info
	local effect = rect(info, effectY, infoWidth, effectH)
	return {
		mode = mode,
		x = edge,
		y = edge,
		width = width,
		height = height,
		step = step,
		canvas = canvas,
		gap = px(config.TextGap),
		dot = px(config.Dot),
		picture = picture,
		name = rect(nameX, nameY, buy.x - column - nameX, nameH),
		level = level,
		effect = effect,
		unit = if wide then effect else rect(info, captionY, infoWidth, captionH),
		message = rect(info, effectY, infoWidth, if wide then effectH else height - effectY),
		buy = buy,
		max = max,
	}
end

return table.freeze(UpgradesView)
