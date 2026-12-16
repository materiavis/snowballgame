--!strict
-- The Upgrades window itself (#198, ADR 0010): the real UpgradesPanel on RobloxHarness, with a
-- remote that only records and attributes the test sets like the server would.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox") :: any
local T = require("../../../TestKit")
local RobloxHarness = require("../../../client/Ui/RobloxHarness")
local TextMetrics = require("../../../client/Ui/TextMetrics")
local Layout = require("../../../../src/client/Ui/Layout")
local Ui = require("../../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../../src/shared/Config/UiTheme") :: any
local UpgradeUi = require("../../../../src/shared/Config/UpgradeUi") :: any

type Screen = { width: number, height: number, touch: boolean }

local SMALL: Screen = { width = 667, height = 317, touch = true }
local PHONE: Screen = { width = 844, height = 390, touch = true }
local DESKTOP: Screen = { width = 1920, height = 1080, touch = false }

local PANEL = "Client/PlaceControllers/SimulatorHudController/UpgradesPanel"
local UPGRADES = "src/shared/Config/Upgrades.luau"
local LEVELS = {
	growth = "UpgradeGrowthLevel",
	walkSpeed = "UpgradeWalkSpeedLevel",
	magnet = "UpgradeMagnetLevel",
	sellValue = "UpgradeSellValueLevel",
	stability = "UpgradeStabilityLevel",
}

-- Config.Upgrades as shipped, with magnet locked: no upgrade is locked today.
local function withLock(): any
	local source, count =
		string.gsub(fs.readFile(UPGRADES), "Locked = table.freeze%({}", "Locked = table.freeze({ magnet = true }")
	assert(count == 1, "Config.Upgrades.Locked has a new form")
	return (luau.load(source) :: any)()
end

local function start(screen: Screen, attributes: { [string]: any }, locked: boolean?): any
	local h = RobloxHarness.new()
	local player = roblox.Instance.new("Folder")
	player:SetAttribute("DataLoadStatus", "Loaded")
	player:SetAttribute("Coins", 2310)
	for _, name in LEVELS do
		player:SetAttribute(name, 10)
	end
	for name, value in attributes do
		player:SetAttribute(name, value)
	end
	local sent: { string } = {}
	local selection: any = {}
	h.services.Players = { LocalPlayer = player }
	h.services.GuiService = selection
	h.stubs["src/shared/Net/init.luau"] = {
		waitForRemote = function(name: string)
			assert(name == "UpgradeBuy", name)
			return {
				FireServer = function(_self: any, ...: any)
					assert(select("#", ...) == 1, "only the id is sent")
					table.insert(sent, (...))
				end,
			}
		end,
	}
	if locked then
		h.stubs[UPGRADES] = withLock()
	end

	local C = h.load("Client/Ui/Components")
	local gui = h.screen(screen.width, screen.height)
	local window = C.window("UpgradesWindow", "Upgrades")
	window.root.Visible = true
	window.root.Parent = gui
	local panel = h.load(PANEL).build(window.content)
	local function layout(size: Screen)
		local frame = Layout.window(size, Ui)
		local scale = Layout.scale(size, Ui)
		C.applyWindow(window, frame, scale)
		panel.layout(frame.rect.width - 2 * frame.padding, Layout.button(size, Ui), scale)
		h.layout(gui)
	end
	layout(screen)

	local list = window.content.Rows
	return {
		h = h,
		sent = sent,
		selection = selection,
		content = window.content,
		list = list,
		layout = layout,
		row = function(id: string): any
			return list[id]
		end,
		tap = function(id: string)
			h.fire(list[id].Buy, "Activated")
			h.layout(gui)
		end,
		set = function(name: string, value: any)
			player:SetAttribute(name, value)
			h.fire(player, `attr:{name}`)
			h.layout(gui)
		end,
	}
end

-- The message a row shows, or nil. The effect gives way to it.
local function message(row: any): string?
	T.equal(row.Effect.Visible, not row.MessageLine.Visible, `{row.Name}: either the effect or the message`)
	return if row.MessageLine.Visible then row.MessageLine.Message.Text else nil
end

local TIMED_OUT = UiTheme.Text.TimedOut

return T.suite("Upgrades window (7.8, #198)", function(test)
	test("a press sends the id once and waits, also while the coins already dropped", function()
		local s = start(PHONE, {})
		s.tap("growth")
		s.tap("growth")
		T.equal(#s.sent, 1, "a double tap is one request")
		T.equal(s.sent[1], "growth")
		T.equal(s.row("growth").Buy:GetAttribute("State"), "Waiting")
		T.equal(s.row("growth").Level.Text, "10/100", "no level before the server's")
		s.set("Coins", 5)
		T.equal(s.row("growth").Buy:GetAttribute("State"), "Waiting", "the coins alone confirm nothing")
		s.tap("growth")
		T.equal(message(s.row("growth")), nil, "a waiting button says nothing")
		s.set(LEVELS.growth, 11)
		T.equal(s.row("growth").Level.Text, "11/100")
		T.equal(s.row("growth").Buy:GetAttribute("State"), "Disabled", "greyed: 5 coins left")
		s.h.advance(UiTheme.Request.TimeoutSeconds)
		T.equal(message(s.row("growth")), nil, "no timeout after the answer")
	end)

	test("another row's level does not end the wait", function()
		local s = start(PHONE, {})
		s.tap("growth")
		s.set(LEVELS.walkSpeed, 11)
		T.equal(s.row("growth").Buy:GetAttribute("State"), "Waiting")
		T.equal(s.row("walkSpeed").Buy:GetAttribute("State"), "Normal")
		s.tap("walkSpeed")
		T.equal(#s.sent, 2, "every row has its own request")
	end)

	test("no answer: a message after 5 s, the button works again, a late answer ends it", function()
		for _, screen in { SMALL, PHONE, DESKTOP } do
			local s = start(screen, {})
			local row = s.row("growth")
			s.tap("growth")
			s.h.advance(UiTheme.Request.TimeoutSeconds)
			T.equal(message(row), TIMED_OUT)
			T.equal(row.Buy:GetAttribute("State"), "Normal")
			s.set(LEVELS.growth, 11)
			T.equal(message(row), nil, "the late answer took the message away")
			s.tap("growth")
			T.equal(#s.sent, 2, "works again")
			s.h.advance(UiTheme.Request.TimeoutSeconds)
			T.equal(message(row), TIMED_OUT)
			s.h.advance(UiTheme.Request.MessageSeconds)
			T.equal(message(row), nil, "gone by itself")
		end
	end)

	test("two presses with coins for one: the refused row names the missing coins", function()
		local s = start(PHONE, { Coins = 600, UpgradeWalkSpeedLevel = 9 })
		s.tap("growth")
		s.tap("walkSpeed")
		T.equal(#s.sent, 2)
		s.set("Coins", 98)
		s.set(LEVELS.growth, 11)
		s.h.advance(UiTheme.Request.TimeoutSeconds)
		local row = s.row("walkSpeed")
		T.equal(row.Buy:GetAttribute("State"), "Disabled")
		T.equal(message(row), "Need 497 more", "not: try again")
		s.h.advance(UiTheme.Request.MessageSeconds)
		T.equal(message(row), nil)
	end)

	test("too few coins: greyed, a tap shows the missing amount and sends nothing", function()
		local s = start(PHONE, { Coins = 10 })
		local row = s.row("growth")
		T.equal(row:GetAttribute("State"), "TooFewCoins")
		T.equal(row.Buy:GetAttribute("State"), "Disabled")
		T.equal(row.Buy.Price.Visible, true, "the price stays readable")
		s.tap("growth")
		T.equal(#s.sent, 0)
		T.equal(message(row), "Need 492 more")
		T.equal(row.MessageLine.Message.AutoLocalize, false, "carries a value")
		s.h.advance(UpgradeUi.UpgradesWindow.MissingMessageSeconds / 2)
		s.set("Coins", 100)
		T.equal(message(row), "Need 402 more", "follows the balance")
		s.h.advance(UpgradeUi.UpgradesWindow.MissingMessageSeconds / 2)
		T.equal(message(row), nil, "its time is not extended")
		s.tap("growth")
		s.set("Coins", 5000)
		T.equal(message(row), nil, "gone once the row can be bought")
		T.equal(row.Buy:GetAttribute("State"), "Normal")
	end)

	test("an old timer never ends a newer message", function()
		local s = start(PHONE, {})
		local row = s.row("growth")
		s.tap("growth")
		s.h.advance(UiTheme.Request.TimeoutSeconds)
		s.set("Coins", 5)
		s.h.advance(UiTheme.Request.MessageSeconds / 2)
		s.tap("growth")
		T.equal(message(row), "Need 497 more")
		s.h.advance(UiTheme.Request.MessageSeconds / 2)
		T.equal(message(row), "Need 497 more", "the request's timer is over")
		s.h.advance(UpgradeUi.UpgradesWindow.MissingMessageSeconds / 2)
		T.equal(message(row), nil)
	end)

	test("MAX and Coming soon have no button, and a gamepad still reaches the row", function()
		local s = start(PHONE, { UpgradeGrowthLevel = 99, Coins = 1e15 + 0.5 }, true)
		local row = s.row("growth")
		T.equal(row.Selectable, false)
		s.selection.SelectedObject = row.Buy
		s.set(LEVELS.growth, 100)
		T.equal(row:GetAttribute("State"), "Max")
		T.equal(row.Max.Visible, true)
		T.equal(row.Buy.Visible, false)
		T.equal(row.EffectNext.Visible, false, "only the final effect")
		T.equal(row.Selectable, true)
		T.equal(s.selection.SelectedObject, row, "the selection stays in its row")
		local magnet = s.row("magnet")
		T.equal(magnet:GetAttribute("State"), "Locked")
		T.equal(magnet.ComingSoon.Visible, true)
		T.equal(magnet.Buy.Visible, false)
		T.equal(magnet.Selectable, true)
		s.tap("magnet")
		T.equal(#s.sent, 0)
	end)

	test("loading shows – and says so on a tap, a failed load shows the error, nothing is sent", function()
		local s = start(PHONE, { DataLoadStatus = "Loading" })
		local row = s.row("growth")
		T.equal(row.Level.Text, Ui.Text.Missing)
		T.equal(row.Effect.Text, Ui.Text.Missing)
		T.equal(row.Buy.Price.Text, Ui.Text.Missing)
		s.tap("growth")
		T.equal(message(row), Ui.Text.PortalLocked)
		s.set("DataLoadStatus", "Failed")
		T.equal(s.list.Visible, false)
		T.equal(s.content.LoadState.Visible, true)
		T.equal(s.content.LoadState.Message.Text, Ui.Text.LoadFailed)
		s.set("DataLoadStatus", "Loaded")
		T.equal(s.list.Visible, true)
		T.equal(s.content.LoadState.Visible, false)
		T.equal(message(row), nil)
		T.equal(row.Level.Text, "10/100")
		T.equal(#s.sent, 0)
	end)

	test("the list keeps its place through every state", function()
		local s = start(SMALL, {})
		local place = roblox.Vector2.new(0, 90)
		s.list.CanvasPosition = place
		s.tap("walkSpeed")
		s.set("Coins", 5)
		s.set(LEVELS.walkSpeed, 11)
		s.tap("growth")
		s.h.advance(10)
		s.set("DataLoadStatus", "Failed")
		s.set("DataLoadStatus", "Loaded")
		s.layout(SMALL)
		T.equal(s.list.CanvasPosition, place)
		T.isTrue(s.list.ScrollBarImageColor3 ~= roblox.Color3.new(0, 0, 0), "themed bar")
	end)

	test("words translate, values do not", function()
		local s = start(SMALL, {}, true)
		local words = {}
		for _, text in { Ui.Text.UpgradeBuy, Ui.Text.UpgradeMax, Ui.Text.UpgradeComingSoon } do
			words[text] = true
		end
		for _, row in UpgradeUi.UpgradeRows do
			words[row.Name], words[row.Unit] = true, true
		end
		for _, item in s.list:GetDescendants() do
			if item:IsA("TextLabel") and item.Text ~= "" then
				T.equal(item.AutoLocalize, words[item.Text] == true, `{item:GetFullName()} "{item.Text}"`)
			end
		end
	end)

	test("English texts keep their size floor in every row and message", function()
		-- The metrics know no arrow, × and …; these are as wide or wider (0.73, 0.52 and 0.79 em).
		local function known(text: string): string
			return (string.gsub(string.gsub(string.gsub(text, "→", "M"), "×", "x"), "…", "M"))
		end
		local floors = { Name = 14, Effect = 14, EffectNext = 14, Level = 12, Unit = 12, Message = 14, Text = 14 }
		for name, screen in { small = SMALL, phone = PHONE, desktop = DESKTOP } do
			for _, level in { 10, 88, 99, 100 } do
				local attributes: { [string]: any } = { Coins = 5 }
				for _, attribute in LEVELS do
					attributes[attribute] = level
				end
				local s = start(screen, attributes)
				for pass = 1, 2 do
					for id in LEVELS do
						for _, item in s.row(id):GetDescendants() do
							local floor = floors[item.Name]
							if floor == nil or not item:IsA("TextLabel") or item.Text == "" or not item.Visible then
								continue
							end
							-- The harness places a text behind the arrow too far right, so the numbers
							-- are checked as one line, see below.
							if item.Name == "EffectNext" or (item.Name == "Unit" and screen == DESKTOP) then
								continue
							end
							local _, _, w, h = s.h.rect(item)
							local maximum = item:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
							local size = TextMetrics.fit(item.Font.Name, known(item.Text), maximum, w, h)
							T.isTrue(size >= floor, `{name} {id}.{item.Name} "{item.Text}": {size} px in {w}x{h}`)
						end
						local row = s.row(id)
						if row.EffectNext.Visible then
							local size = row.Effect:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
							local _, _, w = s.h.rect(row.Effect)
							local both = TextMetrics.width(
								Ui.Fonts.Bold,
								known(string.gsub(row.Effect.Text, "→", "") .. row.EffectNext.Text),
								1
							) + 0.73
							T.isTrue(
								both * 14 + 4 <= w,
								`{name} {id}: "{row.Effect.Text}" both numbers at 14 of {size}`
							)
						end
					end
					if pass == 1 then
						for id in LEVELS do
							s.tap(id)
						end
					end
				end
			end
		end
	end)
end)
