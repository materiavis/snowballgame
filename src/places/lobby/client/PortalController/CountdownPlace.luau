--!strict
-- Where the countdown ring stands (ADR 0024). Pure: every place comes from Layout, which is passed
-- in, so the ring follows the HUD when that changes. It keeps clear of everything the Lobby HUD lists
-- (balances with their "+X", load hint, places of the menu buttons to come), the joystick, the jump
-- button and the ball zone.
--   1. Centred above the ball zone, as large as fits. Pop-ups belong there too, so they then have to
--      give way (PopupController.avoid).
--   2. Where that leaves less than AboveMinSize (phones on their side), right of the ball zone and below the pop-ups.

type Rect = { x: number, y: number, width: number, height: number }
type Screen = { width: number, height: number, touch: boolean }

export type Place = { rect: Rect, scale: number, abovePlayer: boolean }

local CountdownPlace = {}

-- `popupHeights`: what Layout.popup may be asked for (its `needed`), in base pixels.
function CountdownPlace.find(screen: Screen, ui: any, config: any, popupHeights: { number }, layout: any): Place
	local hud = layout.lobbyHud(screen, ui)
	local zones = layout.zones(screen, ui)
	local ball: Rect = zones.ball
	local scale: number = hud.scale
	local margin, gap = layout.px(ui.Margin, scale), layout.px(ui.Gap, scale)
	local most, least = layout.px(config.Size, scale), layout.px(config.MinSize, scale)

	local fixed: { Rect } = layout.zoneList(zones)
	-- The same places PopupController gets from the HUD.
	local hudParts: { Rect } = table.clone(hud.taken)
	table.insert(hudParts, hud.hint)
	for _, list in { hudParts, hud.reserved.menuButtons } do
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
	local function place(x: number, y: number, size: number, abovePlayer: boolean): Place
		return { rect = { x = x, y = y, width = size, height = size }, scale = scale, abovePlayer = abovePlayer }
	end

	local function above(smallest: number): Place?
		for size = most, smallest, -1 do
			local x, y = math.floor((screen.width - size) / 2), math.floor(ball.y - gap - size)
			if free(x, y, size, {}) then
				return place(x, y, size, true)
			end
		end
		return nil
	end
	local large = above(layout.px(config.AboveMinSize, scale))
	if large then
		return large
	end

	local popups: { Rect } = {}
	local top = margin
	for _, height in popupHeights do
		local popup: Rect = layout.popup(screen, ui, hudParts, false, height).rect
		table.insert(popups, popup)
		top = math.max(top, popup.y + popup.height + gap)
	end
	local x = math.ceil(ball.x + ball.width + gap)
	top = math.ceil(top)
	for size = most, least, -1 do
		if free(x, top, size, popups) then
			return place(x, top, size, false)
		end
	end
	return above(least) or place(x, top, least, false)
end

return table.freeze(CountdownPlace)
