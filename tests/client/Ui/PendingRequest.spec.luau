--!strict
-- A button that waits for the server (finding F5, ADR 0020).

local T = require("../../TestKit")
local PendingRequest = require("../../../src/client/Ui/PendingRequest")

local function setup()
	local now = 0
	local timers: { { at: number, callback: () -> () } } = {}
	local seen: { string } = {}
	local request = PendingRequest.new({
		timeoutSeconds = 5,
		messageSeconds = 2,
		timedOutText = "late",
		failedText = "failed",
		delay = function(seconds, callback)
			table.insert(timers, { at = now + seconds, callback = callback })
		end,
		onChange = function(phase, message)
			table.insert(seen, if message then `{phase}:{message}` else phase)
		end,
	})
	local function advance(seconds: number)
		now += seconds
		for index = #timers, 1, -1 do
			if timers[index].at <= now then
				table.remove(timers, index).callback()
			end
		end
	end
	return request, seen, advance
end

return T.suite("Ui PendingRequest", function(test)
	test("further presses send nothing while waiting", function()
		local request = setup()
		local sent = 0
		local function send()
			sent += 1
		end
		T.equal(request.start(send), true)
		T.equal(request.start(send), false)
		T.equal(sent, 1)
		T.equal(request.phase(), "Waiting")
	end)

	test("a confirmation ends the wait and its timeout", function()
		local request, seen, advance = setup()
		request.start(function() end)
		T.equal(request.confirm(), true)
		advance(10)
		T.equal(table.concat(seen, " "), "Waiting Idle")
		T.equal(request.confirm(), false, "nothing left to end")
	end)

	test("no answer within 5 s shows a message, then the button is back", function()
		local request, seen, advance = setup()
		request.start(function() end)
		advance(4.9)
		T.equal(request.phase(), "Waiting")
		advance(0.1)
		T.equal(request.phase(), "Message")
		advance(2)
		T.equal(table.concat(seen, " "), "Waiting Message:late Idle")
	end)

	test("a late confirmation takes the timeout message away", function()
		local request, seen, advance = setup()
		request.start(function() end)
		advance(5)
		T.equal(request.confirm(), true)
		T.equal(request.phase(), "Idle")
		advance(10)
		T.equal(table.concat(seen, " "), "Waiting Message:late Idle", "the message's timer is gone too")
		-- After the message there is nothing left to end.
		request.start(function() end)
		advance(5)
		advance(2)
		T.equal(request.confirm(), false)
		T.equal(request.phase(), "Idle")
	end)

	test("a late confirmation also ends the retry, but never a refusal", function()
		local request, _, advance = setup()
		request.start(function() end)
		advance(5)
		request.start(function() end)
		T.equal(request.confirm(), true)
		T.equal(request.phase(), "Idle")
		request.start(function() end)
		advance(5)
		request.start(function() end)
		request.reject("no")
		T.equal(request.confirm(), false)
		T.equal(request.phase(), "Message")
	end)

	test("a rejection shows its text, or the general one", function()
		local request, seen = setup()
		request.start(function() end)
		T.equal(request.reject("Not enough coins"), true)
		T.equal(request.start(function() end), true, "works again while the message shows")
		request.reject(nil)
		T.equal(table.concat(seen, " "), "Waiting Message:Not enough coins Waiting Message:failed")
	end)

	test("the timer of an earlier request never ends a later one", function()
		local request, _, advance = setup()
		request.start(function() end)
		advance(3)
		request.confirm()
		request.start(function() end)
		advance(3)
		T.equal(request.phase(), "Waiting")
		advance(2)
		T.equal(request.phase(), "Message")
	end)

	test("an answer inside send() counts", function()
		local request, _, advance = setup()
		request.start(function()
			request.confirm()
		end)
		T.equal(request.phase(), "Idle")
		advance(5)
		T.equal(request.phase(), "Idle")
	end)

	test("after destroy nothing runs any more", function()
		local request, seen, advance = setup()
		request.start(function() end)
		request.destroy()
		advance(10)
		T.equal(#seen, 1)
		T.equal(request.start(function() end), false)
		T.equal(request.confirm(), false)
	end)
end)
