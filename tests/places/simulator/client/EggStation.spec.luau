--!strict
-- The egg station on the client (#197, ADR 0023): the real controller on the headless screen harness.
-- Above all: an egg can never be bought while its chances are not on the screen. Then one request
-- per press, its answer, timeout and late answer, the reveal and its end, and the sizes on screens.

local T = require("../../../TestKit")
local roblox = require("@lune/roblox") :: any
local TextMetrics = require("../../../client/Ui/TextMetrics")
local RobloxHarness = require("../../../client/Ui/RobloxHarness")
local ScreenHarness = require("../../../client/Ui/ScreenHarness")
local EggsConfig = require("../../../../src/shared/Config/Eggs") :: any
local MapConfig = require("../../../../src/shared/Config/Map") :: any
local PetUi = require("../../../../src/shared/Config/PetUi") :: any
local RarityConfig = require("../../../../src/shared/Config/Rarity") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../../src/shared/Config/UiTheme") :: any
local Layout = require("../../../../src/client/Ui/Layout")
local EggLayout = require("../../../../src/places/simulator/client/EggStationController/EggLayout")
local EggStationView = require("../../../../src/places/simulator/client/EggStationController/EggStationView")

local Station = PetUi.EggStation
local Reveal = EggsConfig.Reveal
local DIR = "Client/PlaceControllers/EggStationController"

type Size = { width: number, height: number, touch: boolean }
local SMALL: Size = { width = 667, height = 317, touch = true }
local PHONE: Size = { width = 844, height = 390, touch = true }
local PC: Size = { width = 1920, height = 1080, touch = false }
-- Usable areas in landscape of phones and tablets, with and without notch and system bars, from the
-- smallest to the largest, then PC windows.
local SIZES: { Size } = {}
for _, size in
	{
		{ 667, 302 },
		{ 667, 317 },
		{ 667, 375 },
		{ 690, 320 },
		{ 720, 360 },
		{ 740, 332 },
		{ 780, 360 },
		{ 800, 360 },
		{ 800, 542 },
		{ 667, 428 },
		{ 812, 375 },
		{ 844, 332 },
		{ 844, 390 },
		{ 851, 393 },
		{ 896, 414 },
		{ 915, 412 },
		{ 932, 430 },
		{ 960, 540 },
		{ 1024, 744 },
		{ 1080, 752 },
		{ 1133, 686 },
		{ 1180, 762 },
		{ 1180, 820 },
		{ 1280, 742 },
		{ 1366, 800 },
	}
do
	table.insert(SIZES, { width = size[1], height = size[2], touch = true })
end
for _, size in { { 800, 540 }, { 1280, 720 }, { 1366, 768 }, { 1920, 1080 }, { 2560, 1440 } } do
	table.insert(SIZES, { width = size[1], height = size[2], touch = false })
end
-- Larger touch screens without room for the card under the events, like every phone.
local EVENTS_YIELD = { "800x542", "800x540", "960x540", "1024x744", "1080x752", "1133x686", "1180x762", "1280x742" }

local RICH = {
	DataLoadStatus = "Loaded",
	Coins = 1000,
	PetInventory = "a1:SnowHare:0",
	PetInventorySize = 50,
	PetSlots = 3,
	PetMultiplier = 1,
	ZonesUnlocked = "1",
}

local function signal(): any
	local callbacks = {}
	return {
		Connect = function(_self: any, callback: any)
			local connection = {}
			callbacks[connection] = callback
			function connection.Disconnect()
				callbacks[connection] = nil
			end
			return connection
		end,
		fire = function(...: any)
			for _, callback in table.clone(callbacks) do
				callback(...)
			end
		end,
		count = function(): number
			local n = 0
			for _ in callbacks do
				n += 1
			end
			return n
		end,
	}
end

-- A bound station of egg 1 with the player in the world. `near()` and `press()` do what Roblox does:
-- a prompt that is off cannot be shown or pressed.
local function start(size: Size, values: { [string]: any }, options: { noAnswer: boolean?, point: any?, stubs: any? }?)
	local opts = options or {}
	local sent = 0
	local s = ScreenHarness.start("simulator", size, values, {
		EggHatch = {
			FireServer = function(_self: any, ...: any)
				T.equal(select("#", ...), 0, "nothing is sent with the request")
				sent += 1
			end,
		},
	}, opts.stubs)
	local station = roblox.Instance.new("Model")
	local part = roblox.Instance.new("Part")
	part.Position = roblox.Vector3.zero
	part.Parent = station
	local prompt = roblox.Instance.new("ProximityPrompt")
	prompt:SetAttribute(MapConfig.EggStation.EggAttribute, 1)
	prompt:SetAttribute(MapConfig.EggStation.OpenAttribute, true)
	prompt.Parent = part
	local shown, hidden, triggered = signal(), signal(), signal()
	local began, tapped = signal(), signal()
	local added, removed = signal(), signal()
	s.h.services.ProximityPromptService = { PromptShown = shown, PromptHidden = hidden, PromptTriggered = triggered }
	s.h.services.CollectionService = {
		HasTag = function(_self: any, item: any, tag: string)
			return (item == station and tag == MapConfig.Tags.EggStation)
				or (item == prompt and tag == MapConfig.EggStation.PromptTag)
		end,
		GetTagged = function()
			return { prompt }
		end,
		GetInstanceAddedSignal = function()
			return added
		end,
		GetInstanceRemovedSignal = function()
			return removed
		end,
	}
	s.h.services.UserInputService.InputBegan = began
	s.h.services.UserInputService.TouchTapInWorld = tapped
	s.h.services.Workspace = {
		CurrentCamera = {
			WorldToScreenPoint = function()
				local at = opts.point or roblox.Vector3.new(size.width * 0.7, size.height * 0.6, 20)
				return at, true
			end,
		},
	}
	s.h.load(DIR).Start()

	local isNear, isShown = false, false
	-- Roblox shows and hides the prompt after Enabled or the distance changed.
	local function sync()
		for _ = 1, 4 do
			local want = isNear and prompt.Enabled
			if want == isShown then
				break
			end
			isShown = want;
			(if want then shown else hidden).fire(prompt)
		end
		s.h.layout(s.gui("EggStationCard"))
	end
	local self = {
		s = s,
		prompt = prompt,
		removed = removed,
		began = began,
		tapped = tapped,
		sync = sync,
		sent = function(): number
			return sent
		end,
		card = function(): any
			return s.gui("EggStationCard").Card
		end,
		find = function(name: string): any
			return s.h.services.Players.LocalPlayer.PlayerGui:FindFirstChild(name)
		end,
		near = function(value: boolean)
			isNear = value
			sync()
		end,
		press = function()
			if isShown then
				triggered.fire(prompt)
				sync()
			end
		end,
		-- The press Roblox would not let through: the last gate of the controller.
		force = function()
			triggered.fire(prompt)
			sync()
		end,
		hatch = function(uid: string, kind: string)
			s.set("EggLastHatch", `{uid}:{kind}`)
			sync()
		end,
		advance = function(seconds: number)
			s.h.advance(seconds)
			sync()
		end,
	}
	-- Required: whenever the egg could be bought, its chances are on the screen.
	function self.check(what: string)
		if isShown then
			local card = self.card()
			T.isTrue(card.Visible, `{what}: the prompt shows without the chances`)
			T.equal(#card.Body.Odds:GetChildren(), 9, `{what}: five pets and four lines`)
			T.equal(s.menu.top(), nil, `{what}: a window covers the chances`)
			T.equal(self.find("EggReveal"), nil, `{what}: the reveal hides the chances`)
		end
	end
	return self
end

local function luminance(rgb: { number }): number
	local function channel(value: number): number
		local c = value / 255
		return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(rgb[1]) + 0.7152 * channel(rgb[2]) + 0.0722 * channel(rgb[3])
end

local function contrast(a: { number }, b: { number }): number
	local la, lb = luminance(a), luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

return T.suite("Egg station (ADR 0023)", function(test)
	test("required: in no scene can an egg be bought without its chances", function()
		for mask = 0, 63 do
			local function bit(index: number): boolean
				return mask // 2 ^ index % 2 == 1
			end
			local scene = {
				open = bit(0),
				promptShown = bit(1),
				requesting = bit(2),
				pinned = bit(3),
				windowOpen = bit(4),
				revealing = bit(5),
			}
			local shown = EggStationView.shown(scene)
			if shown.prompt and scene.promptShown then
				T.isTrue(shown.card, `scene {mask}: prompt without chances`)
			end
			if shown.prompt then
				T.isTrue(scene.open and not scene.windowOpen and not scene.revealing and not scene.requesting)
			end
			if scene.windowOpen or scene.revealing then
				T.equal(shown.card, false, `scene {mask}`)
			end
		end
	end)

	test("required: an open window turns the prompt off, and a press then sends nothing", function()
		for _, window in { "Upgrades", "Pets", "ZoneTeleport", "ZoneUnlock" } do
			local e = start(PHONE, RICH)
			e.near(true)
			T.equal(e.card().Visible, true, "the card is there at the prompt")
			e.check("near")
			e.s.menu.open(window)
			e.sync()
			T.equal(e.prompt.Enabled, false, `{window} is open`)
			T.equal(e.card().Visible, false)
			e.force()
			T.equal(e.sent(), 0, `{window}: nothing is sent`)
			e.s.menu.close(window)
			e.sync()
			T.equal(e.prompt.Enabled, false, `{window} still fades out`)
			e.advance(UiTheme.Motion.WindowClose)
			T.equal(e.prompt.Enabled, true, `{window} is closed`)
			T.equal(e.card().Visible, true)
			e.check("after the window")
			e.press()
			T.equal(e.sent(), 1)
		end
	end)

	test("required: a station that streams in under an open window starts with its prompt off", function()
		local e = start(PHONE, RICH)
		e.s.menu.open("Pets")
		e.removed.fire(e.prompt)
		e.prompt.Enabled = true
		e.s.h.services.CollectionService.GetInstanceAddedSignal().fire(e.prompt)
		T.equal(e.prompt.Enabled, false)
	end)

	test("required: no purchase while the reveal runs, also one second after the hatch", function()
		local e = start(PHONE, RICH)
		e.near(true)
		e.press()
		T.equal(e.sent(), 1)
		e.hatch("u1", "Marmot")
		for _ = 1, 23 do
			e.check("during the reveal")
			T.equal(e.prompt.Enabled, false)
			e.force()
			e.advance(0.1)
		end
		T.equal(e.sent(), 1, "the server would sell again after 1 s, the client does not ask")
		e.advance(0.2)
		T.equal(e.find("EggReveal"), nil, "over")
		T.equal(e.prompt.Enabled, true)
		e.check("after the reveal")
		e.press()
		T.equal(e.sent(), 2)
	end)

	test("a prompt shown before it was bound: the first press brings up the chances, the second buys", function()
		local e = start(PHONE, RICH)
		e.force()
		T.equal(e.sent(), 0)
		T.equal(e.card().Visible, true)
		e.force()
		T.equal(e.sent(), 1)
	end)

	test("a press without the card on the screen sends nothing", function()
		local e = start(PHONE, RICH)
		e.force()
		T.equal(e.sent(), 0, "the player does not stand at the egg")
	end)

	test("one request: the card says so, the prompt is off, more presses send nothing", function()
		local e = start(PHONE, RICH)
		e.near(true)
		e.press()
		local message = e.card().Body.Message
		T.equal(message.Visible, true)
		T.equal(message.Message.Text, Ui.Text.EggHatching)
		T.equal(e.prompt.Enabled, false)
		T.equal(e.card().Visible, true, "the chances stay")
		e.force()
		e.force()
		T.equal(e.sent(), 1)
		T.equal(e.find("EggReveal"), nil, "nothing is shown before the server answered")
	end)

	test("no answer: the message does not ask to try again, the prompt waits until it is gone", function()
		local e = start(PHONE, RICH)
		e.near(true)
		e.press()
		e.advance(5)
		local message = e.card().Body.Message
		T.equal(message.Message.Text, Station.Text.TimedOut)
		T.equal(string.find(string.lower(message.Message.Text), "again", 1, true), nil)
		T.equal(message:GetAttribute("Kind"), "Warning")
		T.equal(e.prompt.Enabled, false, "a second press could buy a second egg")
		e.advance(2)
		T.equal(message.Visible, false)
		T.equal(e.prompt.Enabled, true, "works again")
		T.equal(e.card().Visible, true, "no gap in the card")
		e.advance(1)
		T.equal(e.card().Visible, true)
		e.check("after the timeout")
		e.near(false)
		T.equal(e.card().Visible, false)
	end)

	test("a late answer still shows the pet, during the message and after it", function()
		for _, wait in { 6, 9 } do
			local e = start(PHONE, RICH)
			e.near(true)
			e.press()
			e.advance(5)
			e.advance(wait - 5)
			e.hatch("late", "RedFox")
			T.equal(e.find("EggReveal"):GetAttribute("Rarity"), "Epic")
			T.equal(e.prompt.Enabled, false)
			T.equal(e.card().Visible, false)
			e.advance(2.5)
			T.equal(e.card().Body.Message.Visible, false, "the message is gone")
			T.equal(e.prompt.Enabled, true)
		end
	end)

	test("enough coins: a check mark behind the price, inside the pill, not only the colour", function()
		for _, size in SIZES do
			for coins, enough in { [5] = false, [1e30] = true } :: { [any]: any } do
				local values = table.clone(RICH)
				values.Coins = coins
				local e = start(size, values)
				local pill = e.find("EggStationLabel").Pill
				T.equal(pill.CheckSlot.Visible, enough, `{coins} coins`)
				if enough then
					local px, _, pw = e.s.h.rect(pill)
					local x, _, w = e.s.h.rect(pill.CheckSlot)
					local rx, _, rw = e.s.h.rect(pill.Price)
					T.isTrue(x >= rx + rw and x + w <= px + pw, `{size.width}x{size.height}`)
					T.isTrue(px >= 0, "the pill fits its label")
				end
			end
		end
	end)

	test("walking away during a request keeps the card until it ends", function()
		local e = start(PHONE, RICH)
		e.near(true)
		e.press()
		e.near(false)
		T.equal(e.card().Visible, true)
		e.advance(5)
		e.advance(2)
		e.advance(Station.PinSeconds)
		T.equal(e.card().Visible, false)
	end)

	test("too few coins, full inventory, still loading: the reason shows and nothing is sent", function()
		local cases = {
			{ "Coins", 120, "Need 120 more", "Warning", false },
			{ "PetInventorySize", 1, "Inventory full!", "Warning", true },
			{ "DataLoadStatus", "Loading", "Loading…", "Waiting", true },
		}
		for _, case in cases :: { { any } } do
			local values = table.clone(RICH) :: { [string]: any }
			values[case[1]] = case[2]
			local e = start(PHONE, values)
			e.near(true)
			local body = e.card().Body
			T.equal(body.Message.Message.Text, case[3])
			T.equal(body.Message:GetAttribute("Kind"), case[4])
			T.equal(body.Message.Message.AutoLocalize, case[5])
			T.equal(body.Header.Price:GetAttribute("CanBuy"), false)
			e.press()
			T.equal(e.sent(), 0, case[3])
			e.s.set(case[1], (RICH :: any)[case[1]])
			T.equal(body.Message.Visible, false, "gone as soon as the server's value changes")
			T.equal(body.Header.Price:GetAttribute("CanBuy"), true)
		end
	end)

	test("a full inventory comes before missing coins, like on the server", function()
		local facts = { loaded = true, price = 240, coins = 0, pets = 50, room = 50 }
		T.equal(EggStationView.obstacle(facts), "Full")
		facts.pets = 49
		T.equal(EggStationView.obstacle(facts), "Coins")
		facts.coins = 240
		T.equal(EggStationView.obstacle(facts), nil)
	end)

	test("an egg that is not on sale: a grey pill, no chances, no prompt", function()
		local e = start(PHONE, RICH)
		e.prompt:SetAttribute(MapConfig.EggStation.OpenAttribute, false)
		e.s.h.fire(e.prompt, `attr:{MapConfig.EggStation.OpenAttribute}`)
		T.equal(e.prompt.Enabled, false)
		local pill = e.find("EggStationLabel").Pill
		T.equal(pill.Closed.Text, "Coming soon")
		T.equal(pill.Closed.Visible, true)
		T.equal(pill.Price.Visible, false)
		T.equal(e.find("EggStationChances").Enabled, false)
	end)

	test("at the station: price and chances, sized in pixels, gone while the card shows", function()
		local e = start(PHONE, RICH)
		local label, chances = e.find("EggStationLabel"), e.find("EggStationChances")
		T.equal(label.Pill.Title.Text, "Egg 1")
		T.equal(label.Pill.EggSlot.Icon:GetAttribute("Icon"), "Egg")
		T.equal(label.Pill.Price.Value.Text, "240")
		T.equal(label.Size.X.Scale, 0)
		T.equal(chances.Size.Y.Scale, 0)
		T.equal(chances.Enabled, true)
		T.isTrue(label.MaxDistance > chances.MaxDistance)
		e.near(true)
		T.equal(label.Enabled, false)
		T.equal(chances.Enabled, false)
		e.near(false)
		T.equal(label.Enabled, true)
	end)

	test("every pet with stars or crown, colour and chance; the egg icon before the name", function()
		local e = start(PHONE, RICH)
		e.near(true)
		local body = e.card().Body
		T.equal(body.Header.IconSlot.Icon:GetAttribute("Icon"), "Egg")
		T.equal(body.Header.Title.Text, "Egg 1")
		local expected = {
			{ "Common", "Snow Hare", "60%" },
			{ "Uncommon", "Alpine Chough", "25%" },
			{ "Rare", "Marmot", "10%" },
			{ "Epic", "Red Fox", "4%" },
			{ "Legendary", "Snowy Owl", "1%" },
		}
		for stars, row in expected do
			local view = body.Odds[row[1]]
			T.equal(view.Pet.Text, row[2])
			T.equal(view.Stars.Text, string.rep("★", stars))
			T.equal(view.Chance.Text, row[3])
		end
	end)

	test("the card keeps clear of HUD, touch controls and ball, and of the event area or says so", function()
		for _, size in SIZES do
			local scale = Layout.scale(size, Ui)
			local what = `{size.width}x{size.height}`
			local full = EggLayout.card(Layout, scale, 0, 5, true, false, false, Station.Card)
			local compact = EggLayout.card(Layout, scale, 0, 5, true, false, true, Station.Card)
			local dock =
				EggLayout.dock(Layout, size, Ui, full.height + full.messageHeight, compact.height, Station.Dock)
			local r = dock.rect
			T.isTrue(r.x >= 0 and r.y >= 0 and r.x + r.width <= size.width and r.y + r.height <= size.height, what)
			local hud = Layout.hud(size, Ui, #Ui.LeftButtons)
			local parts = EggLayout.hudParts(Layout, size, Ui)
			table.insert(parts, hud.hint)
			for _, zone in Layout.zoneList(Layout.zones(size, Ui)) do
				table.insert(parts, zone)
			end
			for index, part in parts do
				T.equal(Layout.overlaps(r, part), false, `{what} part {index}`)
			end
			local events = EggLayout.eventArea(Layout, size, Ui, Station.Dock)
			T.equal(Layout.overlaps(r, events), dock.coversEvents, `{what} events`)
			local yields = Layout.isPhone(size, Ui) or table.find(EVENTS_YIELD, what) ~= nil
			T.equal(dock.coversEvents, yields, `{what}: the events step aside`)
			-- Guardrail: at most two thirds of a phone's width and height.
			if Layout.isPhone(size, Ui) then
				T.isTrue(r.width <= size.width * 2 / 3 and r.height <= size.height * 2 / 3, what)
			end
		end
	end)

	test("the chance column has 14 px for 59.99%, the stars 12 px", function()
		for _, size in SIZES do
			local scale = Layout.scale(size, Ui)
			local row = EggLayout.card(Layout, scale, 300, 5, true, false, false, Station.Card).rows[1]
			for _, case in
				{
					{ row.chance, "59.99%", "FredokaOne", Station.Card.ChanceSize, 14 },
					{ row.stars, "★★★★★", "BuilderSansBold", Station.Card.StarSize, 12 },
				} :: { any }
			do
				local maximum = Layout.px(case[4], scale)
				local fitted = TextMetrics.fit(case[3], case[2], maximum, case[1].width, case[1].height)
				T.isTrue(fitted >= case[5], `{size.width}x{size.height} {case[2]}: {fitted} px`)
			end
		end
	end)

	test("a reveal is still seen while the HUD hides none of the pet", function()
		local scale = Layout.scale(PHONE, Ui)
		local Look = PetUi.EggReveal
		local hud = EggLayout.hudParts(Layout, PHONE, Ui)[1]
		local function seen(above: number): boolean
			-- The circle's top edge this far above the lower edge of the HUD's top centre.
			local box = EggLayout.revealBox(Layout, scale, { x = PHONE.width / 2, y = 0 }, Look)
			box.y = hud.y + hud.height - above
			return EggLayout.stillSeen(Layout, PHONE, Ui, box, Look)
		end
		T.equal(seen(0), true)
		T.equal(seen(10), true, "the edge of the circle may slip behind it")
		T.equal(seen(40), false, "the picture may not")
	end)

	test("the events step aside only while the card needs their place", function()
		for _, size in { PHONE, PC } do
			local e = start(size, RICH)
			local events = roblox.Instance.new("ScreenGui")
			events.Name = "EventHud"
			events.Parent = e.s.h.services.Players.LocalPlayer.PlayerGui
			e.near(true)
			T.equal(events.Enabled, not size.touch)
			e.s.menu.open("Pets")
			e.sync()
			T.equal(events.Enabled, true, "back while a window is open")
			e.s.menu.close("Pets")
			e.advance(UiTheme.Motion.WindowClose)
			e.near(false)
			T.equal(events.Enabled, true, "back after the egg")
		end
	end)

	-- The real text size of every visible label below `root` (fonts' own widths, not TextBounds).
	local function checkTexts(e: any, root: any, what: string)
		e.s.h.layout(root)
		for _, item in root:GetDescendants() do
			local isText = item:IsA("TextLabel") and item.Text ~= "" and item.Name ~= "Glyph"
			local node = item
			while isText and node ~= root do
				isText = node.Visible
				node = node.Parent
			end
			if isText and not string.find(item.Name, "Fleck") then
				local _, _, w, h = e.s.h.rect(item)
				local maximum = item:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
				local fitted = TextMetrics.fit(item.Font.Name, item.Text, maximum, w, h)
				-- Stars are a caption; the price is a key value.
				local isPrice = item.Name == "Value" and item.Parent.Name == "Price"
				local floor = if item.Name == "Stars" then 12 elseif isPrice then 18 else 14
				T.isTrue(fitted >= floor, `{what} {item.Parent.Name}.{item.Name} "{item.Text}": {fitted} px`)
				if item.AutoLocalize then
					local long = item.Text .. string.rep("n", math.ceil(#item.Text * 0.4))
					local longFitted = TextMetrics.fit(item.Font.Name, long, maximum, w, h)
					T.isTrue(longFitted >= 9, `{what} "{item.Text}" 40 % longer: {longFitted} px`)
				end
			end
		end
	end

	test("real text sizes on every screen: card with each message, station, reveal", function()
		for _, size in SIZES do
			RobloxHarness.release()
			local what = `{size.width}x{size.height}`
			local e = start(size, RICH)
			for _, name in { "EggStationLabel", "EggStationChances" } do
				checkTexts(e, e.find(name), what)
			end
			e.near(true)
			checkTexts(e, e.card(), what)
			e.s.set("Coins", 0)
			checkTexts(e, e.card(), `{what} poor`)
			e.s.set("PetInventorySize", 1)
			checkTexts(e, e.card(), `{what} full`)
			e.s.set("DataLoadStatus", "Loading")
			checkTexts(e, e.card(), `{what} loading`)
			for name, value in RICH :: { [string]: any } do
				e.s.set(name, value)
			end
			e.press()
			checkTexts(e, e.card(), `{what} waiting`)
			e.advance(5)
			checkTexts(e, e.card(), `{what} no answer`)
			e.hatch("u", "AlpineChough")
			e.advance(Reveal.BurstAt)
			e.s.h.finishTweens()
			checkTexts(e, e.find("EggReveal").Reveal, `{what} reveal`)
		end
	end)

	test("on the smallest phones the message takes the place of the name, the price stays", function()
		local e = start(SMALL, RICH)
		e.near(true)
		local body = e.card().Body
		local height = e.card().Size.Y.Offset
		T.equal(body.Header.Title.Visible, true)
		e.s.set("Coins", 0)
		e.sync()
		T.equal(body.Header.Title.Visible, false)
		T.equal(body.Header.Price.Visible, true)
		T.equal(e.card().Size.Y.Offset, height)
		local mx, _, mw = e.s.h.rect(body.Message)
		local px = e.s.h.rect(body.Header.Price)
		T.isTrue(mx + mw <= px, `message ends at {mx + mw}, price starts at {px}`)
		e.s.set("Coins", 1000)
		T.equal(body.Header.Title.Visible, true)
	end)

	test("reveal: egg, crack, pet, hold, end; every rarity has its own effect", function()
		local kinds =
			{ Common = "SnowHare", Uncommon = "AlpineChough", Rare = "Marmot", Epic = "RedFox", Legendary = "SnowyOwl" }
		local seen: { [string]: boolean } = {}
		for rarity, kind in kinds do
			local e = start(PHONE, RICH)
			e.near(true)
			e.press()
			e.hatch("u", kind)
			local gui = e.find("EggReveal")
			T.equal(gui:GetAttribute("Phase"), "Wobble")
			T.equal(gui.Reveal.Egg.Visible, true)
			T.equal(gui.Reveal:FindFirstChild("Pet"), nil, "the pet is not given away")
			e.advance(Reveal.CrackAt)
			T.equal(gui.Reveal.Egg.Crack.Visible, true)
			T.equal(gui.Reveal.Egg.Rotation, 0)
			T.equal(gui.Reveal.Glow.Visible, true)
			e.advance(Reveal.BurstAt - Reveal.CrackAt)
			e.s.h.finishTweens()
			e.s.h.layout(gui)
			T.equal(gui.Reveal.Egg.Visible, false)
			local card = gui.Reveal.Pet.Card
			T.equal(card.New.Text.Text, "New Pet!")
			T.equal(card.Rarity.RarityName.Text, rarity)
			local burst = gui.Reveal.Burst
			local rings = 0
			for _, child in burst:GetChildren() do
				rings += if string.find(child.Name, "Ring") then 1 else 0
			end
			local key = `{#burst.Flecks:GetChildren()} {rings} {#burst.Bars:GetChildren()}`
			T.isTrue(not seen[key], `{rarity} looks like another rarity: {key}`)
			seen[key] = true
			local big = rarity == "Legendary"
			T.equal(e.find("EggRevealTint") ~= nil, big)
			local last = if big then Reveal.BigEndAt else Reveal.EndAt
			e.advance(last - Reveal.BurstAt - 0.05)
			T.isTrue(e.find("EggReveal") ~= nil, `{rarity} still holds`)
			e.advance(0.1)
			T.equal(e.find("EggReveal"), nil)
			T.equal(e.find("EggRevealTint"), nil)
		end
	end)

	test("Legendary: one banner, at the pop or after the reveal, never over the pet", function()
		local function banners(point: any): (any, () -> any)
			local e = start(PHONE, RICH, { point = point })
			e.near(true)
			e.press()
			e.hatch("u", "SnowyOwl")
			return e, function(): any
				return e.s.gui("SimulatorHud").Popup
			end
		end
		local far, farPopup = banners(roblox.Vector3.new(700, 250, 20))
		far.advance(Reveal.BurstAt)
		T.equal(farPopup().Visible, true, "with the pet")
		local close, closePopup = banners(roblox.Vector3.new(480, 200, 20))
		close.advance(Reveal.BurstAt)
		T.equal(closePopup().Visible, false, "it would cover the pet")
		close.advance(Reveal.BigEndAt - Reveal.BurstAt)
		T.equal(closePopup().Visible, true, "then after it")
	end)

	test("the end: a press on the prompt's key or a tap after the burst, not before, and not a drag", function()
		local Enum = roblox.Enum
		local function key(name: string): any
			return { KeyCode = Enum.KeyCode[name], UserInputType = Enum.UserInputType.Keyboard }
		end
		local e = start(PHONE, RICH)
		e.near(true)
		e.press()
		e.hatch("u", "Marmot")
		e.advance(Reveal.BurstAt)
		e.began.fire(key("E"), false)
		e.tapped.fire(nil, false)
		T.isTrue(e.find("EggReveal") ~= nil, "the double tap that bought the egg does not end it")
		e.advance(Reveal.HoldAt - Reveal.BurstAt)
		e.began.fire(key("W"), false)
		e.tapped.fire(nil, true)
		T.isTrue(e.find("EggReveal") ~= nil, "other keys and taps on a button do not")
		e.began.fire(key("E"), false)
		e.sync()
		T.equal(e.find("EggReveal"), nil)
		T.equal(e.prompt.Enabled, true)
		e.check("after the skip")
		T.equal(e.began.count(), 0, "every connection is gone")
		T.equal(e.tapped.count(), 0)
		e.advance(5)
		T.equal(e.find("EggReveal"), nil, "old timers do nothing")
	end)

	test("a new hatch replaces a running reveal at once", function()
		local e = start(PHONE, RICH)
		e.near(true)
		e.hatch("a", "SnowHare")
		e.advance(1.3)
		e.hatch("b", "RedFox")
		local count = 0
		for _, gui in e.s.h.services.Players.LocalPlayer.PlayerGui:GetChildren() do
			count += if gui.Name == "EggReveal" then 1 else 0
		end
		T.equal(count, 1)
		T.equal(e.find("EggReveal"):GetAttribute("Rarity"), "Epic")
		T.equal(e.began.count(), 0)
		e.advance(1.2)
		T.isTrue(e.find("EggReveal") ~= nil, "the timers of the first one are dead")
		e.advance(1.3)
		T.equal(e.find("EggReveal"), nil)
	end)

	test("the reveal stands on the screen when the station is out of view", function()
		local e = start(PHONE, RICH, { point = roblox.Vector3.new(2000, 100, 20) })
		e.near(true)
		e.press()
		e.hatch("u", "Marmot")
		local gui = e.find("EggReveal")
		T.equal(gui:GetAttribute("Host"), "Screen")
		T.isTrue(gui:IsA("ScreenGui"))
		e.advance(Reveal.BurstAt)
		e.s.h.finishTweens()
		local _, y, _, h = e.s.h.rect(gui.Reveal.Pet.Card)
		T.isTrue(y > 0 and y + h <= PHONE.height, `{y} {h}`)
	end)

	test("the HUD never covers the pet: at the station, straight ahead, and on the screen", function()
		-- The label anchor in shares of the screen. The first is what a player sees who stands 8 studs
		-- in front of the egg, the second is beside the HUD, the third out of view.
		local points = { { 0.5, 0.336 }, { 0.72, 0.5 }, { 3, 0.5 } }
		local hosts: { [string]: number } = { Station = 0, Screen = 0 }
		for _, size in SIZES do
			RobloxHarness.release()
			for index, share in points do
				local point = roblox.Vector3.new(size.width * share[1], size.height * share[2], 20)
				local what = `{size.width}x{size.height} point {index}`
				local e = start(size, RICH, { point = point })
				e.near(true)
				e.press()
				e.hatch("u", "Marmot")
				local gui = e.find("EggReveal")
				local host = gui:GetAttribute("Host")
				hosts[host] += 1
				if index == 3 or (index == 1 and Layout.isPhone(size, Ui)) then
					T.equal(host, "Screen", what)
				end
				e.advance(Reveal.BurstAt)
				e.s.h.finishTweens()
				e.s.h.layout(gui)
				-- A billboard's children count from its corner; its middle point is the anchor.
				local ox, oy = 0, 0
				if host == "Station" then
					local full = gui.Size.Y.Offset
					ox, oy = point.X - full / 2, point.Y - full * PetUi.EggReveal.CentreY / PetUi.EggReveal.Size
				end
				for _, name in { "CircleEdge", "CardEdge" } do
					local x, y, w, h = e.s.h.rect(gui.Reveal.Pet[name])
					local r = { x = x + ox, y = y + oy, width = w, height = h }
					for number, part in EggLayout.hudParts(Layout, size, Ui) do
						T.equal(Layout.overlaps(r, part), false, `{what} {host} {name}, HUD part {number}`)
					end
					T.isTrue(r.x >= 0 and r.y >= 0 and r.y + h <= size.height, `{what} {host} {name} on the screen`)
				end
			end
		end
		T.isTrue(hosts.Station > 0 and hosts.Screen > 0, "both hosts were tested")
	end)

	test("fewer effects: no wobble, burst or tint; light, card and banner stay", function()
		local e = start(PHONE, RICH, nil)
		e.s.h.services.GuiService.ReducedMotionEnabled = true
		e.hatch("u", "SnowyOwl")
		local gui = e.find("EggReveal")
		T.equal(gui.Reveal.Egg.Rotation, 0)
		e.advance(Reveal.CrackAt)
		T.equal(gui.Reveal.Glow.Visible, true)
		e.advance(Reveal.BurstAt - Reveal.CrackAt)
		T.equal(gui.Reveal:FindFirstChild("Burst"), nil)
		T.equal(e.find("EggRevealTint"), nil)
		T.equal(gui.Reveal.Pet.Visible, true)
		e.advance(Reveal.BigEndAt)
		T.equal(e.s.gui("SimulatorHud").Popup.Visible, true)
	end)

	test("contrast: rarity text 4.5:1 on the cards, also over snow and on the rainbow", function()
		local white = { 255, 255, 255 }
		local surface = Ui.Colours.Surface
		local overSnow = {}
		for index = 1, 3 do
			overSnow[index] = surface[index] * (1 - Ui.PanelTransparency) + 255 * Ui.PanelTransparency
		end
		for id, tier in RarityConfig.Tiers do
			for name, background in { surface = surface, overSnow = overSnow } do
				local ratio = contrast(tier.Color, background)
				T.isTrue(ratio >= 4.5, `{id} on {name}: {ratio}`)
			end
		end
		for index, stop in PetUi.EggReveal.RainbowCard do
			T.isTrue(contrast(RarityConfig.Tiers.Secret.Color, stop) >= 4.5, `Secret on stop {index}`)
			T.isTrue(contrast(white, stop) >= 4.5, `white on stop {index}`)
		end
		T.isTrue(contrast(white, Ui.Colours.Primary) >= 4.5, "price on red")
		T.isTrue(contrast(white, Ui.Colours.SurfaceRaised) >= 4.5, "price on grey")
		T.isTrue(contrast(Ui.Colours.Warning, overSnow) >= 4.5, "message")
	end)
end)
