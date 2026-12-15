--!strict
-- The component set on real Instances (ADR 0020): what each part shows per state, that nothing
-- keeps a Roblox default look, and that motion and connections end. See RobloxHarness for what a
-- headless run can and cannot show.

local T = require("../../TestKit")
local RobloxHarness = require("./RobloxHarness")
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

local PHONE = { 844, 390 }

local function setup(): (any, any, any)
	local h = RobloxHarness.new()
	return h, h.load("Client/Ui/Components"), h.screen(PHONE[1], PHONE[2])
end

local DEFAULT_GREY = { [163] = true, [162] = true }

-- "Never looks like a test": no default font, grey, border, text or scrollbar on `root`.
local function checkLook(h: any, root: any)
	local items = root:GetDescendants()
	table.insert(items, root)
	for _, item in items do
		local path = item:GetFullName()
		if item:IsA("GuiObject") then
			T.equal(item.BorderSizePixel, 0, `{path} border`)
			if item.BackgroundTransparency < 1 then
				local grey = math.floor(item.BackgroundColor3.R * 255 + 0.5)
				T.isTrue(not DEFAULT_GREY[grey] or item.BackgroundColor3.G ~= item.BackgroundColor3.R, `{path} is grey`)
			end
		end
		if item:IsA("TextLabel") or item:IsA("TextButton") then
			T.isTrue(item.Font ~= h.Enum.Font.Legacy and item.Font ~= h.Enum.Font.SourceSans, `{path} font`)
			T.isTrue(item.Text ~= "Label" and item.Text ~= "Button", `{path} text`)
		end
		if item:IsA("GuiButton") then
			T.equal(item.AutoButtonColor, false, `{path} darkens by itself`)
			T.isTrue(item.SelectionImageObject, `{path} has no gamepad ring`)
		end
	end
end

-- Objects that would swallow a click meant for what is behind them.
local function activeParts(root: any): { string }
	local names = {}
	for _, item in root:GetDescendants() do
		if item:IsA("GuiObject") and item.Active and not item:IsA("GuiButton") then
			table.insert(names, item.Name)
		end
	end
	return names
end

local function newButton(C: any, gui: any, spec: { [string]: any }?): any
	local full: { [string]: any } = { name = "Buy", text = "Buy", zIndex = 1, variant = "Primary" }
	for key, value in spec or {} :: { [string]: any } do
		full[key] = value
	end
	local button = C.Button.new(full)
	C.place(button.root, { x = 0, y = 0, width = 160, height = 44 })
	button.root.Parent = gui
	return button
end

