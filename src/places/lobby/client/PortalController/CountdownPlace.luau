--!strict
-- Where the countdown ring stands (ADR 0027). Pure: every place comes from Layout, which is passed
-- in, so the ring follows the HUD when that changes. It keeps clear of the balances, their "+X",
-- the places of the menu buttons to come, the joystick, the jump button and the ball zone.
-- The first place with room for MinSize wins, and the ring is as large as fits there:
--   1. Centred above the ball zone. Pop-ups belong there too, so they then have to give way
--      (PopupController.avoid).
--   2. Right of the ball zone and below the pop-ups: on low phones, where Snow Coins takes the first
--      place, and on small ones, where the "+X" leaves too little of it.
--   3. At the top, right of the "+X" and over the pop-ups: on small, nearly square screens. The
--      pop-ups it was placed over keep off `popupParts`; while the ring runs there, every pop-up
--      has to (ADR 0028: a message alone would not keep off the "+X").
-- The load hint does not count: it shows only after a failed load, and then no portal counts down.

type Rect = { x: number, y: number, width: number, height: number }
type Screen = { width: number, height: number, touch: boolean }

export type Place = {
	rect: Rect,
	scale: number,
	abovePlayer: boolean,
	-- Set for a ring at the top: what every pop-up must keep off while it runs.
	popupParts: { Rect }?,
}

local CountdownPlace = {}

-- `popupHeights`: what Layout.popup may be asked for (its `needed`), in base pixels.
function CountdownPlace.find(screen: Screen, ui: any, config: any, popupHeights: { number }, layout: any): Place
	local hud = layout.lobbyHud(screen, ui)
	local zones = layout.zones(screen, ui)
	local ball: Rect = zones.ball
	local scale: number = hud.scale
	local margin, gap = layout.px(ui.Margin, scale), layout.px(ui.Gap, scale)
	local most, least = layout.px(config.Size, scale), layout.px(config.LeastSize, scale)

	local fixed: { Rect } = layout.zoneList(zones)
	for _, list in { hud.taken, hud.reserved.menuButtons } do
		for _, part in list do
			table.insert(fixed, part)
		end
	end

	local function free(x: number, y: number, size: number, others: { Rect }): boolean
		if x < margin or y < margin or x + size > screen.width - margin or y + size > screen.height - margin then
			return false
		end
		local around = { x = x - gap, y = y - gap, width = size + 2 * gap, height = size + 2 * gap }
		for _, list in { fixed, others } do
			for _, part in list do
				if layout.overlaps(around, part) then
					return false
				end
			end
		end
		return true
	end

	-- The largest ring at a place, whose corner may depend on the size.
	local function largest(abovePlayer: boolean, others: { Rect }, at: (size: number) -> (number, number)): Place?
		for size = most, least, -1 do
			local x, y = at(size)
			if free(x, y, size, others) then
				return { rect = { x = x, y = y, width = size, height = size }, scale = scale, abovePlayer = abovePlayer }
			end
		end
		return nil
	end
	local enough = layout.px(config.MinSize, scale)
	local best: Place? = nil
	-- True if `found` is large enough; else it stays in mind in case no place is.
	local function take(found: Place?): boolean
		if found and (best == nil or found.rect.width > best.rect.width) then
			best = found
		end
		return found ~= nil and found.rect.width >= enough
	end
	local function centred(size: number): number
		return math.floor((screen.width - size) / 2)
	end

	if take(largest(true, {}, function(size: number)
		return centred(size), math.floor(ball.y - gap - size)
	end)) then
		return best :: Place
	end

	-- Every place a pop-up of the HUD may have to keep off: where a pop-up stands at its lowest.
	local hudParts: { Rect } = table.clone(hud.taken)
	table.insert(hudParts, hud.hint)
	local popups: { Rect } = {}
	local top = margin
	for _, height in popupHeights do
		local popup: Rect = layout.popup(screen, ui, hudParts, false, height).rect
		table.insert(popups, popup)
		top = math.max(top, popup.y + popup.height + gap)
	end
	local besideX, besideY = math.ceil(ball.x + ball.width + gap), math.ceil(top)
	if take(largest(false, popups, function()
		return besideX, besideY
	end)) then
		return best :: Place
	end

	local takenRight = 0
	for _, part in hud.taken do
		takenRight = math.max(takenRight, part.x + part.width)
	end
	local atTop = largest(false, popups, function(size: number)
		return math.max(centred(size), math.ceil(takenRight + gap)), math.ceil(margin)
	end)
	if atTop then
		atTop.popupParts = hudParts
	end
	take(atTop)
	return best
		or {
			rect = { x = besideX, y = besideY, width = least, height = least },
			scale = scale,
			abovePlayer = false,
		}
end

return table.freeze(CountdownPlace)
