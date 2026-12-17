--!strict
-- The harness's own task library. A wait on the test runner's thread would end `lune run tests`
-- without a failure, so it has to be an error.

local T = require("../../TestKit")
local RobloxHarness = require("./RobloxHarness")

return T.suite("Roblox harness: task", function(test)
	test("task.wait goes on after its time, inside task.spawn", function()
		local h = RobloxHarness.new()
		local steps = 0
		h.task.spawn(function()
			for _ = 1, 2 do
				h.task.wait(1)
				steps += 1
			end
		end)
		T.equal(steps, 0)
		h.advance(1)
		T.equal(steps, 1)
		h.advance(1)
		T.equal(steps, 2)
	end)

	test("task.wait anywhere else is an error, also in task.delay", function()
		local h = RobloxHarness.new()
		T.throws(function()
			h.task.wait(1)
		end, "outside task.spawn")
		h.task.delay(1, function()
			h.task.wait(1)
		end)
		T.throws(function()
			h.advance(1)
		end, "outside task.spawn")
	end)

	test("an error in a spawned thread reaches the test, before and after a wait", function()
		local h = RobloxHarness.new()
		T.throws(function()
			h.task.spawn(function()
				error("first")
			end)
		end, "first")
		h.task.spawn(function()
			h.task.wait(1)
			error("second")
		end)
		T.throws(function()
			h.advance(1)
		end, "second")
	end)
end)
