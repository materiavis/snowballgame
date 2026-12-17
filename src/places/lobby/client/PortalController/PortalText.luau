--!strict
-- What the portal boards, the countdown and the status line show (concept 7.1; ADR 0015, 0027).
-- Pure: texts come from Config.Ui.Text and numbers from NumberFormat.number, both passed in, so a
-- spec checks them.

-- Open     walk in to play
-- Loading  open, but the server has no player count yet
-- Locked   open, but not for this player: the progress is not loaded (concept 6.5)
-- Closed   closed for everybody
export type State = "Open" | "Loading" | "Locked" | "Closed"
export type Board = { title: string, state: State, count: string }
-- A message for PopupController.message.
export type Status = { kind: string, text: string, icon: string? }

local PortalText = {}

local TITLE_KEYS: { [string]: string } = {
	Singleplayer = "PortalSingleplayer",
	Multiplayer = "PortalMultiplayer",
}

-- Player states (LobbyAttributes.PORTAL_STATE) with a line of text. Countdown has the ring;
-- Idle, WaitExit and Busy show nothing.
local STATUS: { [string]: { key: string, kind: string, icon: string? } } = {
	Closed = { key = "PortalClosed", kind = "Info", icon = "Lock" },
	Locked = { key = "StillLoading", kind = "Waiting" },
	Travelling = { key = "PortalTravelling", kind = "Waiting" },
}

-- `count` and `countAt` are the server's PlayerCount and PlayerCountAt. The server writes 0 and 0
-- when it binds a portal, so until the first refresh the count is unknown, not 0.
function PortalText.board(
	mode: string,
	count: any,
	countAt: any,
	closed: boolean,
	loaded: boolean,
	text: { [string]: string },
	formatNumber: (number) -> string
): Board
	local known = type(count) == "number"
		and count >= 0
		and count < math.huge
		and count % 1 == 0
		and type(countAt) == "number"
		and countAt > 0
	local key = TITLE_KEYS[mode]
	return {
		title = if key then text[key] else mode,
		state = if closed then "Closed" elseif not loaded then "Locked" elseif known then "Open" else "Loading",
		count = if known then formatNumber(count) else text.Missing,
	}
end

-- The whole seconds the countdown shows: 3, 2, 1 for a 3 s countdown, never below 1 while it
-- runs and 0 when it is over.
function PortalText.secondsShown(endsAt: number, now: number): number
	local left = endsAt - now
	if left <= 0 then
		return 0
	end
	return math.max(1, math.ceil(left - 1e-6))
end

-- The status line of a player state, or nil for none. After a failed load the HUD's load hint
-- already says why the portal is locked, so there is no second message.
function PortalText.status(state: any, loadStatus: any, text: { [string]: string }): Status?
	local entry = if type(state) == "string" then STATUS[state] else nil
	if entry == nil or (state == "Locked" and loadStatus == "Failed") then
		return nil
	end
	return { kind = entry.kind, text = text[entry.key], icon = entry.icon }
end

return table.freeze(PortalText)
