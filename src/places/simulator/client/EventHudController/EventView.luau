--!strict
-- What the event countdown shows (concept 7.11, ADR 0019). Pure: the replicated state, the
-- server time and the configs are passed in, so tests check texts and layout headless.
--
-- The "Next" row always shows the next event and the time until it. Each running event gets a
-- row under it with its effect and the time left; an extra Fresh Snow names its buyer.

export type Rect = { x: number, y: number, width: number, height: number }
export type KindState = { nextAt: number?, endsAt: number?, buyer: string? }
export type State = { [string]: KindState }
export type Row = { kind: string, caption: string, value: string, seconds: number }
export type View = { next: Row?, active: { Row } }

local EventView = {}

local function finite(value: any): number?
	if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return nil
end

-- The state of every kind from the folder's attributes (`get(name)`); anything that is not a
-- finite number (or a string for the buyer) counts as unknown.
function EventView.read(get: (name: string) -> any, kinds: { string }): State
	local state: State = {}
	for _, kind in kinds do
		local buyer = get(`{kind}Buyer`)
		state[kind] = {
			nextAt = finite(get(`{kind}NextAt`)),
			endsAt = finite(get(`{kind}EndsAt`)),
			buyer = if type(buyer) == "string" and buyer ~= "" then buyer else nil,
		}
	end
	return state
end

-- Whole seconds, rounded up (a countdown never shows 0:00 while time is left): "m:ss", or
-- "h:mm:ss" from one hour on.
function EventView.clock(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	local hours = total // 3600
	local minutes = (total % 3600) // 60
	local secs = total % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, secs)
	end
	return string.format("%d:%02d", minutes, secs)
end

local function fill(template: string, values: { [string]: string }): string
	return (string.gsub(template, "{(%a+)}", function(key: string): string
		return values[key] or `\{{key}\}`
	end))
end

local function multiplierText(value: number): string
	return string.format("%g", value)
end

-- `multipliers`: kind -> effect factor (Fresh Snow growth, Golden Snow coins).
function EventView.build(
	state: State,
	now: number,
	kinds: { string },
	text: any,
	multipliers: { [string]: number }
): View
	local active: { Row } = {}
	local nextRow: Row? = nil
	for _, kind in kinds do
		local entry = state[kind]
		if entry == nil then
			continue
		end
		local endsAt = entry.endsAt
		if endsAt and endsAt > now then
			local caption = if kind == "FreshSnow" and entry.buyer
				then fill(text.EventActiveGift, { name = entry.buyer })
				else fill(text[`EventActive{kind}`] or kind, { value = multiplierText(multipliers[kind] or 1) })
			table.insert(active, {
				kind = kind,
				caption = caption,
				value = fill(text.EventTimeLeft, { time = EventView.clock(endsAt - now) }),
				seconds = endsAt - now,
			})
		end
		local nextAt = entry.nextAt
		if nextAt and (nextRow == nil or nextAt - now < (nextRow :: Row).seconds) then
			nextRow = {
				kind = kind,
				caption = fill(text.EventNextCaption, { name = text[`Event{kind}`] or kind }),
				value = EventView.clock(nextAt - now),
				seconds = nextAt - now,
			}
		end
	end
	return { next = nextRow, active = active }
end

-- Rows top right, under the top row (the load hint's row), against the right margin.
-- `Layout` is src/client/Ui/Layout (passed in, so this module stays requirable headless).
function EventView.layout(Layout: any, screen: any, ui: any, rows: number): { Rect }
	local scale = Layout.scale(screen, ui)
	local button = Layout.button(screen, ui)
	local margin = Layout.px(ui.Margin, scale)
	local gap = Layout.px(ui.Gap, scale)
	local rowGap = Layout.px(ui.EventHud.RowGap, scale)
	local width = math.min(Layout.px(ui.EventHud.Width, scale), screen.width - 2 * margin)
	local x = screen.width - margin - width
	local rects = {}
	for index = 1, rows do
		local y = margin + button + gap + (index - 1) * (button + rowGap)
		table.insert(rects, { x = x, y = y, width = width, height = button })
	end
	return rects
end

return table.freeze(EventView)
