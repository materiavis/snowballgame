--!strict
-- Studio-only playtest support for EventService (ADR 0019 "Studio playtest support").
-- EventService binds it only in Studio at game.PlaceId == 0. Switches on `host`
-- (ServerScriptService), set from the server command bar:
--   EventStartIn               string, idle "": "<Kind> <seconds>" moves the next regular start
--                              of that kind to now + seconds (0 starts it at the next step);
--                              the cadence continues from there. Resets to "".
--   EventEndNow                string, idle "": "<Kind>" ends that running event now. Resets.
--   EventTimeScale             number, default 1: multiplies every interval, duration and
--                              announce lead (Config.Events.Studio range); re-plans the next
--                              starts from now.
--   EventExtraFreshSnowUserId  number, idle 0: calls EventService.StartExtraFreshSnow for the
--                              player with that UserId (the 9.3 purchase path). Resets to 0.
-- The parsers are pure (tested headless); `bind` needs a Roblox Instance.

export type Hooks = {
	startIn: (kind: string, seconds: number) -> string,
	endNow: (kind: string) -> string,
	setTimeScale: (scale: number) -> string,
	timeScale: () -> number,
	extraFreshSnow: (player: Player) -> string,
}

local START_IN = "EventStartIn"
local END_NOW = "EventEndNow"
local TIME_SCALE = "EventTimeScale"
local EXTRA_FRESH = "EventExtraFreshSnowUserId"

local EventSwitches = {}

EventSwitches.Names = table.freeze({
	StartIn = START_IN,
	EndNow = END_NOW,
	TimeScale = TIME_SCALE,
	ExtraFreshSnowUserId = EXTRA_FRESH,
})

local function isKind(kinds: { string }, name: string): boolean
	return table.find(kinds, name) ~= nil
end

-- "<Kind> <seconds>" -> kind, seconds; or nil and the problem. `maxSeconds` bounds the delay.
function EventSwitches.parseStartIn(text: any, kinds: { string }, maxSeconds: number): (string?, number?, string?)
	if type(text) ~= "string" then
		return nil, nil, "expected a string"
	end
	local kind, seconds = string.match(text, "^%s*(%a+)%s+(%S+)%s*$")
	if kind == nil or seconds == nil then
		return nil, nil, `expected "<Kind> <seconds>", got "{text}"`
	end
	if not isKind(kinds, kind) then
		return nil, nil, `unknown kind {kind} (known: {table.concat(kinds, ",")})`
	end
	local number = tonumber(seconds)
	if number == nil or number ~= number or number < 0 or number > maxSeconds then
		return nil, nil, `seconds must be a number 0..{maxSeconds}, got {seconds}`
	end
	return kind, number, nil
end

-- "<Kind>" -> kind; or nil and the problem.
function EventSwitches.parseKind(text: any, kinds: { string }): (string?, string?)
	if type(text) ~= "string" then
		return nil, "expected a string"
	end
	local kind = string.match(text, "^%s*(%a+)%s*$")
	if kind == nil or not isKind(kinds, kind) then
		return nil, `expected one of {table.concat(kinds, ",")}, got "{text}"`
	end
	return kind, nil
end

-- A scale in [min, max]; or nil and the problem.
function EventSwitches.parseScale(value: any, min: number, max: number): (number?, string?)
	if type(value) ~= "number" or value ~= value or value < min or value > max then
		return nil, `expected a number {min}..{max}, got {tostring(value)}`
	end
	return value, nil
end

local function default(host: Instance, name: string, value: any)
	if host:GetAttribute(name) == nil then
		host:SetAttribute(name, value)
	end
end

function EventSwitches.bind(host: Instance, kinds: { string }, studio: any, maxStartIn: number, hooks: Hooks)
	local Players = game:GetService("Players")
	default(host, START_IN, "")
	default(host, END_NOW, "")
	default(host, TIME_SCALE, hooks.timeScale())
	default(host, EXTRA_FRESH, 0)

	host:GetAttributeChangedSignal(START_IN):Connect(function()
		local text = host:GetAttribute(START_IN)
		if text == "" or text == nil then
			return
		end
		host:SetAttribute(START_IN, "")
		local kind, seconds, problem = EventSwitches.parseStartIn(text, kinds, maxStartIn)
		if kind == nil or seconds == nil then
			warn(`[EventService] {START_IN}: {problem}`)
			return
		end
		print(`[EventService] {START_IN} {text} -> {hooks.startIn(kind, seconds)}`)
	end)

	host:GetAttributeChangedSignal(END_NOW):Connect(function()
		local text = host:GetAttribute(END_NOW)
		if text == "" or text == nil then
			return
		end
		host:SetAttribute(END_NOW, "")
		local kind, problem = EventSwitches.parseKind(text, kinds)
		if kind == nil then
			warn(`[EventService] {END_NOW}: {problem}`)
			return
		end
		print(`[EventService] {END_NOW} {kind} -> {hooks.endNow(kind)}`)
	end)

	host:GetAttributeChangedSignal(TIME_SCALE):Connect(function()
		local value = host:GetAttribute(TIME_SCALE)
		if value == hooks.timeScale() then
			return
		end
		local scale, problem = EventSwitches.parseScale(value, studio.MinTimeScale, studio.MaxTimeScale)
		if scale == nil then
			warn(`[EventService] {TIME_SCALE}: {problem}, kept {hooks.timeScale()}`)
			host:SetAttribute(TIME_SCALE, hooks.timeScale())
			return
		end
		print(`[EventService] {TIME_SCALE} {scale} -> {hooks.setTimeScale(scale)}`)
	end)

	host:GetAttributeChangedSignal(EXTRA_FRESH):Connect(function()
		local userId = host:GetAttribute(EXTRA_FRESH)
		if userId == 0 or userId == nil then
			return
		end
		host:SetAttribute(EXTRA_FRESH, 0)
		local player = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
		if player == nil then
			warn(`[EventService] {EXTRA_FRESH}: no player with UserId {tostring(userId)}`)
			return
		end
		print(`[EventService] {EXTRA_FRESH} {player.Name} ({player.UserId}) -> {hooks.extraFreshSnow(player)}`)
	end)
end

return table.freeze(EventSwitches)
