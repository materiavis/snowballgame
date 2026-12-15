--!strict
-- One request to the server and what its button shows meanwhile (ADR 0020, finding F5). Pure:
-- the timer is passed in, the caller sends the remote and says when the server answered.
--
--   Idle --start--> Waiting --confirm--> Idle
--                   Waiting --reject / no answer for timeoutSeconds--> Message --> Idle
--                   Message after a timeout --confirm--> Idle
--
-- While Waiting, start() sends nothing, so a double tap is one request. While the message
-- shows, the button already works again. The server decides everything; confirm() means "the
-- server's state changed as asked" (e.g. its attribute arrived), never a guess by the client.
-- It may come after the timeout: then it takes "Try again." away, because trying again would
-- ask for the same thing twice. Only the server can rule out a second purchase.

export type Phase = "Idle" | "Waiting" | "Message"
export type Options = {
	timeoutSeconds: number,
	messageSeconds: number,
	timedOutText: string,
	failedText: string,
	-- task.delay in the game, a fake clock in tests.
	delay: (seconds: number, callback: () -> ()) -> (),
	-- Called on every change. In the phase Message with its text, and whether it may translate.
	onChange: (phase: Phase, message: string?, autoLocalize: boolean?) -> (),
}
export type PendingRequest = {
	-- Runs send() and waits. False, without sending, while a request is still open.
	start: (send: () -> ()) -> boolean,
	-- The server did it. False when there was nothing to end: no request, or a refused one.
	confirm: () -> boolean,
	-- The server refused. Shows `message`, or the general failure text. `autoLocalize` false when
	-- the message carries a value.
	reject: (message: string?, autoLocalize: boolean?) -> boolean,
	phase: () -> Phase,
	-- Stops for good: no callback runs any more. Call it when the UI is destroyed.
	destroy: () -> (),
}

local PendingRequest = {}

function PendingRequest.new(options: Options): PendingRequest
	local phase: Phase = "Idle"
	local destroyed = false
	local timedOut = false -- the message on show is about a missing answer
	-- Every change invalidates the timers of the phase before.
	local token = 0

	local function enter(nextPhase: Phase, message: string?, autoLocalize: boolean?)
		token += 1
		phase = nextPhase
		timedOut = false
		options.onChange(nextPhase, message, autoLocalize)
	end

	local function after(seconds: number, callback: () -> ())
		local mine = token
		options.delay(seconds, function()
			if not destroyed and mine == token then
				callback()
			end
		end)
	end

	local function show(message: string, autoLocalize: boolean)
		enter("Message", message, autoLocalize)
		after(options.messageSeconds, function()
			enter("Idle", nil)
		end)
	end

	local function start(send: () -> ()): boolean
		if destroyed or phase == "Waiting" then
			return false
		end
		enter("Waiting", nil)
		after(options.timeoutSeconds, function()
			show(options.timedOutText, true)
			timedOut = true
		end)
		send()
		return true
	end

	local function confirm(): boolean
		if destroyed or not (phase == "Waiting" or timedOut) then
			return false
		end
		enter("Idle", nil)
		return true
	end

	local function reject(message: string?, autoLocalize: boolean?): boolean
		if destroyed or phase ~= "Waiting" then
			return false
		end
		show(message or options.failedText, autoLocalize ~= false)
		return true
	end

	return table.freeze({
		start = start,
		confirm = confirm,
		reject = reject,
		phase = function(): Phase
			return phase
		end,
		destroy = function()
			destroyed = true
		end,
	})
end

return table.freeze(PendingRequest)
