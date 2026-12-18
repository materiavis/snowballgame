--!strict
-- Where the parts of the egg station go (ADR 0008 layout rules). Pure: the screen, Layout and the
-- configs are passed in, every result is in pixels, so tests check real screens headless.

export type Rect = { x: number, y: number, width: number, height: number }
export type Row = { paw: Rect, name: Rect, stars: Rect, rarityName: Rect?, chance: Rect }
export type Card = {
	width: number,
	height: number, -- without the message line
	messageHeight: number, -- what the message line adds below; 0 in the compact card
	header: Rect?,
	rows: { Row },
	dividers: { Rect },
	message: Rect?,
}
export type Dock = {
	rect: Rect, -- with room for the message line; the card grows into it downwards
	-- There is no room beside the boosts and events: they step aside while the card shows.
	coversEvents: boolean,
	compact: boolean, -- the full card would reach the jump button
}

local EggLayout = {}

local function rect(x: number, y: number, width: number, height: number): Rect
	return { x = x, y = y, width = math.max(0, width), height = math.max(0, height) }
end

-- `docked`: with the header and the message line. `wide`: rarity names too (world card on PC).
-- `compact`: docked on a small phone.
function EggLayout.card(
	Layout: any,
	scale: number,
	width: number,
	rows: number,
	docked: boolean,
	wide: boolean,
	compact: boolean,
	config: any
): Card
	local function px(base: number): number
		return Layout.px(base, scale)
	end
	local padX, padY, gap = px(config.PaddingX), px(config.PaddingY), px(config.Gap)
	local inner = width - 2 * padX
	local rowHeight =
		px(if wide then config.WideRowHeight elseif compact then config.CompactRowHeight else config.RowHeight)
	local top = padY + if docked then px(config.HeaderHeight) else 0
	local paw = px(config.Paw)
	local chanceWidth = math.max(px(config.ChanceWidth), config.ChanceLeast)
	local starsWidth = math.max(px(config.StarsWidth), config.StarsLeast)

	local list: { Row } = {}
	local dividers: { Rect } = {}
	for index = 1, rows do
		local y = top + (index - 1) * rowHeight
		local chanceX = padX + inner - chanceWidth
		local rarityX = chanceX
		local rarityName: Rect? = nil
		if wide then
			rarityX = chanceX - px(config.RarityWidth)
			rarityName = rect(rarityX, y, px(config.RarityWidth), rowHeight)
		end
		local starsX = rarityX - gap - starsWidth
		local nameX = padX + paw + gap
		table.insert(list, {
			paw = rect(padX, y + (rowHeight - paw) // 2, paw, paw),
			name = rect(nameX, y, starsX - gap - nameX, rowHeight),
			stars = rect(starsX, y, starsWidth, rowHeight),
			rarityName = rarityName,
			chance = rect(chanceX, y, chanceWidth, rowHeight),
		})
		if index > 1 then
			table.insert(dividers, rect(padX, y, inner, 1))
		end
	end
	local height = top + rows * rowHeight + padY
	local messageHeight = if docked and not compact then px(config.MessageHeight) else 0
	return {
		width = width,
		height = height,
		messageHeight = messageHeight,
		header = if docked then rect(padX, padY, inner, px(config.HeaderHeight)) else nil,
		rows = list,
		dividers = dividers,
		message = if not docked
			then nil
			elseif compact then rect(padX, padY, inner, px(config.HeaderHeight))
			else rect(padX, height - padY, inner, messageHeight),
	}
end

-- The boosts and events at the top right, at their largest.
function EggLayout.eventArea(Layout: any, screen: any, ui: any, config: any): Rect
	local scale = Layout.scale(screen, ui)
	local button = Layout.button(screen, ui)
	local margin = Layout.px(ui.Margin, scale)
	local width = Layout.px(config.EventWidth, scale)
	return rect(
		screen.width - margin - width,
		margin + button + Layout.px(ui.Gap, scale),
		width,
		config.EventRows * button + (config.EventRows - 1) * Layout.px(config.EventRowGap, scale)
	)
end

-- Touch: at the right edge under the top row, off the joystick, the jump button, the ball and the
-- top-centre HUD; where its full height would reach the jump button, as the compact card. Mouse and controller: right of the ball. If the event area is there, the card
-- goes below it, or stays and says so when that would reach the jump button or leave the screen.
function EggLayout.dock(Layout: any, screen: any, ui: any, fullHeight: number, compactHeight: number, config: any): Dock
	local scale = Layout.scale(screen, ui)
	local margin = Layout.px(ui.Margin, scale)
	local gap = Layout.px(ui.Gap, scale)
	local zones = Layout.zones(screen, ui)
	local width =
		math.min(Layout.px(if screen.touch then config.TouchWidth else config.Width, scale), screen.width - 2 * margin)
	local room = math.floor(screen.width - margin - gap - zones.ball.x - zones.ball.width)
	width = math.min(width, math.max(room, Layout.px(config.MinWidth, scale)))
	-- Rather right up to the ball zone than over it.
	if width > room + gap and room + gap >= Layout.px(config.LeastWidth, scale) then
		width = room + gap
	end
	local right = screen.width - margin - width
	local top = margin + Layout.button(screen, ui) + gap
	-- The top centre of the HUD can reach down beside the card: then the card starts under it.
	local centre = EggLayout.hudParts(Layout, screen, ui)[1]
	if right < centre.x + centre.width + gap then
		top = math.max(top, centre.y + centre.height + gap)
	end
	local jump = zones.jump
	local compact = jump ~= nil and top + fullHeight + gap > jump.y and right + width + gap > jump.x
	local height = if compact then compactHeight else fullHeight
	local place = if screen.touch
		then rect(right, top, width, height)
		else rect(
			math.min(right, math.ceil(zones.ball.x + zones.ball.width + margin)),
			math.ceil(zones.ball.y),
			width,
			height
		)
	local events = EggLayout.eventArea(Layout, screen, ui, config)
	if not Layout.overlaps(place, events) then
		return { rect = place, coversEvents = false, compact = compact }
	end
	local below = rect(place.x, events.y + events.height + gap, width, height)
	local limit = if jump and below.x + below.width > jump.x then jump.y - gap else screen.height - margin
	if below.y + below.height <= limit then
		return { rect = below, coversEvents = false, compact = compact }
	end
	return { rect = place, coversEvents = true, compact = compact }
end

-- The HUD parts something at the station must not stand under: coins, menu buttons, and the top
-- centre from the ball size to the zone name. The hint does not count, it only shows without a balance.
function EggLayout.hudParts(Layout: any, screen: any, ui: any): { Rect }
	local hud = Layout.hud(screen, ui, #ui.LeftButtons)
	local size, zone = hud.ballSize, hud.zoneName
	local x = math.min(size.x, zone.x)
	local right = math.max(size.x + size.width, zone.x + zone.width)
	local parts = { rect(x, size.y, right - x, zone.y + zone.height - size.y), hud.coins }
	for _, button in hud.menuButtons do
		table.insert(parts, button)
	end
	return parts
end

-- The pet's circle and card with their edges, around the middle of the reveal.
function EggLayout.revealBox(Layout: any, scale: number, centre: { x: number, y: number }, config: any): Rect
	local lines = config.Lines
	local cardHeight = lines.New + lines.Name + lines.Rarity + lines.Bonus + 2 * config.CardPaddingY
	local top = config.CircleY - config.Circle / 2
	local width, edge = Layout.px(config.CardWidth, scale), config.Edge
	return rect(
		centre.x - width / 2 - edge,
		centre.y + top * scale - edge,
		width + 2 * edge,
		(config.CardTop + cardHeight - top) * scale + 2 * edge
	)
end

-- The reveal belongs to the station. Where the player could not see all of it there, because of the
-- screen's edge or the HUD (which is drawn above it), it stands on the screen instead.
function EggLayout.inSight(Layout: any, screen: any, ui: any, box: Rect): boolean
	local margin = Layout.px(ui.Margin, Layout.scale(screen, ui))
	for _, part in EggLayout.hudParts(Layout, screen, ui) do
		if Layout.overlaps(box, part) then
			return false
		end
	end
	return box.x >= margin
		and box.y >= margin
		and box.x + box.width <= screen.width - margin
		and box.y + box.height <= screen.height - margin
end

-- Whether a running reveal can still be seen. The player may walk and look round a little, so only
-- the pet's picture and the middle count: on the screen and not behind a part of the HUD.
function EggLayout.stillSeen(Layout: any, screen: any, ui: any, box: Rect, config: any): boolean
	local middle = rect(box.x + box.width / 2, box.y + box.height / 2, 1, 1)
	local scale = Layout.scale(screen, ui)
	local picture = config.Circle * config.Paw * scale
	local circleY = box.y + config.Edge + config.Circle * scale / 2
	local pet = rect(middle.x - picture / 2, circleY - picture / 2, picture, picture)
	for _, part in EggLayout.hudParts(Layout, screen, ui) do
		if Layout.overlaps(middle, part) or Layout.overlaps(pet, part) then
			return false
		end
	end
	return Layout.overlaps(middle, rect(0, 0, screen.width, screen.height))
end

-- The middle point of a reveal that stands on the screen: circle and card in the middle of the
-- screen, or just under the top centre of the HUD where that reaches further down.
function EggLayout.revealCentre(Layout: any, screen: any, ui: any, config: any): { x: number, y: number }
	local scale = Layout.scale(screen, ui)
	local box = EggLayout.revealBox(Layout, scale, { x = 0, y = 0 }, config)
	local top = EggLayout.hudParts(Layout, screen, ui)[1]
	local y = math.max((screen.height - box.height) / 2, top.y + top.height + Layout.px(ui.Gap, scale))
	-- On the smallest phones a little to the right, off the joystick.
	local joystick = Layout.zones(screen, ui).joystick
	local x = screen.width / 2
	if joystick and y + box.height > joystick.y then
		x = math.max(x, joystick.x + joystick.width + box.width / 2)
	end
	return { x = math.ceil(x), y = math.ceil(y - box.y) }
end

-- Whether the Legendary or Secret banner would touch the pet. It then waits for the end.
function EggLayout.bannerMeets(Layout: any, screen: any, ui: any, box: Rect, config: any): boolean
	local scale = Layout.scale(screen, ui)
	local gap = Layout.px(ui.Gap, scale)
	local hud = Layout.hud(screen, ui, 0)
	local area = Layout.popup(screen, ui, { hud.coins, hud.ballSize, hud.zoneName }, false, config.BannerHeight).rect
	local width = Layout.px(config.BannerWidth, scale)
	local banner = rect(
		(screen.width - width) / 2 - gap,
		area.y - gap,
		width + 2 * gap,
		Layout.px(config.BannerHeight, scale) + 2 * gap
	)
	return Layout.overlaps(banner, box)
end

return table.freeze(EggLayout)
