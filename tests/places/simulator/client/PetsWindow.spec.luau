--!strict
-- The pets window (#41, #197, ADR 0013, ADR 0020): pure rules of PetsView, then the real window on
-- the headless screen harness: one request per press, its answer, its timeout, cells that never
-- move, and text sizes on real screens.

local T = require("../../../TestKit")
local roblox = require("@lune/roblox") :: any
local E = require("../../../helpers/Economy")
local P = require("../../../helpers/Pets")
local ScreenHarness = require("../../../client/Ui/ScreenHarness")
local TextMetrics = require("../../../client/Ui/TextMetrics")
local PetUi = require("../../../../src/shared/Config/PetUi") :: any
local RarityConfig = require("../../../../src/shared/Config/Rarity") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../../src/shared/Config/UiTheme") :: any
local PetsView = require("../../../../src/places/simulator/client/PetsWindowController/PetsView")

local View = PetUi.PetsWindow
local deps: any = {
	catalogue = P.Catalogue,
	rarity = E.Rarity,
	number = E.NumberFormat.number,
	text = Ui.Text,
	config = View,
}

type Size = { width: number, height: number, touch: boolean }
local SMALL: Size = { width = 667, height = 317, touch = true }
local PHONE: Size = { width = 844, height = 390, touch = true }
local PC: Size = { width = 1920, height = 1080, touch = false }
local LOW: Size = { width = 740, height = 320, touch = true }
local SIZES: { Size } = {
	SMALL,
	LOW,
	{ width = 844, height = 332, touch = true },
	PHONE,
	{ width = 1180, height = 820, touch = true },
	PC,
}

-- c1 is equipped and one more slot is free.
local FEW = "a1:SnowHare:0;b1:SnowyOwl:0;c1:Marmot:1;d1:RedFox:0;e1:AlpineChough:0;f1:SnowHare:0"

local function inventory(count: number, equipped: number): string
	local kinds = { "SnowHare", "AlpineChough", "Marmot", "RedFox", "SnowyOwl" }
	local parts = {}
	for index = 1, count do
		table.insert(parts, `p{index}:{kinds[(index - 1) % #kinds + 1]}:{if index <= equipped then 1 else 0}`)
	end
	return table.concat(parts, ";")
end

local function attributes(pets: string, slots: number): { [string]: any }
	return {
		DataLoadStatus = "Loaded",
		PetInventory = pets,
		PetSlots = slots,
		PetInventorySize = 50,
		PetMultiplier = 1.22,
	}
end

local function start(size: Size, values: { [string]: any }): (any, any, { { any } })
	local sent = {}
	local remote = {
		FireServer = function(_self: any, ...: any)
			table.insert(sent, { ... })
		end,
	}
	local s = ScreenHarness.start("simulator", size, values, { PetEquip = remote })
	s.menu.open("Pets")
	s.h.finishTweens()
	local window = (s.gui("PetsHud") :: any).PetsWindow
	s.h.layout(s.gui("PetsHud"))
	return s, window, sent
end

local function shownCells(window: any): { any }
	local found = {}
	for _, item in window.Content.Grid:GetChildren() do
		if item:IsA("TextButton") and item.Visible then
			table.insert(found, item)
		end
	end
	return found
end

local function isShown(item: any, stop: any): boolean
	local current = item
	while current ~= stop do
		if not current.Visible then
			return false
		end
		current = current.Parent
	end
	return true
end

-- The text size TextScaled picks. Not TextBounds.Y, which is the drawn height: a line is about a
-- quarter higher than its text size.
local function textSizeOf(label: any): number
	local most = label:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
	local size = TextMetrics.fit(label.Font.Name, label.Text, most, label.AbsoluteSize.X, label.AbsoluteSize.Y)
	return size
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

return T.suite("Pets window (ADR 0013, ADR 0020)", function(test)
	local entries = {
		{ uid = "a", kind = "SnowHare", equipped = false },
		{ uid = "b", kind = "SnowyOwl", equipped = false },
		{ uid = "c", kind = "Marmot", equipped = true },
	}

	test("a fresh list: equipped first, then rarest; states and texts", function()
		local cells = PetsView.cells(entries, 3, deps)
		T.equal(cells[1].uid, "c", "equipped first")
		T.equal(cells[2].uid, "b", "then the legendary")
		T.equal(cells[3].uid, "a")
		T.equal(cells[1].state, "Equipped")
		T.equal(cells[2].state, "Equip")
		T.equal(cells[2].stars, "★★★★★")
		T.equal(cells[2].rarityName, "Legendary")
		T.equal(cells[2].bonusText, "×1.7")
		local full = PetsView.cells(entries, 1, deps)
		T.equal(full[2].state, "SlotsFull")
		T.equal(full[1].state, "Equipped", "an equipped pet can always be unequipped")
		T.equal(PetsView.cells(entries, nil, deps)[2].state, "SlotsFull", "no slot count: nothing can be equipped")
	end)

	test("a shown order stays, new pets go to the end", function()
		local changed = {
			{ uid = "new", kind = "SnowyOwl", equipped = false },
			{ uid = "a", kind = "SnowHare", equipped = true },
			{ uid = "b", kind = "SnowyOwl", equipped = false },
			{ uid = "c", kind = "Marmot", equipped = false },
		}
		local cells = PetsView.cells(changed, 3, deps, { "c", "b", "a" })
		local uids = {}
		for _, cell in cells do
			table.insert(uids, cell.uid)
		end
		T.equal(table.concat(uids, " "), "c b a new")
	end)

	test("the first choice is a pet that can be equipped", function()
		T.equal((PetsView.firstChoice(PetsView.cells(entries, 3, deps)) :: any).uid, "b")
		T.equal((PetsView.firstChoice(PetsView.cells(entries, 1, deps)) :: any).uid, "c", "full slots: the first pet")
		T.equal(PetsView.firstChoice({}), nil)
	end)

	test("header: values, dashes while not loaded, large multipliers with K", function()
		local head = PetsView.header(entries, 3, 1.22, 50, true, deps)
		T.equal(head.slots, "1/3")
		T.equal(head.multiplier, "×1.22")
		T.equal(head.count, "3/50")
		T.equal(PetsView.header(entries, 3, 1234.5, 50, true, deps).multiplier, "×1.2K")
		for _, text in PetsView.header(entries, 3, 1.22, 50, false, deps) :: any do
			T.equal(text, Ui.Text.Missing)
		end
	end)

	test("a missing attribute is loading, never an empty inventory", function()
		T.equal(PetsView.mode("Loaded", nil, 3, 50, 0), "Loading")
		T.equal(PetsView.mode("Loaded", "", nil, 50, 0), "Loading")
		T.equal(PetsView.mode(nil, "", 3, 50, 0), "Loading")
		T.equal(PetsView.mode("Loaded", "", 3, 50, 0), "Empty")
		T.equal(PetsView.mode("Failed", FEW, 3, 50, 6), "Error")
		T.equal(PetsView.mode("Loaded", FEW, 3, 50, 6), "Pets")
	end)

	test("grid: no scrollbar while all fits, flat cells on low screens", function()
		local few = PetsView.grid(620, 340, 9, 1.25, 6, View)
		T.equal(few.wide, true)
		T.equal(few.columns, 5)
		T.equal(few.scrolls, false)
		local many = PetsView.grid(620, 340, 50, 1.25, 6, View)
		T.equal(many.scrolls, true)
		T.isTrue(many.cellWidth < few.cellWidth, "the bar takes its room")
		local last = PetsView.cellRect(many, 50)
		T.isTrue(last.x + last.width + many.inset + 6 <= 620, "clear of the scrollbar")
		T.equal(last.y + last.height + many.inset, many.canvas)
		local low = PetsView.grid(228, 60, 50, 0.85, 6, View)
		T.isTrue(low.cellHeight + 2 * low.inset <= 60, "one whole row in view")
		T.isTrue(low.cellHeight >= Ui.MinTouchTarget, `touch height {low.cellHeight}`)
		local none = PetsView.grid(293, 107, 0, 1, 6, View)
		T.equal(none.canvas, 0)
	end)

	test("opening shows the chosen pet, equipping never scrolls", function()
		local cases = {
			{ size = SMALL, slots = 4, equipped = 3 },
			{ size = LOW, slots = 6, equipped = 5 },
			{ size = PHONE, slots = 8, equipped = 7 },
			{ size = PC, slots = 12, equipped = 11 },
		}
		for _, case in cases do
			local pets = inventory(50, case.equipped)
			local s, window = start(case.size, attributes(pets, case.slots))
			local grid, detail = window.Content.Grid, window.Content.Detail
			local function offset(item: any, stroke: number): (number, number)
				local top = item.Position.Y.Offset - grid.CanvasPosition.Y
				return top - stroke, top + item.AbsoluteSize.Y + stroke
			end
			local path = `{case.size.width}x{case.size.height}`
			local chosen = grid:FindFirstChild(detail:GetAttribute("Uid"))
			T.isTrue(chosen ~= nil and chosen.Visible, `{path}: the chosen cell exists`)
			T.equal(chosen:GetAttribute("State"), "Equip", path)
			local top, bottom = offset(grid.Chosen, UiTheme.Stroke.Strong)
			T.isTrue(top >= 0 and bottom <= grid.AbsoluteSize.Y, `{path}: frame {top} to {bottom}`)

			-- The player scrolls back up; the answer to a request must not move the list again.
			grid.CanvasPosition = roblox.Vector2.new(0, 0)
			s.h.fire(grid, "prop:CanvasPosition")
			s.h.fire(detail.Equip, "Activated")
			local uid = detail:GetAttribute("Uid")
			s.set("PetInventory", (string.gsub(pets, `({uid}:%a+):0`, "%1:1")))
			T.equal(detail.Equip.Label.Text, Ui.Text.PetsUnequip, path)
			T.equal(grid.CanvasPosition, roblox.Vector2.new(0, 0), path)

			s.menu.close("Pets")
			s.h.finishTweens()
			s.menu.open("Pets")
			s.h.finishTweens()
			top, bottom = offset(grid.Chosen, UiTheme.Stroke.Strong)
			T.isTrue(top >= 0 and bottom <= grid.AbsoluteSize.Y, `{path}: in view again after reopening`)
		end
	end)

	test("a window opened while loading shows the chosen pet once the pets arrive", function()
		local s, window = start(SMALL, { DataLoadStatus = "Loading" })
		local grid = window.Content.Grid
		T.equal(grid.CanvasPosition.Y, 0)
		for name, value in attributes(inventory(50, 3), 4) do
			s.set(name, value)
		end
		T.isTrue(grid.CanvasPosition.Y > 0)
		T.isTrue(grid.Chosen.Position.Y.Offset >= grid.CanvasPosition.Y)
	end)

	test("the frames of neighbours never touch", function()
		local strong = UiTheme.Stroke.Strong
		T.isTrue(View.Grid.Gap > 3 * strong, "chosen and equipped beside equipped")
		T.equal(View.Grid.Inset, 2 * strong)
	end)

	test("stars keep 3 px to the frame and 12 px of height", function()
		T.equal(PetsView.starSize(60, 0.975, 14, View), 13)
		T.equal(PetsView.starSize(60, 0.85, 14, View), 12)
		T.equal(PetsView.starSize(112, 1.25, 14, View), 18)
		T.equal(PetsView.starSize(40, 1, 14, View), 12, "never below the caption floor")
	end)

	test("every index in view is inside the range of kept cells", function()
		local count = 50
		local grid = PetsView.grid(293, 105, count, 0.975, 6, View)
		for scroll = -20, grid.canvas + 20, 7 do
			local first, last = PetsView.visible(grid, scroll, 105, count, 1)
			local at = math.clamp(scroll, 0, grid.canvas - 105)
			T.isTrue(first >= 1 and last <= count)
			T.isTrue(last - first + 1 <= 5 * grid.columns, `{last - first + 1} cells at {scroll}`)
			for index = 1, count do
				local r = PetsView.cellRect(grid, index)
				if r.y + r.height > at and r.y < at + 105 then
					T.isTrue(index >= first and index <= last, `cell {index} at scroll {scroll}`)
				end
			end
		end
	end)

	test("white bonus and rarity stars are readable on every cell", function()
		for id, tier in RarityConfig.Tiers do
			local top, _, strip = PetsView.cellTones(tier.FillColor, Ui.Colours.Outline, View)
			local onTop, onStrip = contrast(Ui.Colours.Text, top), contrast(tier.Color, strip)
			T.isTrue(onTop >= 4.5, string.format("bonus on %s %.2f", id, onTop))
			-- The hover veil lies over the whole cell, also over the stars.
			local shade = UiTheme.Shade.Hover
			local function veiled(colour: { number }): { number }
				local out = {}
				for i = 1, 3 do
					out[i] = colour[i] * shade.Transparency + Ui.Colours[shade.Colour][i] * (1 - shade.Transparency)
				end
				return out
			end
			local hoverTop = contrast(veiled(Ui.Colours.Text), veiled(top))
			local hoverStrip = contrast(veiled(tier.Color), veiled(strip))
			T.isTrue(hoverTop >= 4.5, string.format("hovered bonus on %s %.2f", id, hoverTop))
			T.isTrue(hoverStrip >= 4.5, string.format("hovered stars on %s %.2f", id, hoverStrip))
			T.isTrue(onStrip >= 4.5, string.format("stars on %s %.2f", id, onStrip))
		end
	end)

	test("equip: one request, waiting, confirmed by the server's attribute", function()
		local s, window, sent = start(PHONE, attributes(FEW, 3))
		local detail = window.Content.Detail
		T.equal(detail:GetAttribute("Uid"), "b1", "the best free pet is chosen")
		s.h.fire(detail.Equip, "Activated")
		s.h.fire(detail.Equip, "Activated")
		T.equal(#sent, 1, "a second press sends nothing")
		T.equal(sent[1][1], "b1")
		T.equal(sent[1][2], true)
		T.equal(detail.Equip:GetAttribute("State"), "Waiting")
		T.equal(window.Content.Grid.Spinner.Visible, true, "the pet shows it waits")
		T.equal(window.Content.Grid.b1:GetAttribute("State"), "Equip", "not equipped before the server says so")

		s.set("PetMultiplier", 1.92)
		T.equal(detail.Equip:GetAttribute("State"), "Waiting", "another attribute is no answer")
		s.set("PetInventory", (string.gsub(FEW, "b1:SnowyOwl:0", "b1:SnowyOwl:1")))
		T.equal(detail.Equip:GetAttribute("State"), "Normal")
		T.equal(detail.Equip.Label.Text, Ui.Text.PetsUnequip)
		T.equal(window.Content.Grid.Spinner.Visible, false)
		T.equal(window.Content.Grid.b1.EquippedMark.Visible, true, "a check mark, not only a colour")
		s.h.fire(detail.Equip, "Activated")
		T.equal(sent[2][2], false, "now it unequips")
	end)

	test("one request at a time, also when another pet is chosen meanwhile", function()
		local s, window, sent = start(PHONE, attributes(FEW, 3))
		local detail, grid = window.Content.Detail, window.Content.Grid
		s.h.fire(detail.Equip, "Activated")
		local at = grid.Spinner.Position
		s.h.fire(grid.d1, "Activated")
		T.equal(detail:GetAttribute("Uid"), "d1")
		T.equal(detail.Equip:GetAttribute("State"), "Waiting")
		T.equal(grid.Spinner.Position, at, "the spinner stays on the pet that was asked for")
		s.h.fire(detail.Equip, "Activated")
		T.equal(#sent, 1)
		s.set("PetInventory", (string.gsub(FEW, "b1:SnowyOwl:0", "b1:SnowyOwl:1")))
		T.equal(detail.Equip:GetAttribute("State"), "Normal")
		s.h.fire(detail.Equip, "Activated")
		T.equal(sent[2][1], "d1")
	end)

	test("no answer: message after 5 s, the button works again, a late answer clears it", function()
		for _, size in { SMALL, PHONE, PC } do
			local s, window, sent = start(size, attributes(FEW, 3))
			local detail = window.Content.Detail
			s.h.fire(detail.Equip, "Activated")
			s.h.advance(UiTheme.Request.TimeoutSeconds)
			T.equal(detail.Message.Visible, true)
			T.equal(detail.Message.Message.Text, UiTheme.Text.TimedOut)
			T.equal(detail.Rarity.Visible, false, "never two texts in one place")
			T.equal(detail.Equip:GetAttribute("State"), "Normal")
			s.h.layout(s.gui("PetsHud"))
			local textSize = textSizeOf(detail.Message.Message)
			T.isTrue(textSize >= 14, `{size.width}: message at {textSize} px`)

			s.h.fire(window.Content.Grid.d1, "Activated")
			T.equal(detail.Message.Visible, false, "it is not about the other pet")
			s.h.fire(window.Content.Grid.b1, "Activated")
			T.equal(detail.Message.Visible, true)
			s.set("PetInventory", (string.gsub(FEW, "b1:SnowyOwl:0", "b1:SnowyOwl:1")))
			T.equal(detail.Message.Visible, false, "late, but done")
			T.equal(detail.Rarity.Visible, true)
			T.equal(#sent, 1)
		end
	end)

	test("the message goes by itself and a retry sends again", function()
		local s, window, sent = start(PHONE, attributes(FEW, 3))
		local detail = window.Content.Detail
		s.h.fire(detail.Equip, "Activated")
		s.h.advance(UiTheme.Request.TimeoutSeconds)
		s.h.advance(UiTheme.Request.MessageSeconds)
		T.equal(detail.Message.Visible, false)
		s.h.fire(detail.Equip, "Activated")
		T.equal(#sent, 2)
	end)

	test("full slots: grey button, the reason beside it, nothing sent", function()
		local s, window, sent = start(SMALL, attributes(FEW, 1))
		local detail = window.Content.Detail
		T.equal(detail.Equip.Label.Text, Ui.Text.PetsUnequip, "the equipped pet can go")
		s.h.fire(window.Content.Grid.b1, "Activated")
		T.equal(detail.Equip:GetAttribute("State"), "Disabled")
		T.equal(detail.Equip.Label.Text, Ui.Text.PetsSlotsFull)
		T.equal(detail.SlotsFullHint.Visible, true)
		s.h.fire(detail.Equip, "Activated")
		T.equal(#sent, 0)
	end)

	test("equipping moves no cell and keeps the scroll position", function()
		for _, size in SIZES do
			local pets = inventory(50, 1)
			local s, window = start(size, attributes(pets, 3))
			local grid = window.Content.Grid
			grid.CanvasPosition = roblox.Vector2.new(0, 120)
			s.h.fire(grid, "prop:CanvasPosition")
			local before = {}
			for _, cell in shownCells(window) do
				before[cell.Name] = cell.Position
			end
			s.set("PetInventory", (string.gsub(pets, "p20:SnowyOwl:0", "p20:SnowyOwl:1")))
			T.equal(grid.CanvasPosition, roblox.Vector2.new(0, 120))
			local seen = 0
			for _, cell in shownCells(window) do
				seen += 1
				T.equal(cell.Position, before[cell.Name], `{size.width}: {cell.Name}`)
			end
			T.isTrue(seen > 0)
		end
	end)

	test("a cell always shows and chooses the pet of its place", function()
		local s, window = start(PHONE, attributes(inventory(50, 0), 3))
		local grid = window.Content.Grid
		for _, scroll in { 0, 200, 700, 400, 0 } do
			grid.CanvasPosition = roblox.Vector2.new(0, scroll)
			s.h.fire(grid, "prop:CanvasPosition")
			local taken = {}
			for _, cell in shownCells(window) do
				local key = `{cell.Position.X.Offset},{cell.Position.Y.Offset}`
				T.equal(taken[key], nil, `two cells at {key}`)
				taken[key] = true
				local kind = cell:GetAttribute("Kind")
				T.equal(cell.PetName.Text, P.Catalogue.get(kind).name)
				s.h.fire(cell, "Activated")
				T.equal(window.Content.Detail:GetAttribute("Uid"), cell.Name)
			end
		end
	end)

	test("controller: Equip is one step right of every row, and back to the chosen pet", function()
		for _, size in SIZES do
			local s, window = start(size, attributes(inventory(50, 1), 3))
			local grid, equip = window.Content.Grid, window.Content.Detail.Equip
			for _, scroll in { 0, 300, grid.CanvasSize.Y.Offset, 90 } do
				grid.CanvasPosition = roblox.Vector2.new(0, scroll)
				s.h.fire(grid, "prop:CanvasPosition")
				for _, cell in shownCells(window) do
					local ends = true
					for _, other in shownCells(window) do
						local to = other.Position
						if to.Y == cell.Position.Y and to.X.Offset > cell.Position.X.Offset then
							ends = false
						end
					end
					local beside = cell.NextSelectionRight
					T.equal(beside == equip, ends, `{size.width}: {cell.Name}`)
					if not ends then
						T.equal(beside.Position.Y, cell.Position.Y, "the cell beside it")
						T.isTrue(beside.Visible and beside.Position.X.Offset > cell.Position.X.Offset)
					end
				end
			end
			grid.CanvasPosition = roblox.Vector2.new(0, 0)
			s.h.fire(grid, "prop:CanvasPosition")
			for _, cell in shownCells(window) do
				s.h.fire(cell, "Activated")
				T.equal(equip.NextSelectionLeft, cell)
			end
		end
	end)

	test("controller: the focused cell differs from the chosen one", function()
		local _, window = start(PHONE, attributes(FEW, 3))
		for _, cell in shownCells(window) do
			local line = cell.SelectionImageObject.Line:FindFirstChildOfClass("UIStroke")
			T.equal(line.Color, roblox.Color3.fromRGB(255, 255, 255))
			T.equal(line.Thickness, View.Cell.FocusLine)
		end
		T.equal(window.Content.Grid.Chosen:FindFirstChild("Line"), nil)
	end)

	test("controller: when its pet is gone, the selection goes to the chosen pet", function()
		local s, window = start(PHONE, attributes(FEW, 3))
		local service, grid = s.h.services.GuiService, window.Content.Grid
		service.SelectedObject = grid.d1
		s.set("PetInventory", (string.gsub(FEW, "d1:RedFox:0;", "")))
		T.equal(service.SelectedObject, grid.b1)
		s.set("PetInventory", "")
		T.equal(service.SelectedObject:GetAttribute("Kind"), nil)
		T.isTrue(not service.SelectedObject:IsDescendantOf(grid), "no cell is left")
		service.SelectedObject = nil
		s.set("PetInventory", FEW)
		T.equal(service.SelectedObject, nil, "mouse and touch never get a selection")
	end)

	test("a reused cell shows no hover of the pet before", function()
		local s, window = start(PHONE, attributes(inventory(50, 0), 3))
		local grid = window.Content.Grid
		local cell = shownCells(window)[1]
		local uid = cell.Name
		s.h.fire(cell, "SelectionGained")
		for scroll = 0, 900, 60 do
			grid.CanvasPosition = roblox.Vector2.new(0, scroll)
			s.h.fire(grid, "prop:CanvasPosition")
		end
		T.isTrue(cell.Name ~= uid, "the cell shows another pet")
		s.h.finishTweens()
		T.equal(cell.Veil.BackgroundTransparency, 1)
	end)

	test("a full inventory keeps few instances and makes none when a pet is equipped", function()
		local function instances(window: any): number
			return #window.Content.Grid:GetDescendants()
		end
		for _, size in SIZES do
			local pets = inventory(50, 3)
			local s, window = start(size, attributes(pets, 3))
			local grid = window.Content.Grid
			for _ = 1, 2 do
				for scroll = 0, grid.CanvasSize.Y.Offset, 40 do
					grid.CanvasPosition = roblox.Vector2.new(0, scroll)
					s.h.fire(grid, "prop:CanvasPosition")
				end
			end
			local full = instances(window)
			-- 50 cells built at once would need about 1,150.
			T.isTrue(full <= 800, `{size.width}x{size.height}: {full} instances`)
			s.set("PetInventory", (string.gsub(pets, "p1:SnowHare:1", "p1:SnowHare:0")))
			T.equal(instances(window), full, "an unequip makes none")
			s.set("PetInventory", pets)
			T.equal(instances(window), full, "nor does an equip on a cell that had a check mark before")

			local _, more = start(size, attributes(inventory(250, 3), 3))
			local _, some = start(size, attributes(inventory(50, 3), 3))
			T.equal(instances(more), instances(some), "250 pets cost as much as 50")
		end
	end)

	test("every shown text keeps its floor: 14 px, captions in cells 12 px", function()
		for _, size in SIZES do
			for _, slots in { 1, 3 } do
				local s, window = start(size, attributes(inventory(50, 1), slots))
				for _, uid in { "p1", "p2", "p3", "p4", "p5" } do
					local cell = window.Content.Grid:FindFirstChild(uid)
					if cell then
						s.h.fire(cell, "Activated")
					end
					s.h.layout(s.gui("PetsHud"))
					for _, item in window:GetDescendants() do
						if
							item:IsA("TextLabel")
							and item.Name ~= "Glyph"
							and item.Text ~= ""
							and isShown(item, window)
						then
							local inCell = item:IsDescendantOf(window.Content.Grid)
							local floor = if inCell then 12 else 14
							local path = `{size.width}x{size.height} {item:GetFullName()} "{item.Text}"`
							local textSize = textSizeOf(item)
							T.isTrue(textSize >= floor, `{path}: {textSize} px`)
						end
					end
				end
			end
		end
	end)

	test("the Secret rarity shows the crown in place of stars", function()
		-- No egg of today has a Secret pet, so the test makes one of the Snow Hare.
		local catalogue = table.clone(P.Catalogue)
		catalogue.get = function(kind: string): any
			local info = P.Catalogue.get(kind)
			return if info and kind == "SnowHare"
				then { id = kind, name = info.name, egg = 1, rarity = "Secret" }
				else info
		end
		for _, size in SIZES do
			local values = attributes("s1:SnowHare:0;m1:Marmot:0", 3)
			local s = ScreenHarness.start("simulator", size, values, nil, {
				["src/shared/PetCatalogue/init.luau"] = catalogue,
			})
			s.menu.open("Pets")
			s.h.layout(s.gui("PetsHud"))
			local content = (s.gui("PetsHud") :: any).PetsWindow.Content
			local cell, line = content.Grid.s1, content.Detail.Rarity
			T.equal(content.Detail:GetAttribute("Uid"), "s1", "the rarest is chosen")
			T.equal(cell.Crown.Visible, true)
			T.equal(cell.Crown:GetAttribute("Icon"), "Crown")
			T.equal(cell.Stars.Text, "")
			T.isTrue(cell.Crown.AbsoluteSize.X >= 12, `crown {cell.Crown.AbsoluteSize.X} px`)
			T.equal(content.Grid.m1:FindFirstChild("Crown"), nil, "only where it is needed")
			T.equal(line.Crown.Visible, true)
			T.equal(line.Stars.Visible, false)
			T.isTrue(line.Bonus.Position.X.Offset >= line.Crown.AbsoluteSize.X, "the bonus stands after the crown")
			s.h.fire(content.Grid.m1, "Activated")
			T.equal(line.Crown.Visible, false)
			T.equal(line.Stars.Visible, true)
		end
	end)

	test("an equipped pet's bonus keeps 12 px and stays clear of the check mark", function()
		for _, size in SIZES do
			local pets = "p1:SnowHare:1;p2:AlpineChough:1;p3:Marmot:1;p4:RedFox:1;p5:SnowyOwl:1"
			local _, window = start(size, attributes(pets, 5))
			local seen = 0
			for _, cell in shownCells(window) do
				seen += 1
				local bonus = cell.Bonus
				local textSize = textSizeOf(bonus)
				T.isTrue(textSize >= 12, `{size.width}: {bonus.Text} at {textSize} px`)
				local outline = cell.EquippedMark.Position.X.Offset - UiTheme.Stroke.Normal
				T.isTrue(
					bonus.Position.X.Offset + bonus.AbsoluteSize.X + 2 <= outline,
					`{size.width}: gap to the outline`
				)
				T.isTrue(cell.EquippedMark.AbsoluteSize.X + 2 * UiTheme.Stroke.Normal <= 21 * 1.25 + 1)
			end
			T.equal(seen, 5)
		end
	end)

	test("loading, empty and error each show their own text", function()
		local s, window = start(PHONE, { DataLoadStatus = "Loading" })
		local content = window.Content
		T.equal(content:GetAttribute("Mode"), "Loading")
		T.equal(content.Detail.Message.Message.Text, View.Text.Loading)
		T.equal(content.Detail.Equip.Visible, false)
		for _, cell in shownCells(window) do
			T.equal(cell.Interactable, false)
		end
		s.set("DataLoadStatus", "Failed")
		T.equal(content.State.Message.Text, Ui.Text.LoadFailed)
		T.equal(content.Grid.Visible, false)
		for name, value in attributes("", 3) do
			s.set(name, value)
		end
		T.equal(content.State.Message.Text, Ui.Text.PetsEmpty)
		s.set("PetInventory", FEW)
		T.equal(content.State.Visible, false)
		T.equal(content.Detail:GetAttribute("Uid"), "b1")
		T.equal(content.Grid.b1.Interactable, true)
	end)

	test("values never translate, words do", function()
		local _, window = start(PC, attributes(FEW, 3))
		local line = window.Content.Detail.Rarity
		T.equal(line.RarityName.AutoLocalize, true)
		T.equal(line.RarityName.Visible, true)
		for _, name in { "Stars", "Bonus" } do
			T.equal(line:FindFirstChild(name).AutoLocalize, false, name)
		end
		T.equal(window.Content.Grid.b1.PetName.AutoLocalize, true)
		T.equal(window.Content.Detail.SlotsFullHint.AutoLocalize, true)
	end)
end)
