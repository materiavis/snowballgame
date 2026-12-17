--!strict
-- Shared start of the component specs: a harness, the component set and a phone-sized ScreenGui.

local RobloxHarness = require("./RobloxHarness")

local ComponentSetup = {}

local PHONE = { 844, 390 }

function ComponentSetup.setup(): (any, any, any)
	local h = RobloxHarness.new()
	return h, h.load("Client/Ui/Components"), h.screen(PHONE[1], PHONE[2])
end

function ComponentSetup.newButton(C: any, gui: any, spec: { [string]: any }?): any
	local full: { [string]: any } = { name = "Buy", text = "Buy", zIndex = 1, variant = "Primary" }
	for key, value in spec or {} :: { [string]: any } do
		full[key] = value
	end
	local button = C.Button.new(full)
	C.place(button.root, { x = 0, y = 0, width = 160, height = 44 })
	button.root.Parent = gui
	return button
end

return table.freeze(ComponentSetup)
