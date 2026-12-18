--!strict
-- Sizes of the zone windows and the barrier sign (#198, ADR 0022) over real phone sizes, measured
-- with the fonts' widths on the text size that is really drawn.

local T = require("../../../TestKit")
local ZoneSetup = require("./ZoneSetup")
local TextMetrics = require("../../../client/Ui/TextMetrics")
local RobloxHarness = require("../../../client/Ui/RobloxHarness")
local roblox = require("@lune/roblox") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../../src/shared/Config/UiTheme") :: any
local ZoneUi = require("../../../../src/shared/Config/ZoneUi") :: any
local ZonesConfig = require("../../../../src/shared/Config/Zones") :: any

local TEXT, CAPTION, VALUE = 14, 12, 18 -- UI standard, pixels
local ZoneLayout = require("../../../../src/places/simulator/client/ZoneController/ZoneLayout")

local ALL_ZONES = "1,2,3,4,5,6,7,8,9,10"
local LONGEST_NAME = 7 -- Avalanche Slope
local DESKTOP = { width = 1920, height = 1080, touch = false }

local function name(s: any): string
	return `{s.width}x{s.height}`
end

local function atLeast(label: any, floor: number, where: string)
	local size = ZoneSetup.textSize(label)
	T.isTrue(size >= floor, `{where} {label.Name} "{label.Text}": {size} px`)
	T.isTrue(ZoneSetup.textSize(label, ZoneSetup.longer(label.Text)) >= 8, `{where} {label.Name} longer`)
end

local function inside(s: any, item: any, box: any, where: string)
	local x, y, w, h = s.h.rect(item)
	local bx, by, bw, bh = s.h.rect(box)
	T.isTrue(
		x >= bx - 0.01 and y >= by - 0.01 and x + w <= bx + bw + 0.01 and y + h <= by + bh + 0.01,
		`{where} {item.Name}: {x},{y} {w}x{h} in {bx},{by} {bw}x{bh}`
	)
end

local function sizes(): { any }
	local list = ZoneSetup.phones()
	for _, size in { { 1920, 1080 }, { 1280, 600 }, { 1366, 768 }, { 800, 600 }, { 2560, 1440 } } do
		table.insert(list, { width = size[1], height = size[2], touch = false } :: any)
	end
	return list
end

-- One start, then a resize per screen: the harness is slow to build.
local function sweep(
	window: string,
	attributes: any,
	open: (s: any) -> (),
	run: (s: any, size: any, where: string) -> ()
)
	local touch = ZoneSetup.start({ width = 844, height = 390, touch = true }, attributes)
	local mouse = ZoneSetup.start(DESKTOP, attributes)
	open(touch)
	open(mouse)
	for _, size in sizes() do
		local s = if size.touch then touch else mouse
		s.resize(size.width, size.height, s[window])
		run(s, size, name(size))
	end
end

return T.suite("Zone window sizes (#198)", function(test)
	for _, case in { "ready", "no answer", "loading", "load failed" } do
		test(`unlock: texts, buttons and bottom padding, {case}`, function()
			sweep("unlock", { ZonesUnlocked = "1,2,3,4,5,6", Coins = 1e24, BallZone = 6 }, function(s)
				s.openUnlock(LONGEST_NAME, 222.2e15)
				if case == "no answer" then
					s.press(s.unlock.Content.Yes)
					s.wait(UiTheme.Request.TimeoutSeconds)
				elseif case == "loading" then
					s.set("DataLoadStatus", "Loading")
				elseif case == "load failed" then
					s.set("DataLoadStatus", "Failed")
				end
			end, function(s, size, where)
				local content = s.unlock.Content
				T.equal(content.MessageLine.Visible, case ~= "ready", where)
				for _, label in { content.Question, content.ZoneName, content.MessageLine.Message } do
					if label.Visible and label.Parent.Visible then
						atLeast(label, TEXT, where)
					end
				end
				atLeast(content.Price.Value, VALUE, where)
				atLeast(content.Yes.Label, TEXT, where)
				atLeast(content.No.Label, TEXT, where)
				local _, by, _, bh = s.h.rect(content)
				local _, py, _, ph = s.h.rect(content.Price)
				for _, item in { content.Badge, content.Price, content.No, content.Yes } do
					inside(s, item, content, where)
				end
				if content.MessageLine.Visible then
					local label = content.MessageLine.Message
					local cx, _, cw = s.h.rect(content)
					local x = s.h.rect(content.MessageLine)
					local textX = s.h.rect(label)
					T.isTrue(x >= cx and textX + label.TextBounds.X <= cx + cw, `{where}: the message ends inside`)
					if content.Badge.Visible then
						local bx, _, bw = s.h.rect(content.Badge)
						T.isTrue(
							x >= bx + bw or not content.Price.Visible,
							`{where}: the message is clear of the badge`
						)
					end
				end
				for _, item in { content.No, content.Yes } do
					local _, y, w, h = s.h.rect(item)
					T.isTrue(w >= Ui.MinTouchTarget and h >= Ui.MinTouchTarget, `{where} {item.Name} {w}x{h}`)
					T.near(y + h, by + bh, 1.01, `{where}: the buttons end at the padding`)
					T.isTrue(py + ph <= y, `{where}: the price ends above the buttons`)
				end
				if size.touch then
					local _, _, w, h = s.h.rect(s.unlock)
					T.isTrue(w <= size.width * 2 / 3 and h <= size.height * 2 / 3, `{where} window {w}x{h}`)
				end
			end)
		end)
	end

	test('unlock: it stays clear which zone it is about while "No answer" shows', function()
		for _, size in { { 667, 317 }, { 740, 302 }, { 667, 600 }, { 844, 390 } } do
			local s = ZoneSetup.start({ width = size[1], height = size[2], touch = true })
			s.openUnlock(4, 3600)
			s.press(s.unlock.Content.Yes)
			s.wait(UiTheme.Request.TimeoutSeconds)
			T.equal(s.unlock.Content.MessageLine.Visible, true)
			T.equal(s.unlock.Content.Question.Visible, true, `{size[1]}x{size[2]}`)
		end
	end)

	test('teleport: on a PC the number badge stays beside "No answer"', function()
		local s = ZoneSetup.start(DESKTOP, { ZonesUnlocked = ALL_ZONES })
		s.openTeleport()
		local row = s.teleport.Content.Rows.Zone6
		local before = row.ZoneName.Position.X.Offset
		s.press(row)
		s.wait(UiTheme.Request.TimeoutSeconds)
		T.equal(row.MessageLine.Visible, true)
		T.equal(row.Badge.Visible, true)
		T.equal(row.ZoneName.Position.X.Offset, before, "the name does not jump")
		T.equal(ZoneUi.MessageSign, UiTheme.Message.Icon + UiTheme.Message.Gap)
	end)

	test("unlock: on a smaller phone the buttons still end inside the window", function()
		local s = ZoneSetup.start({ width = 568, height = 262, touch = true })
		s.openUnlock(4, 3600)
		local content = s.unlock.Content
		inside(s, content.Yes, content, "568x262")
		inside(s, content.No, content, "568x262")
		inside(s, content.Price, content, "568x262")
	end)

	test("teleport: every text in every row, also with a message", function()
		sweep("teleport", { ZonesUnlocked = ALL_ZONES, BallZone = LONGEST_NAME }, function(s)
			s.openTeleport()
			s.press(s.teleport.Content.Rows.Zone6)
			s.wait(UiTheme.Request.TimeoutSeconds)
		end, function(s, _, where)
			local rows = s.teleport.Content.Rows
			T.equal(rows.Zone6.MessageLine.Visible, true)
			atLeast(rows.Zone6.MessageLine.Message, TEXT, where)
			for zone = 1, 10 do
				local row = rows[`Zone{zone}`]
				atLeast(row.ZoneName, TEXT, where)
				atLeast(row.Badge.Number, TEXT, where)
				local _, _, w, h = s.h.rect(row)
				T.isTrue(w >= Ui.MinTouchTarget and h >= Ui.MinTouchTarget, `{where} row {w}x{h}`)
				for _, item in { row.Badge, row.ZoneName, row.Here, row.MessageLine, row.Pin } do
					inside(s, item, row, where)
				end
			end
			atLeast(rows.Zone7.Here.Text, CAPTION, where)
		end)
	end)

	-- On the pure layout: ten opening places on every screen.
	test("teleport: a list that goes on shows a cut row, at the top and where it opens", function()
		local h = RobloxHarness.new()
		local Layout = h.load("Client/Ui/Layout")
		local ScrollArea = h.load("Client/Ui/Components").ScrollArea
		local seen = UiTheme.Stroke.Strong + 6 -- more than its edge
		local scrolls = 0
		for _, size in sizes() do
			local frame = Layout.window(size, Ui)
			local edge = ZoneUi.TeleportWindow.Edge
			local height = frame.rect.height - frame.titleHeight - 2 * frame.padding + 2 * edge
			for count = 2, 10 do
				local placed = ZoneLayout.teleport(
					count,
					frame.rect.width - 2 * frame.padding + 2 * edge,
					height,
					Layout.button(size, Ui),
					Layout.scale(size, Ui),
					ZoneUi.TeleportWindow,
					ScrollArea.contentWidth
				)
				if placed.canvas <= height then
					continue
				end
				scrolls += 1
				for index = 0, count do
					local top = if index == 0 then 0 else ZoneLayout.scrollTo(placed, index, height)
					local cut, missing = 0, 0
					for _, row in placed.rows do
						local y = row.y - top
						if y < height and y + row.height > height then
							cut, missing = height - y, y + row.height - height
						end
					end
					T.isTrue(
						top >= placed.canvas - height or (cut >= seen and missing >= seen),
						`{name(size)}, {count} zones, opened at {index}: {cut} px of the next row`
					)
				end
			end
		end
		T.isTrue(scrolls > 100, "the sweep covers lists that scroll")
	end)

	test("states: loading, failed and empty are readable", function()
		sweep("teleport", { DataLoadStatus = "Loading" }, function(s)
			s.openTeleport()
		end, function(s, _, where)
			local state = s.teleport.Content.ListState
			for _, text in { Ui.Text.StillLoading, Ui.Text.LoadFailed, ZoneUi.Text.NoZones } do
				state.Message.Text = text
				atLeast(state.Message, TEXT, where)
			end
		end)
	end)

	-- A sign on a screen of `height` pixels, `distance` studs away. The view is as high as the whole
	-- screen here, also under the top bar, so the heights are the full ones. 70 degrees is Roblox's
	-- field of view; the camera never changes it.
	local config = ZoneUi.Label
	local function studPixels(height: number, distance: number): number
		local held = math.clamp(distance, config.DistanceLowerLimit, ZoneLayout.signLimit(height, 70, config))
		return height / (2 * held * math.tan(math.rad(35)))
	end
	local function signOn(): (any, any, any, (stud: number) -> ())
		local h = RobloxHarness.new()
		local sign = h.load("Client/PlaceControllers/ZoneController/BarrierSign").new(roblox.Vector3.new(0, 0, 0))
		local root = roblox.Instance.new("Frame")
		root.AbsoluteSize = roblox.Vector2.zero
		root.Parent = h.screen(1920, 1080)
		for _, child in sign.gui:GetChildren() do
			child.Parent = root
		end
		return h,
			sign,
			root,
			function(stud: number)
				root.Size = roblox.UDim2.fromOffset(config.WidthStuds * stud, config.HeightStuds * stud)
				h.layout(root.Parent)
				for _, label in { root.Zone, root.Price, root.Soon } do
					local size, width, drawn = TextMetrics.fit(
						label.Font.Name,
						label.Text,
						100,
						label.Size.X.Scale * config.WidthStuds * stud,
						label.Size.Y.Scale * config.HeightStuds * stud
					)
					label.TextBounds = roblox.Vector2.new(width, drawn)
					label:SetAttribute("Drawn", size)
					h.fire(label, "prop:TextBounds")
				end
				h.layout(root.Parent)
			end
	end

	test("barrier sign: text sizes at any distance, width follows the text", function()
		for _, case in { { "Locked", "3.6K" }, { "Affordable", "999.9Qa" }, { "ComingSoon", "3.6K" } } do
			local h, sign, root, measure = signOn()
			sign.set(case[1], 10, case[2])
			for _, height in { 360, 375, 390, 412, 430, 768, 1080, 1440 } do
				for _, distance in { 10, 25, 30, 33, 60, 116, 200 } do
					measure(studPixels(height, distance))
					local where = `{height} px, {distance} studs, {case[1]}`
					T.isTrue(root.Zone:GetAttribute("Drawn") >= TEXT, `{where} zone {root.Zone:GetAttribute("Drawn")}`)
					local second = if case[1] == "ComingSoon" then root.Soon else root.Price
					local floor = if case[1] == "ComingSoon" then TEXT else VALUE
					T.isTrue(second:GetAttribute("Drawn") >= floor, `{where} {second:GetAttribute("Drawn")}`)
					T.equal(second.Visible, true)
					local x, _, w = h.rect(root.Face)
					local tx = h.rect(second)
					T.isTrue(tx + second.TextBounds.X <= x + w, `{where}: the text ends on the sign`)
				end
			end
		end
	end)

	test("barrier sign: it never gets narrower and wider again while the player walks", function()
		for _, height in { 360, 390, 1080 } do
			local _, sign, root, measure = signOn()
			sign.set("Locked", 4, "3.6K")
			local last = 0
			for _ = 1, 2 do
				-- To the far end: from 99 studs on no screen draws the sign any smaller (signLimit).
				for step = 0, 296 do
					local distance = 25 + step / 4
					measure(studPixels(height, distance))
					local width = root.Outline.Size.X.Scale
					T.isTrue(width >= last, `{height} px, {distance} studs: {last} to {width}`)
					last = width
				end
			end
		end
	end)

	test("barrier sign: far away it is no larger than its text needs, on any screen", function()
		for _, height in { 360, 390, 1080, 1440 } do
			T.near(studPixels(height, 200), config.StudPixels, 0.01, `{height} px`)
		end
		T.near(ZoneLayout.signLimit(1080, 70, config), 98.9, 0.1)
		T.equal(ZoneLayout.signLimit(100, 70, config), config.DistanceLowerLimit, "never below the lower limit")
	end)

	test("barrier sign: its place and offset are the ones of before", function()
		local h = RobloxHarness.new()
		local offset = roblox.Vector3.new(0, 13, 0)
		local sign = h.load("Client/PlaceControllers/ZoneController/BarrierSign").new(offset)
		T.equal(sign.gui.Name, "BarrierLabel")
		T.equal(sign.gui.StudsOffset, offset)
		T.equal(sign.gui.SizeOffset, roblox.Vector2.new(0, 0))
		T.equal(sign.gui.MaxDistance, 200)
		sign.set(nil, 2, "320")
		T.equal(sign.gui.Enabled, false)
		sign.set("Affordable", 2, "320")
		T.equal(sign.gui.Enabled, true)
		T.equal(sign.gui.LockSlot.Icon:GetAttribute("Icon"), "Unlock")
		T.equal(sign.gui.Zone.AutoLocalize, false)
		T.equal(sign.gui.Soon.AutoLocalize, true)
		sign.set("Locked", 2, "320")
		T.equal(sign.gui.LockSlot.Icon:GetAttribute("Icon"), "Lock")
		T.isTrue(#ZonesConfig.Names >= 10)
	end)
end)
