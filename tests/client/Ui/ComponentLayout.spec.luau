--!strict
-- Sizes inside the components with the real fonts' widths (ADR 0020): the price on a narrow
-- phone button, icon and text as one group, and texts 40 % longer than the English source.

local T = require("../../TestKit")
local ComponentSetup = require("./ComponentSetup")
local TextMetrics = require("./TextMetrics")
local Placement = require("../../../src/client/Ui/Placement")
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

local setup, newButton = ComponentSetup.setup, ComponentSetup.newButton

-- Buy buttons of the Upgrades window: small phone (667 x 317), phone (844 x 390), desktop.
local BUY_SIZES = { { 77, 45, 0.85 }, { 102, 45, 0.85 }, { 102, 51, 0.975 }, { 200, 65, 1.25 } }
local ENGLISH_FLOOR = 12 -- captions; normal text 14, checked where it applies
local LONGER_FLOOR = 8 -- a translation may shrink below the floor, but stays a readable word

-- The size and box a text is drawn with.
local function drawn(h: any, label: any): { [string]: number }
	local x, y, width, height = h.rect(label)
	local maximum = label:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
	local size, textWidth = TextMetrics.fit(label.Font.Name, label.Text, maximum, width, height)
	local middle = x + width / 2
	return { size = size, left = middle - textWidth / 2, right = middle + textWidth / 2, top = y, bottom = y + height }
end

-- 40 % more characters, as words of the same length.
local function longer(text: string): string
	local extra = math.ceil(utf8.len(text) :: number * 0.4)
	return `{text}{string.sub(" " .. string.gsub(text, "[^%a ]", ""), 1, extra)}`
end