return T.suite("Ui Components (ADR 0020)", function(test)
	test("nothing keeps a Roblox default look", function()
		local h, C, gui = setup()
		newButton(C, gui, { icon = "Coins" })
		C.button("Old", "Upgrades", 1, true).Parent = gui
		C.IconButton.new({ name = "Pets", icon = "Pets", label = "Pets", zIndex = 1 }).root.Parent = gui
		C.window("Window", "Upgrades").root.Parent = gui
		C.valuePanel("Coins", "Coins").frame.Parent = gui
		C.progressBar("Progress").frame.Parent = gui
		C.popup("Popup").Parent = gui
		C.Tabs.new("Tabs", { { id = "All", text = "All" } }, 1, function() end).root.Parent = gui
		C.Toggle.new("Toggle", 1).root.Parent = gui
		C.Card.new("Card", 1).root.Parent = gui
		C.StatePanel.new("State", 1).root.Parent = gui
		C.ScrollArea.new("List", 1).Parent = gui
		C.CurrencyDisplay.new({ name = "Money", icon = "Coins", zIndex = 1, format = tostring }).root.Parent = gui
		checkLook(h, gui)
		local list = gui:FindFirstChild("List")
		T.isTrue(list.ScrollBarThickness < 12, "scrollbar is not the default width")
		T.isTrue(list.ScrollBarImageColor3.R > 0, "scrollbar is not the default black")
		T.equal(table.concat(activeParts(gui), " "), "Window", "only the window blocks clicks")
	end)

	test("a disabled button tells why, then shows its text again", function()
		local h, C, gui = setup()
		local button = newButton(C, gui)
		local ran = 0
		button.onActivated(function()
			ran += 1
		end)
		button.setState("Disabled", "Need 1.2K more")
		T.equal(button.root.Label.Text, "Buy")
		h.fire(button.root, "Activated")
		T.equal(button.root.Label.Text, "Need 1.2K more")
		T.equal(button.root.Label.AutoLocalize, false, "a value is never translated")
		T.equal(ran, 0)
		h.advance(UiTheme.Request.MessageSeconds)
		T.equal(button.root.Label.Text, "Buy")
		h.fire(button.root, "Activated")
		button.setState("Normal")
		T.equal(button.root.Label.Text, "Buy", "the reason goes when it no longer holds")
		h.fire(button.root, "Activated")
		T.equal(ran, 1)
	end)

	test("reasonAlways shows the reason without a tap", function()
		local _, C, gui = setup()
		local button = newButton(C, gui, { reasonAlways = true })
		button.setState("Disabled", "Full")
		T.equal(button.root.Label.Text, "Full")
		button.setState("Normal")
		T.equal(button.root.Label.Text, "Buy")
	end)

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

	test("a selected button carries a check mark", function()
		local _, C, gui = setup()
		local button = newButton(C, gui)
		T.equal(button.root.IconSlot.Visible, false)
		button.setState("Selected")
		T.equal(button.root.IconSlot.Visible, true)
		T.equal(button.root.IconSlot.Icon:GetAttribute("Icon"), "Check")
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

	test("hover and press change the face, and a lifted finger ends the press", function()
		local h, C, gui = setup()
		local button = newButton(C, gui)
		local mouse = { UserInputType = h.Enum.UserInputType.MouseMovement, KeyCode = h.Enum.KeyCode.A }
		local ended: () -> () = nil :: any
		local touch: any = {
			UserInputType = h.Enum.UserInputType.Touch,
			KeyCode = h.Enum.KeyCode.A,
			UserInputState = h.Enum.UserInputState.Begin,
		}
		function touch.GetPropertyChangedSignal()
			return {
				Connect = function(_self: any, callback: () -> ())
					ended = callback
					return { Disconnect = function() end }
				end,
			}
		end
		local veil = button.root.Veil
		h.finishTweens()
		T.equal(veil.BackgroundTransparency, 1)
		h.fire(button.root, "InputBegan", mouse)
		h.finishTweens()
		T.near(veil.BackgroundTransparency, UiTheme.Shade.Hover.Transparency, 0.001)
		h.fire(button.root, "InputEnded", mouse)
		h.fire(button.root, "InputBegan", touch)
		h.finishTweens()
		T.near(veil.BackgroundTransparency, UiTheme.Shade.Press.Transparency, 0.001)
		touch.UserInputState = h.Enum.UserInputState.End
		ended()
		h.finishTweens()
		T.equal(veil.BackgroundTransparency, 1)
	end)

	test("the label keeps clear of the icon", function()
		local h, C, gui = setup()
		local button = newButton(C, gui, { icon = "Coins" })
		h.layout(gui)
		local iconX, _, iconW = h.rect(button.root.IconSlot)
		local labelX, _, labelW = h.rect(button.root.Label)
		T.isTrue(iconX + iconW <= labelX, "overlap")
		T.isTrue(labelX + labelW <= 160, "inside the button")
		T.isTrue(labelW >= 100, "room for the text")
	end)

	test("icons show the glyph until an image is uploaded", function()
		local _, C, _ = setup()
		local icon = C.Icon.new("Coins", 1)
		local uploaded = icon.root:GetAttribute("Uploaded")
		T.equal(icon.root.Glyph.Visible, not uploaded)
		T.equal(icon.root.Image.Visible, uploaded)
		T.throws(function()
			C.Icon.new("Nope", 1)
		end, "unknown icon")
	end)

	test("an icon button names itself on hover and selection, not on touch", function()
		local h, C, gui = setup()
		local key: string? = "P"
		local item = C.IconButton.new({
			name = "Pets",
			icon = "Pets",
			label = "Pets",
			zIndex = 1,
			key = function()
				return key
			end,
		})
		C.place(item.root, { x = 10, y = 100, width = 44, height = 44 })
		item.root.Parent = gui
		h.layout(gui)
		h.fire(item.root, "InputBegan", {
			UserInputType = h.Enum.UserInputType.Touch,
			KeyCode = h.Enum.KeyCode.A,
			GetPropertyChangedSignal = function()
				return { Connect = function() end }
			end,
		})
		T.equal(gui:FindFirstChild("Tooltip"), nil, "touch")
		h.fire(item.root, "SelectionGained")
		local tooltip = gui:FindFirstChild("Tooltip")
		T.equal(tooltip.Label.Text, "Pets")
		T.equal(tooltip.Key.Text, "P")
		T.isTrue(tooltip.Position.X.Offset >= 54, "right of the button")
		h.fire(item.root, "SelectionLost")
		T.equal(gui:FindFirstChild("Tooltip"), nil)
		key = nil
		h.fire(item.root, "SelectionGained")
		T.equal(gui:FindFirstChild("Tooltip"):FindFirstChild("Key"), nil, "no key on touch devices")
		h.fire(item.root, "Destroying")
		T.equal(gui:FindFirstChild("Tooltip"), nil, "goes with its button")
	end)

	test("a waiting or disabled icon button does nothing", function()
		local h, C, gui = setup()
		local item = C.IconButton.new({ name = "Pets", icon = "Pets", label = "Pets", zIndex = 1 })
		item.root.Parent = gui
		local ran = 0
		item.onActivated(function()
			ran += 1
		end)
		h.fire(item.root, "Activated")
		item.setState("Disabled", "Unlock Zone 2 first")
		h.fire(item.root, "Activated")
		T.equal(ran, 1)
		T.equal(gui:FindFirstChild("Tooltip").Label.Text, "Unlock Zone 2 first", "says why, on touch as well")
		h.advance(UiTheme.Request.MessageSeconds)
		T.equal(gui:FindFirstChild("Tooltip"), nil)
		T.throws(function()
			item.setState("Disabled")
		end, "needs a reason")
		item.setBadge(120)
		T.equal(item.root.Badge.Count.Text, "99+")
		item.setBadge(nil)
		T.equal(item.root.Badge.Visible, false)
	end)

	test("a currency shows –, then counts up to the real balance", function()
		local NumberFormat = RobloxHarness.new().load("Shared/NumberFormat")
		local h, C, gui = setup()
		local money = C.CurrencyDisplay.new({
			name = "Coins",
			icon = "Coins",
			zIndex = 1,
			format = NumberFormat.number,
			formatGain = NumberFormat.signed,
		})
		money.root.Parent = gui
		T.equal(money.value.Text, Ui.Text.Missing)
		money.set(1000)
		T.equal(money.value.Text, NumberFormat.number(1000), "the first value does not count")
		T.equal(money.root.Gain.Visible, false)
		money.set(4400)
		T.equal(money.root.Gain.Visible, true)
		T.equal(money.root.Gain.Text, NumberFormat.signed(3400))
		T.equal(h.tweens()[1].Info.Time <= 0.5, true, "count-up time")
		money.set(5000)
		T.equal(#h.tweens(), 1, "a new change replaces the running one")
		h.finishTweens()
		T.equal(money.value.Text, NumberFormat.number(5000))
		h.advance(UiTheme.Motion.GainShow)
		T.equal(money.root.Gain.Visible, false)
		money.set(100)
		T.equal(money.root.Gain.Visible, false, "spending is no gain")
		money.set(nil)
		T.equal(money.value.Text, Ui.Text.Missing)
		h.finishTweens()
		T.equal(money.value.Text, Ui.Text.Missing, "an old count never comes back")
	end)

	test("a toggle asks and waits to be told", function()
		local h, C, gui = setup()
		local toggle = C.Toggle.new("Effects", 1)
		toggle.root.Parent = gui
		toggle.layout(0, 0, 44, Ui.MinScale)
		local wanted: boolean? = nil
		toggle.onRequest(function(on)
			wanted = on
		end)
		h.fire(toggle.root, "Activated")
		T.equal(wanted, true)
		T.equal(toggle.root.Track.Label.Text, UiTheme.Text.Off, "not before set()")
		toggle.set(true)
		h.finishTweens()
		T.equal(toggle.root.Track.Label.Text, UiTheme.Text.On)
		h.fire(toggle.root, "Activated")
		T.equal(wanted, false)
		h.layout(gui)
		local trackX, _, trackW = h.rect(toggle.root.Track)
		local knobX, _, knobW = h.rect(toggle.root.Track.Knob)
		T.isTrue(knobX + knobW <= trackX + trackW and knobX > trackX + trackW / 2, "knob at the right end")
	end)

	test("tabs report changes only and go round", function()
		local h, C, gui = setup()
		local seen = {}
		local tabs = C.Tabs.new(
			"Tabs",
			{
				{ id = "Skins", text = "Skins" },
				{ id = "Trails", text = "Trails" },
			},
			1,
			function(id)
				table.insert(seen, id)
			end
		)
		tabs.root.Parent = gui
		tabs.layout(0, 0, 300, 44, 1)
		T.equal(tabs.selected(), "Skins")
		h.fire(tabs.root.Skins, "Activated")
		T.equal(#seen, 0)
		h.fire(tabs.root.Trails, "Activated")
		tabs.next()
		tabs.previous()
		T.equal(table.concat(seen, " "), "Trails Skins Trails")
		T.equal(tabs.root.Trails:GetAttribute("Selected"), true)
		T.equal(tabs.root.Trails.Marker.Visible, true, "a mark, not only a colour")
		T.equal(tabs.root.Skins.Marker.Visible, false)
		T.throws(function()
			tabs.select("Nope")
		end, "unknown tab")
		h.layout(gui)
		local firstX, _, firstW, height = h.rect(tabs.root.Skins)
		local secondX, _, secondW = h.rect(tabs.root.Trails)
		T.isTrue(firstX + firstW < secondX and secondX + secondW <= 300, "side by side")
		T.equal(height, 44)
	end)

	test("a card shows rarity, selection and a mark in words", function()
		local h, C, gui = setup()
		local card = C.Card.new("Card", 1)
		card.root.Parent = gui
		T.equal(card.root.Glow.Visible, false)
		card.setRarity("Epic")
		T.equal(card.root.Glow.Visible, true)
		local stroke = card.root:FindFirstChildOfClass("UIStroke")
		local rarityColour = stroke.Color
		card.setSelected(true)
		T.isTrue(stroke.Color ~= rarityColour, "selected")
		card.setSelected(false)
		T.equal(stroke.Color, rarityColour)
		card.setMark("Check", "Equipped")
		T.equal(card.root.Mark.Word.Text, "Equipped")
		T.equal(card.root.Mark.IconSlot.Icon:GetAttribute("Icon"), "Check")
		card.setMark(nil, nil)
		T.equal(card.root.Mark.Visible, false)
		checkLook(h, card.root)
	end)

	test("a state panel shows loading, empty and error", function()
		local h, C, gui = setup()
		local state = C.StatePanel.new("State", 1)
		state.root.Parent = gui
		state.show("Loading")
		T.equal(state.root.Message.Text, UiTheme.Text.Loading)
		T.equal(#h.tweens(), 1, "spinner")
		state.show("Empty", "No pets yet", "Pets")
		T.equal(#h.tweens(), 0)
		T.equal(state.root.Message.Text, "No pets yet")
		state.show("Error")
		T.equal(state.root.Message.Text, UiTheme.Text.Failed)
		state.hide()
		T.equal(state.root.Visible, false)
	end)

	test("a full progress bar changes colour and keeps its text", function()
		local _, C, _ = setup()
		local bar = C.progressBar("Progress")
		C.setProgress(bar, 0.5, "50%")
		local half = bar.fill.BackgroundColor3
		C.setProgress(bar, 1.4, "MAX")
		T.isTrue(bar.fill.BackgroundColor3 ~= half)
		T.equal(bar.fill.Size.X.Scale, 1)
		T.equal(bar.value.Text, "MAX")
		C.setProgress(bar, nil, "–")
		T.equal(bar.fill.Size.X.Scale, 0)
	end)
end)
