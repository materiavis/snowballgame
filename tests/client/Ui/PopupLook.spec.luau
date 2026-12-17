--!strict
-- Rules of the pop-ups without Roblox (ADR 0020 "Pop-ups"): the look table, contrast on the
-- banners, sizes at the smallest scale, and the queue with its message.

local T = require("../../TestKit")
local ImagesConfig = require("../../../src/shared/Config/Images") :: any
local Finds = require("../../../src/shared/Config/Finds") :: any
local Layout = require("../../../src/client/Ui/Layout")
local PopupLook = require("../../../src/client/Ui/PopupLook")
local PopupQueue = require("../../../src/client/Ui/PopupQueue")
local PopupShape = require("../../../src/client/Ui/PopupShape")
local PopupUi = require("../../../src/shared/Config/PopupUi") :: any
local RarityConfig = require("../../../src/shared/Config/Rarity") :: any
local Tiers = require("../../../src/shared/Rarity/Tiers") :: any
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

local rarity = Tiers.new(RarityConfig)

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

local function entryOf(key: string): any
	return PopupLook.entry(key, Ui.Text[key], false, PopupUi, Finds, rarity.get)
end

return T.suite("Ui pop-up rules (ADR 0020)", function(test)
	test("every kind and key names an icon, colours and texts that exist", function()
		for name, kind in PopupUi.Kinds do
			T.isTrue(ImagesConfig.Icons[kind.Icon], `{name} icon`)
			T.isTrue(Ui.Colours[kind.Text] and Ui.Colours[kind.Stroke], `{name} colours`)
		end
		for key, look in PopupUi.Keys do
			T.isTrue(table.find(Ui.PopupTexts, key), `{key} is a pop-up text`)
			T.isTrue(PopupUi.Kinds[look.Kind], `{key} kind`)
			T.isTrue(look.Icon == nil or ImagesConfig.Icons[look.Icon], `{key} icon`)
		end
		for _, name in PopupUi.SymbolIcons do
			T.isTrue(ImagesConfig.Icons[name], name)
		end
	end)

	test("a key without a look is Info, so a new text never fails", function()
		T.equal(entryOf("PopupTest").kind, "Info")
	end)

	test("every find that has a pop-up gets its rarity and a text without it", function()
		for _, item in Finds.Items do
			if item.PopupKey then
				local entry = entryOf(item.PopupKey)
				T.equal(entry.rarity, item.Rarity)
				T.equal(entry.text, `{item.Name}!`)
				T.equal(PopupLook.isBanner(entry, PopupUi), item.Rarity ~= "Epic", item.Rarity)
			end
		end
	end)

	test("text on a banner has 4.5:1 on every colour of it", function()
		for id, banner in PopupUi.Banners do
			local name = if banner.RarityText then RarityConfig.Tiers[id].Color else Ui.Colours.Text
			for index, stop in banner.Fill do
				for label, text in { name = name, detail = Ui.Colours.Text } do
					local ratio = contrast(text, stop)
					T.isTrue(ratio >= 4.5, string.format("%s %s on colour %d: %.2f", id, label, index, ratio))
				end
			end
		end
	end)

	test("text of every kind has 4.5:1 on the panel, also with snow behind it", function()
		local see = Ui.PanelTransparency
		for name, kind in PopupUi.Kinds do
			for _, shade in { 1, 0.88 } do -- the panel's gradient, light to dark
				local behind = {}
				for index, value in Ui.Colours.Surface do
					behind[index] = value * shade * (1 - see) + 255 * see
				end
				local ratio = contrast(Ui.Colours[kind.Text], behind)
				T.isTrue(ratio >= 4.5, string.format("%s: %.2f", name, ratio))
			end
		end
	end)

	test("the second colour and every rarity on the dark panel have 4.5:1", function()
		local see = Ui.PanelTransparency
		local behind = {}
		for index, value in Ui.Colours.Surface do
			behind[index] = value * (1 - see) + 255 * see
		end
		for label, text in { second = Ui.Colours.SnowCoins, Epic = RarityConfig.Tiers.Epic.Color } do
			T.isTrue(contrast(text, behind) >= 4.5, label)
		end
	end)

	test("sizes at the smallest scale, and motion times", function()
		local shape = PopupUi.Shape
		T.isTrue(Layout.px(Ui.TextSize.Popup, Ui.MinScale) >= 18, "amounts")
		T.isTrue(Layout.px(shape.DetailSize, Ui.MinScale) >= 14, "detail")
		T.equal(shape.MinHeight, Ui.Popup.LineHeight, "the layout knows the height of one line")
		local two = math.ceil(shape.HeadSize * PopupUi.LineHeight) + math.ceil(shape.DetailSize * PopupUi.LineHeight)
		T.isTrue(shape.RarityHeight >= two + 2 * shape.PaddingY, "a rarity and its text fit")
		T.isTrue(Ui.Popup.Height >= shape.RarityHeight)
		T.isTrue(shape.MinHeight >= Ui.TextSize.Popup * PopupUi.LineHeight + 2 * shape.PaddingY, "one line fits")
		for _, key in { "In", "Out" } do
			T.isTrue(PopupUi.Motion[key] >= 0.15 and PopupUi.Motion[key] <= 0.25, key)
		end
		T.equal(Ui.Popup.DurationSeconds, 1.5)
		T.equal(Ui.Popup.MaxQueued, 3)
		T.isTrue(PopupUi.BannerSeconds <= 2.5, "UI standard: at most 2.5 s")
		T.isTrue(UiTheme.Scroll.Gap > 0, "gap before the scrollbar")
	end)

	test("the panel never gets larger than its space", function()
		local limit = { width = 180, height = 50 }
		local line = PopupShape.line(limit, { width = 900, height = 90 }, PopupUi.Shape, 1)
		T.isTrue(line.panel.width <= 180 and line.panel.height <= 50)
		local head = PopupShape.rarity(
			limit,
			{ width = 90, height = 0 },
			60,
			{ width = 300, height = 0 },
			nil,
			1.21,
			PopupUi.Shape,
			1
		)
		T.isTrue(head.panel.width <= 180 and head.panel.height <= 50)
	end)

	test("a pop-up has its own time when it gives one", function()
		local queue = PopupQueue.new(1, 3)
		queue.push("long", 0, { seconds = 4 })
		queue.push("next", 0)
		T.equal(queue.current(3.9), "long")
		T.equal(queue.current(4), "next")
		T.equal(queue.current(5), nil)
	end)

	test("a timed message at the front is never the one dropped", function()
		local queue = PopupQueue.new(1, 3)
		for _, name in { "shown", "a", "b", "c" } do
			queue.push(name, 0, { keep = true })
		end
		queue.push("failed", 0, { keep = true, first = true })
		T.equal(queue.waiting(), 3)
		T.equal(queue.current(1), "failed")
	end)

	test("the chest's two currencies have a line and a colour each", function()
		local entry = PopupLook.entry("GroupChestOpened", "+1K Coins  +25 Snow Coins", true, PopupUi, Finds, rarity.get)
		T.equal(entry.text, "+1K Coins\n+25 Snow Coins")
		T.equal(
			PopupLook.rich(entry.text :: string, Ui.Colours[entry.secondColour :: string]),
			'+1K Coins\n<font color="#9BE1FF">+25 Snow Coins</font>'
		)
		T.isTrue(string.find(Ui.Text.GroupChestOpened, "  ", 1, true), "the separator is in the text")
		T.equal(PopupLook.rich("one line", { 0, 0, 0 }), "one line")
	end)

	test("two lines: an icon in front of each, inside the panel", function()
		local limit = { width = 400, height = 61 }
		local shape = PopupShape.line(limit, { width = 150, height = 46 }, PopupUi.Shape, 0.85, true)
		local second = shape.second :: PopupShape.Rect
		T.near(shape.icon.y + shape.icon.height / 2, shape.panel.height / 2 - 11.5, 0.5)
		T.near(second.y + second.height / 2, shape.panel.height / 2 + 11.5, 0.5)
		T.isTrue(shape.icon.y + shape.icon.height <= second.y, "they do not touch")
		T.isTrue(second.y + second.height <= shape.panel.height and shape.icon.y >= 0, "inside")
		T.isTrue(second.x + second.width <= shape.text.x, "left of the text")
		T.equal(PopupShape.line(limit, { width = 150, height = 23 }, PopupUi.Shape, 0.85).second, nil)
	end)

	test("failures have one colour in pop-ups and windows", function()
		T.equal(PopupUi.Kinds.Failed.Text, "Warning")
		T.equal(PopupUi.Kinds.Failed.Stroke, "Warning")
	end)

	test("the Legendary banner is shaded from the brand red down", function()
		local banner = PopupUi.Banners.Legendary
		T.equal(banner.Rotation, 90)
		for index = 1, 3 do
			T.equal(banner.Fill[1][index], Ui.Colours.Brand[index])
		end
		T.isTrue(luminance(banner.Fill[2]) < luminance(banner.Fill[1]))
	end)

	test("a full queue drops the oldest, but a kept one last", function()
		local queue = PopupQueue.new(1, 2)
		queue.push("shown", 0)
		queue.push("banner", 0, { keep = true })
		queue.push("b", 0)
		queue.push("c", 0)
		T.equal(queue.waiting(), 2)
		T.equal(queue.current(1), "banner")
		T.equal(queue.current(2), "c")
		local full = PopupQueue.new(1, 1)
		full.push("shown", 0)
		full.push("one", 0, { keep = true })
		full.push("two", 0, { keep = true })
		T.equal(full.waiting(), 1, "never more than allowed")
	end)

	test("a message shows whenever no timed one does, and remove takes any entry away", function()
		local queue = PopupQueue.new(1, 3)
		queue.setMessage("message")
		T.equal(queue.current(50), "message")
		T.equal(queue.endsAt(), nil)
		queue.push("timed", 50)
		queue.push("waiting", 50)
		queue.push("first", 50, { first = true })
		T.equal(queue.current(50), "timed")
		queue.remove("timed", 50.5)
		T.equal(queue.current(50.5), "first")
		queue.remove("waiting", 50.5)
		T.equal(queue.current(51.5), "message")
		queue.setMessage(nil)
		T.equal(queue.current(51.5), nil)
	end)
end)
