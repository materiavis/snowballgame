--!strict
-- What Roblox may translate, and where a tooltip goes (ADR 0020). AutoLocalize false on a parent
-- also stops the texts inside it, so a translated text needs every ancestor to allow it.

local roblox = require("@lune/roblox") :: any
local T = require("../../TestKit")
local ComponentSetup = require("./ComponentSetup")
local Placement = require("../../../src/client/Ui/Placement")
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

local setup, newButton = ComponentSetup.setup, ComponentSetup.newButton

local FIXED, VALUE = "Full", "Need 1.2K more"

local function blockedBy(item: any, gui: any): string?
	local current = item
	while current ~= gui do
		if not current.AutoLocalize then
			return current.Name
		end
		current = current.Parent
	end
	return if gui.AutoLocalize then nil else gui.Name
end

return T.suite("Ui Component texts (ADR 0020)", function(test)
	test("every fixed text can translate, every value and symbol cannot", function()
		local h, C, gui = setup()
		newButton(C, gui, { price = { icon = "Coins", text = "1.2K" } })
		C.button("Old", "Old button", 1, true).Parent = gui
		local pets = C.IconButton.new({ name = "Pets", icon = "Pets", label = "Pets name", zIndex = 1 })
		pets.root.Parent = gui
		pets.setBadge(3)
		h.fire(pets.root, "SelectionGained")
		local window = C.window("Window", "Upgrades")
		window.setLine("Second line")
		window.root.Parent = gui
		local toggle = C.Toggle.new("Toggle", 1)
		toggle.root.Parent = gui
		C.Tabs.new("Tabs", { { id = "All", text = "All" } }, 1, function() end).root.Parent = gui
		local state = C.StatePanel.new("State", 1)
		state.show("Loading")
		state.root.Parent = gui
		local line = C.MessageLine.new("Line", 1)
		line.show("Warning", UiTheme.Text.TimedOut)
		line.root.Parent = gui
		local money = C.CurrencyDisplay.new({ name = "Money", icon = "Coins", zIndex = 1, format = tostring })
		money.set(1200)
		money.root.Parent = gui

		local fixed = {
			["Buy"] = false,
			["Old button"] = false,
			["Pets name"] = false,
			["Upgrades"] = false,
			["Second line"] = false,
			[UiTheme.Text.Off] = false,
			["All"] = false,
			[UiTheme.Text.Loading] = false,
			[UiTheme.Text.TimedOut] = false,
		}
		for _, item in gui:GetDescendants() do
			if (item:IsA("TextLabel") or item:IsA("TextButton")) and item.Text ~= "" then
				local path = `{item:GetFullName()} "{item.Text}"`
				if fixed[item.Text] ~= nil then
					fixed[item.Text] = true
					T.equal(blockedBy(item, gui), nil, `{path} is blocked by`)
				else
					T.equal(item.AutoLocalize, false, `{path} is a value or a symbol`)
				end
			end
		end
		for text, seen in fixed do
			T.equal(seen, true, `"{text}" was checked`)
		end
	end)

	test("buttons, tooltips and requests treat a reason alike", function()
		for _, case in { { text = FIXED, flag = nil }, { text = VALUE, flag = false } } :: { any } do
			local translates = case.flag ~= false
			local h, C, gui = setup()
			local button = newButton(C, gui)
			button.setState("Disabled", case.text, case.flag)
			h.fire(button.root, "Activated")
			T.equal(button.root.Label.Text, case.text)
			T.equal(button.root.Label.AutoLocalize, translates, `tapped button, {case.text}`)
			-- The reason changes while it shows.
			button.setState("Disabled", "Other", case.flag)
			T.equal(button.root.Label.AutoLocalize, translates, "changed reason")

			local always = newButton(C, gui, { name = "Always", reasonAlways = true })
			always.setState("Disabled", case.text, case.flag)
			T.equal(always.root.Label.AutoLocalize, translates, "reasonAlways")

			local icon = C.IconButton.new({ name = "Lobby", icon = "Lobby", label = "Lobby", zIndex = 1 })
			icon.root.Parent = gui
			icon.setState("Disabled", case.text, case.flag)
			h.fire(icon.root, "Activated")
			T.equal(gui.Tooltip.Label.Text, case.text)
			T.equal(gui.Tooltip.Label.AutoLocalize, translates, "icon button")

			local line = C.MessageLine.new("Line", 1)
			line.root.Parent = gui
			for _, target in { { button = newButton(C, gui, { name = "Plain" }) }, { line = line } } :: { any } do
				local request = C.Request.new(target)
				request.start(function() end)
				request.reject(case.text, case.flag)
				local label = if target.line then line.root.Message else target.button.root.Label
				T.equal(label.Text, case.text)
				T.equal(label.AutoLocalize, translates, "refused request")
			end
		end
	end)

	test("a tooltip opens towards the middle and stays on the screen", function()
		local screen = { width = 844, height = 390 }
		local gap, margin, height = 8, 8, 32
		for _, width in { 0, 60, 180, 500 } do
			for _, x in { 0, 10, 300, 450, 788, 800 } do
				for _, y in { 0, 170, 346 } do
					local target = { x = x, y = y, width = 44, height = 44 }
					local spot = Placement.tooltip(target, width, height, screen, gap, margin)
					local left = spot.x - spot.anchor * width
					local where = `{width} px at {x}, {y}`
					T.isTrue(left >= margin and left + width <= screen.width - margin, `{where}: left {left}`)
					T.isTrue(spot.y >= margin and spot.y + height <= screen.height - margin, `{where}: y {spot.y}`)
				end
			end
		end
		T.equal(Placement.tooltip({ x = 10, y = 60, width = 44, height = 44 }, 80, 32, screen, gap, margin).x, 62)
		-- At the right edge it opens to the left of the target.
		local spot = Placement.tooltip({ x = 790, y = 60, width = 44, height = 44 }, 80, 32, screen, gap, margin)
		T.equal(spot.anchor, 1)
		T.equal(spot.x, 782)
	end)

	test("a tooltip moves again once Roblox knows its width", function()
		local h, C, gui = setup()
		local icon = C.IconButton.new({ name = "Pets", icon = "Pets", label = "Pets", zIndex = 1 })
		C.place(icon.root, { x = 410, y = 40, width = 44, height = 44 })
		icon.root.Parent = gui
		h.layout(gui)
		h.fire(icon.root, "SelectionGained")
		local tip = gui.Tooltip
		T.equal(tip.AnchorPoint.X, 1)
		T.equal(tip.Position.X.Offset, 402, "left of a button at the middle")
		tip.AbsoluteSize = roblox.Vector2.new(600, 32)
		h.fire(tip, "prop:AbsoluteSize")
		T.equal(tip.Position.X.Offset, 608, "pushed back onto the screen")
	end)
end)
