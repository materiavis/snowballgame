--!strict
-- What every request to the server looks like: pets, eggs, upgrades and zones use this one
-- (PendingRequest holds the rules). Give a button, a message line, or both:
--   button only   "Wait…" and then the message inside the button (from 160 px width)
--   with a line   "Wait…" in the button, the message next to it (for narrow buttons)
--   line only     `waitingText` and the message on the line (a prompt has no button)
--
--   local request = Request.new({ button = buy, line = line })
--   buy.onActivated(function() request.start(function() remote:FireServer(id) end) end)
--   -- when the server's attribute shows the change: request.confirm()

local UiFolder = script.Parent.Parent
local PendingRequest = require(UiFolder:WaitForChild("PendingRequest"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Button = require(script.Parent:WaitForChild("Button"))
local MessageLine = require(script.Parent:WaitForChild("MessageLine"))

local Tokens = Theme.Tokens

export type Spec = {
	button: Button.Button?,
	line: MessageLine.MessageLine?,
	waitingText: string?, -- on the line while waiting, e.g. "Hatching…"
}
export type Request = PendingRequest.PendingRequest

local Request = {}

function Request.new(spec: Spec): Request
	local button, line = spec.button, spec.line
	assert(button or line, "Request: needs a button or a message line")

	local function onChange(phase: PendingRequest.Phase, message: string?, autoLocalize: boolean?)
		if button then
			button.setPending(phase == "Waiting")
		end
		if line then
			if phase == "Waiting" and spec.waitingText then
				line.show("Waiting", spec.waitingText)
			elseif phase == "Message" and message then
				line.show("Warning", message, nil, autoLocalize)
			else
				line.hide()
			end
		elseif button and phase == "Message" and message then
			button.showMessage(message, Tokens.Request.MessageSeconds, autoLocalize)
		end
	end

	local request = PendingRequest.new({
		timeoutSeconds = Tokens.Request.TimeoutSeconds,
		messageSeconds = Tokens.Request.MessageSeconds,
		timedOutText = Tokens.Text.TimedOut,
		failedText = Tokens.Text.Failed,
		delay = function(seconds: number, callback: () -> ())
			task.delay(seconds, callback)
		end,
		onChange = onChange,
	})
	local owner: Instance = if button then button.root else (line :: MessageLine.MessageLine).root
	owner.Destroying:Connect(request.destroy)
	return request
end

return table.freeze(Request)