return T.suite("Ui Component sizes (ADR 0020)", function(test)
	-- Every price the formatter gives below its last suffix' 1000, in the widest digits.
	local function widestPrices(h: any): { string }
		local price = h.load("Shared/NumberFormat").price
		local result = {}
		for _, digits in { 999.9, 888.8, 222.2, 444.4, 237.1, 1.2 } do
			for tier = 0, 7 do
				table.insert(result, price(digits * 1000 ^ tier))
			end
		end
		return result
	end

	test("LongestEms covers every price up to 999.9Sx", function()
		local h = setup()
		local widest = 0
		for _, text in widestPrices(h) do
			widest = math.max(widest, TextMetrics.width(Ui.Fonts.Display, text, 1))
		end
		for digit = 1, 9 do
			local text = string.gsub("ddd.dQa", "d", tostring(digit))
			widest = math.max(widest, TextMetrics.width(Ui.Fonts.Display, text, 1))
		end
		T.isTrue(widest <= UiTheme.Price.LongestEms, `widest {widest}`)
	end)

	test("the price keeps 18 px on every real button, with its coin and the word", function()
		for _, case in BUY_SIZES do
			local h, C, gui = setup()
			local button = newButton(C, gui, { price = { icon = "Coins", text = "–" } })
			C.place(button.root, { x = 0, y = 0, width = case[1], height = case[2] })
			h.load("Client/Ui/Components/Style").scaleText(button.root, case[3])
			local wide: boolean? = nil
			for _, text in widestPrices(h) do
				button.setPrice(text)
				h.layout(gui)
				local where = `{case[1]} x {case[2]}, {text}`
				local word, price = drawn(h, button.root.Label), drawn(h, button.root.Price)
				T.isTrue(price.size >= 18, `{where}: price {price.size} px`)
				T.isTrue(word.size >= 14, `{where}: word {word.size} px`)
				T.isTrue(price.left >= 0 and price.right <= case[1], `{where}: price inside`)
				T.isTrue(word.bottom <= price.top and price.bottom <= case[2], `{where}: lines apart`)
				local iconX, iconY, iconW, iconH = h.rect(button.root.IconSlot)
				T.isTrue(iconW >= 14 and iconX >= 0 and iconY >= 0, `{where}: coin {iconW} px`)
				local besidePrice = iconY + iconH / 2 > price.top
				local line = if besidePrice then price else word
				T.isTrue(iconX + iconW <= line.left, `{where}: coin left of its text`)
				wide = if wide == nil then besidePrice else wide
				T.equal(besidePrice, wide, `{where}: same place for every price`)
			end
		end
	end)

	test("the word translates on its own and the price never does", function()
		local _, C, gui = setup()
		local button = newButton(C, gui, { price = { icon = "SnowCoins", text = "1.2K" } })
		T.equal(button.root.Label.Text, "Buy")
		T.equal(button.root.Label.AutoLocalize, true)
		T.equal(button.root.Price.Text, "1.2K")
		T.equal(button.root.Price.AutoLocalize, false)
		T.equal(button.root.IconSlot.Icon:GetAttribute("Icon"), "SnowCoins")
		button.setPrice("3.4M")
		T.equal(button.root.Price.Text, "3.4M")
		-- Both lines give way to the wait, a message and the chosen state.
		button.setState("Waiting")
		T.equal(button.root.Price.Visible, false)
		button.setState("Normal")
		T.equal(button.root.Price.Visible, true)
		button.showMessage("Full")
		T.equal(button.root.Price.Visible, false)
		button.setPrice(nil)
		button.setState("Selected")
		T.equal(button.root.Price.Visible, false)
		T.throws(function()
			newButton(C, gui).setPrice("1")
		end, "needs spec.price")
	end)

	test("a disabled button keeps its price on show", function()
		local _, C, gui = setup()
		local button = newButton(C, gui, { price = { icon = "Coins", text = "1.2K" } })
		button.setState("Disabled", "Need 1.2K more", false)
		T.equal(button.root.Price.Visible, true)
		T.equal(button.root.Price.TextColor3, button.root.Label.TextColor3, "quiet like the word")
	end)

	test("icon and text stand in the middle as one group", function()
		for _, width in { 102, 160, 320 } do
			local h, C, gui = setup()
			local button = newButton(C, gui, { icon = "Coins" })
			C.place(button.root, { x = 0, y = 0, width = width, height = 44 })
			h.layout(gui)
			local iconX, _, iconW = h.rect(button.root.IconSlot)
			local text = drawn(h, button.root.Label)
			T.near(text.left - (iconX + iconW), UiTheme.Button.IconGap, 1, `{width}: gap`)
			T.near((iconX + text.right) / 2, width / 2, 1, `{width}: middle`)
			T.isTrue(iconX >= 0 and text.right <= width, `{width}: inside`)
		end
	end)

	test("before the text is measured the icon waits at the edge", function()
		local spot = Placement.plain(160, 44, true, 0, UiTheme.Button)
		T.equal(spot.icon.x, UiTheme.Button.PaddingX)
		T.isTrue(spot.icon.x + spot.icon.width <= spot.label.x)
	end)

	test("the components' own texts fit, also 40 % longer", function()
		local scale = Ui.MinScale
		local function check(h: any, gui: any, label: any, what: string)
			h.layout(gui)
			local source = drawn(h, label)
			T.isTrue(source.size >= ENGLISH_FLOOR, `{what} "{label.Text}": {source.size} px`)
			label.Text = longer(label.Text)
			local long = drawn(h, label)
			T.isTrue(long.size >= LONGER_FLOOR, `{what} "{label.Text}": {long.size} px`)
		end
		local Text = UiTheme.Text

		for _, case in BUY_SIZES do
			local h, C, gui = setup()
			local button = newButton(C, gui, { price = { icon = "Coins", text = "999.9Qa" } })
			C.place(button.root, { x = 0, y = 0, width = case[1], height = case[2] })
			h.load("Client/Ui/Components/Style").scaleText(button.root, case[3])
			check(h, gui, button.root.Label, `buy button {case[1]} px`)
		end
		-- 160 px is the narrowest button that shows its messages inside (Request).
		for _, text in { Text.Failed, Text.TimedOut } do
			local h, C, gui = setup()
			local button = newButton(C, gui)
			button.showMessage(text)
			check(h, gui, button.root.Label, "button message")
			local line = C.MessageLine.new("Line", 1)
			line.root.Parent = gui
			line.layout(0, 60, 170, 20, scale)
			line.show("Warning", text)
			check(h, gui, line.root.Message, "message line")
		end
		for _, kind in { "Loading", "Error" } do
			local h, C, gui = setup()
			local panel = C.StatePanel.new("State", 1)
			panel.root.Parent = gui
			panel.layout(0, 0, 200, 110, scale)
			panel.show(kind)
			check(h, gui, panel.root.Message, "state panel")
		end
		for _, on in { true, false } do
			local h, C, gui = setup()
			local toggle = C.Toggle.new("Toggle", 1)
			toggle.root.Parent = gui
			toggle.layout(0, 0, 45, scale)
			toggle.set(on)
			check(h, gui, toggle.root.Track.Label, "toggle")
		end
	end)
end)
