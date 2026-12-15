--!strict
-- Waiting for the server on buttons and message lines, and the window's title band (ADR 0020).

local T = require("../../TestKit")
local ComponentSetup = require("./ComponentSetup")
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

local setup, newButton = ComponentSetup.setup, ComponentSetup.newButton

return T.suite("Ui Component requests and title band (ADR 0020)", function(test)
	test("a request waits, survives a refresh, times out and works again", function()
		local h, C, gui = setup()
		local button = newButton(C, gui)
		local request = C.Request.new({ button = button })
		local sent = 0
		button.onActivated(function()
			request.start(function()
				sent += 1
			end)
		end)
		h.fire(button.root, "Activated")
		h.fire(button.root, "Activated")
		T.equal(sent, 1, "requests")
		T.equal(button.root.Label.Text, UiTheme.Text.Waiting)
		T.equal(#h.tweens() > 0, true, "spinner")
		button.setState("Normal")
		T.equal(button.state(), "Waiting", "a refresh does not end the wait")
		h.advance(UiTheme.Request.TimeoutSeconds)
		T.equal(button.root.Label.Text, UiTheme.Text.TimedOut)
		h.fire(button.root, "Activated")
		T.equal(sent, 2, "works again")
		request.confirm()
		T.equal(button.root.Label.Text, "Buy")
		h.finishTweens()
		T.equal(#h.tweens(), 0, "nothing runs on")
	end)

	test("a message line next to the button takes the message", function()
		local h, C, gui = setup()
		local button = newButton(C, gui)
		local line = C.MessageLine.new("Message", 1)
		line.root.Parent = gui
		line.layout(0, 50, 200, 20, 1)
		local request = C.Request.new({ button = button, line = line })
		request.start(function() end)
		T.equal(button.root.Label.Text, UiTheme.Text.Waiting)
		T.equal(line.root.Visible, false)
		request.reject("Not enough coins")
		T.equal(button.root.Label.Text, "Buy", "the button works again")
		T.equal(line.root.Message.Text, "Not enough coins")
		T.equal(line.root.IconSlot.Icon:GetAttribute("Icon"), "Warning")
		h.advance(UiTheme.Request.MessageSeconds)
		T.equal(line.root.Visible, false)
	end)

	test("a request without a button waits and fails on its line", function()
		local h, C, gui = setup()
		local line = C.MessageLine.new("Message", 1)
		line.root.Parent = gui
		local request = C.Request.new({ line = line, waitingText = "Hatching…" })
		request.start(function() end)
		T.equal(line.root.Message.Text, "Hatching…")
		T.equal(#h.tweens(), 1, "spinner")
		h.advance(UiTheme.Request.TimeoutSeconds)
		T.equal(line.root.Message.Text, UiTheme.Text.TimedOut)
		T.equal(#h.tweens(), 0)
		request.start(function() end)
		request.confirm()
		T.equal(line.root.Visible, false)
		T.throws(function()
			C.Request.new({})
		end, "button or a message line")
	end)

	test("a narrow waiting button shows its spinner in the middle", function()
		local h, C, gui = setup()
		local button = newButton(C, gui)
		C.place(button.root, { x = 0, y = 0, width = 77, height = 45 })
		h.layout(gui)
		button.setState("Waiting")
		h.layout(gui)
		T.equal(button.root.Label.Visible, false)
		local x, _, w = h.rect(button.root.IconSlot)
		T.near(x + w / 2, 77 / 2, 0.5)
		button.setState("Normal")
		T.equal(button.root.Label.Visible, true)
	end)

	test("the snow never touches the title or the second line", function()
		for _, screen in { { 667, 317, true }, { 844, 390, true }, { 1920, 1080, false } } do
			local h, C = setup()
			local Layout = h.load("Client/Ui/Layout")
			local size = { width = screen[1], height = screen[2], touch = screen[3] }
			local gui = h.screen(size.width, size.height)
			local scale = Layout.scale(size, Ui)
			local window = C.window("Window", "Upgrades")
			window.root.Parent = gui
			C.applyWindow(window, Layout.window(size, Ui), scale)
			local content = window.content.Size
			local function checkSnow(label: string)
				h.layout(gui)
				local lowest = 0
				for index in UiTheme.Window.Drips do
					local _, y, _, height = h.rect(window.root.SnowCap:FindFirstChild(`Drip{index}`))
					lowest = math.max(lowest, y + height)
				end
				local _, y, _, height = h.rect(window.title)
				local textHeight = window.title:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
				T.isTrue(textHeight <= height, `{label}: the title has its full size`)
				T.isTrue(lowest <= y + (height - textHeight) / 2, `{label}: snow at {lowest}, title at {y}`)
				local _, capY = h.rect(window.root.SnowCap)
				T.isTrue(capY >= 0, `{label}: the snow stays on the screen`)
			end
			checkSnow("title")
			window.setLine({ { icon = "Check", text = "2/3" }, { icon = "Coins", text = "×1.57" } })
			checkSnow("chips")
			local _, titleY, _, titleH = h.rect(window.title)
			local _, lineY, _, lineH = h.rect(window.root.Line)
			local _, bandY = h.rect(window.root.HeaderLine)
			T.isTrue(lineY >= titleY + titleH and lineY + lineH <= bandY, "the line sits between title and band edge")
			T.equal(window.root.Line.Chips.Chip2.Value.Text, "×1.57")
			T.equal(window.content.Size, content, "the content box does not change")
			window.setLine("3 of 10 zones")
			T.equal(window.root.Line.Text.Text, "3 of 10 zones")
			T.equal(window.root.Line.Chips.Visible, false)
			window.setLine(nil)
			T.equal(window.root.Line.Visible, false)
			checkSnow("title again")
		end
	end)
end)
