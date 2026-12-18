--!strict
-- Pop-ups in the real HUD (ADR 0020 "Pop-ups"): look per kind, size from the text, place beside a
-- window, the message that stays, and that motion and timers end. Headless, see RobloxHarness.

local T = require("../../TestKit")
local RobloxHarness = require("./RobloxHarness")
local ScreenHarness = require("./ScreenHarness")
local Layout = require("../../../src/client/Ui/Layout")
local TextMetrics = require("./TextMetrics")
local PopupUi = require("../../../src/shared/Config/PopupUi") :: any
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

type Size = { width: number, height: number, touch: boolean }

local PHONE: Size = { width = 844, height = 390, touch = true }
-- Four text buttons leave this phone too little in the middle (ADR 0020, consequences).
local SMALLEST: Size = { width = 568, height = 262, touch = true }
local SIZES: { Size } = {
	{ width = 667, height = 317, touch = true },
	{ width = 740, height = 360, touch = true },
	{ width = 844, height = 332, touch = true },
	PHONE,
	{ width = 932, height = 430, touch = true },
	{ width = 1180, height = 820, touch = true },
	{ width = 800, height = 600, touch = false },
	{ width = 1280, height = 570, touch = false },
	{ width = 1280, height = 720, touch = false },
	{ width = 1920, height = 1080, touch = false },
}
local LOADED = { DataLoadStatus = "Loaded", Coins = 120, ZonesUnlocked = "1,2,3", PetInventory = "" }

-- The longest sentences the game has for a pop-up (mockups of the travel message).
local LONG = "Progress not loaded. Back to the Lobby…"

local function longer(text: string): string
	return `{text} {string.sub(string.rep("longer ", 9), 1, math.ceil(utf8.len(text) :: number * 0.4) - 1)}`
end

local function start(size: Size?): (any, any, any)
	local screens = ScreenHarness.start("simulator", size or PHONE, LOADED)
	return screens, screens.h.load("Client/Controllers/PopupController"), screens.gui("SimulatorHud")
end

local function settle(screens: any, gui: any)
	screens.h.layout(gui)
	screens.h.finishTweens()
end

local function overlaps(a: { number }, b: { number }): boolean
	return a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4]
end

return T.suite("Ui pop-ups (ADR 0020)", function(test)
	test("a pop-up comes in, stays its time and goes", function()
		local screens, popups, gui = start()
		local root = gui.Popup
		T.equal(root.Visible, false)
		T.isTrue(popups.show("BarrierNeedMore", { 1200 }))
		T.equal(root.Visible, true)
		T.equal(root.Body.Text.Text, "Need 1.2K more")
		T.equal(root.Body.Text.AutoLocalize, false, "a value is not translated")
		T.equal(root.Body.Text.TextTransparency, 1, "fades in")
		screens.h.finishTweens()
		T.equal(root.Body.Text.TextTransparency, 0)
		T.near(root.Body.Panel.BackgroundTransparency, Ui.PanelTransparency, 1e-6)
		screens.h.advance(Ui.Popup.DurationSeconds - 0.01)
		T.equal(#screens.h.tweens(), 0, "nothing moves while it stands")
		screens.h.advance(0.02)
		T.equal(root.Visible, true, "still fading out")
		screens.h.finishTweens()
		T.equal(root.Visible, false)
		T.equal(#screens.h.tweens(), 0)
	end)

	test("the end of an exit never hides the next pop-up", function()
		local screens, popups, gui = start()
		popups.show("PetInventoryFull")
		screens.h.finishTweens()
		screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
		popups.show("ZoneUnlocked", { 3 })
		screens.h.finishTweens()
		T.equal(gui.Popup.Visible, true)
		T.equal(gui.Popup.Body.Text.Text, "Zone 3 unlocked!")
		T.equal(gui.Popup.Body.Text.TextTransparency, 0)
	end)

	test("every kind has an icon; a fixed text translates", function()
		local screens, popups, gui = start()
		for _, key in { "PetHatched", "ZoneTeleportFailed", "GroupChestNoGroup", "PopupTest" } do
			popups.show(key)
			settle(screens, gui)
			local root = gui.Popup
			T.equal(root.Body.IconSlot.Visible, true, key)
			T.equal(root.Body.Text.Text, Ui.Text[key])
			T.equal(root.Body.Text.AutoLocalize, true, key)
			T.equal(root.AutoLocalize, true, "the parent does not stop it")
			screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
		end
	end)

	test("finds show their rarity as its own line, the Secret one with the crown icon", function()
		local screens, popups, gui = start()
		local body = gui.Popup.Body
		popups.show("FindGoldenCowbell")
		settle(screens, gui)
		T.equal(gui.Popup:GetAttribute("Kind"), "Legendary")
		T.equal(body.Symbol.Text, "★★★★★")
		T.equal(body.Rarity.Text, "Legendary")
		T.equal(body.Text.Text, "Golden Cowbell!")
		T.equal(body.IconSlot.Visible, false)
		T.equal(body.Panel.BackgroundTransparency, 0, "a banner is solid")
		screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
		T.equal(body.Rarity.Text, "Legendary", "a banner stays longer")
		popups.show("FindYetiFootprint")
		screens.h.advance(PopupUi.BannerSeconds)
		settle(screens, gui)
		T.equal(body.Rarity.Text, "Secret")
		T.equal(body.Text.Text, "Yeti Footprint!")
		T.equal(body.IconSlot.Visible, true)
		T.equal(body.IconSlot.Icon:GetAttribute("Icon"), "Crown")
		T.equal(body.Symbol.Visible, false, "no crown as text")
	end)

	test("a find reads at 14 px in every size, with even space above and below, also by a window", function()
		for _, size in SIZES do
			RobloxHarness.release()
			for _, open in { false, true } do
				for _, key in { "FindRockCrystal", "FindGoldenCowbell", "FindYetiFootprint" } do
					local screens, popups, gui = start(size)
					if open then
						screens.menu.open("Pets")
					end
					popups.show(key)
					settle(screens, gui)
					local scale = Layout.scale(size, Ui)
					local label = `{key} {size.width}x{size.height} window={open}`
					local body = gui.Popup.Body
					for _, item in { body.Symbol, body.Rarity, body.Text } do
						if item.Visible then
							local _, _, width, height = screens.h.rect(item)
							local maximum = item:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
							local fitted = TextMetrics.fit(item.Font.Name, item.Text, maximum, width, height)
							T.isTrue(fitted >= 14, `{label} {item.Name}: {fitted} px`)
						end
					end
					local _, py, _, ph = screens.h.rect(gui.Popup)
					local _, ty = screens.h.rect(body.Text)
					local _, hy = screens.h.rect(body.Rarity)
					local pad = Layout.px(PopupUi.Shape.PaddingY, scale)
					T.equal(body.Text.TextYAlignment.Name, "Top", "the line stands where it was measured")
					local below = py + ph - (ty + body.Text.TextBounds.Y)
					T.isTrue(below >= pad, `{label}: {below} px below the text`)
					T.isTrue(math.abs(below - (hy - py)) <= 2, `{label}: {hy - py} above, {below} below`)
					T.isTrue(ty >= hy + body.Rarity.TextBounds.Y, `{label}: lines apart`)
				end
			end
		end
	end)

	test("the shadow starts at the panel's top edge, so it never shows through", function()
		local screens, popups, gui = start()
		popups.show("PetInventoryFull")
		settle(screens, gui)
		local x, y, w, h = screens.h.rect(gui.Popup.Body.Shadow)
		local px, py, pw, ph = screens.h.rect(gui.Popup.Body.Panel)
		T.equal(x, px)
		T.equal(y, py)
		T.equal(w, pw)
		T.isTrue(h > ph)
	end)

	test("both chest currencies show, the second in its own colour", function()
		local screens, popups, gui = start()
		popups.show("GroupChestOpened", { 999900, 25 })
		settle(screens, gui)
		T.equal(gui.Popup.Body.Text.RichText, true)
		T.isTrue(string.find(gui.Popup.Body.Text.Text, "+999.9K Coins\n<font", 1, true) ~= nil)
		screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
		popups.show("PetInventoryFull")
		T.equal(gui.Popup.Body.Text.RichText, false)
	end)

	test("a muted text stays away, showing or waiting, and comes back by itself", function()
		local screens, popups, gui = start()
		popups.show("PetHatched")
		popups.show("PetInventoryFull")
		popups.show("PetHatched")
		popups.mute("PetHatched", 2)
		T.equal(gui.Popup.Body.Text.Text, Ui.Text.PetInventoryFull)
		T.equal(popups.show("PetHatched"), false)
		screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
		screens.h.finishTweens()
		T.equal(gui.Popup.Visible, false)
		screens.h.advance(1)
		T.equal(popups.show("PetHatched"), true)
	end)

	test("an unknown kind leaves the message before it with its owner", function()
		local screens, popups, gui = start()
		local message = popups.message({ kind = "Waiting", text = "A" })
		T.throws(function()
			popups.message({ kind = "Nope", text = "B" })
		end, "unknown kind")
		message.close()
		screens.h.finishTweens()
		T.equal(gui.Popup.Visible, false)
	end)

	test("a banner works without a second line, and only for Legendary and Secret", function()
		local screens, popups, gui = start()
		popups.banner("Legendary")
		settle(screens, gui)
		T.equal(gui.Popup.Body.Text.Visible, false)
		local _, _, _, height = screens.h.rect(gui.Popup)
		T.equal(height, Layout.px(PopupUi.Shape.BannerMinHeight, Layout.scale(PHONE, Ui)))
		T.throws(function()
			popups.banner("Epic")
		end, "no banner")
	end)

	test("the pop-up follows its text: one line, two lines, 40 % longer", function()
		local screens, popups, gui = start()
		local message = popups.message({ kind = "Success", text = "New Pet!" })
		settle(screens, gui)
		local _, _, shortWidth, shortHeight = screens.h.rect(gui.Popup)
		T.equal(shortHeight, Layout.px(PopupUi.Shape.MinHeight, Layout.scale(PHONE, Ui)), "one line")
		message.set({ kind = "Failed", text = LONG })
		settle(screens, gui)
		local _, _, longWidth, longHeight = screens.h.rect(gui.Popup)
		T.isTrue(longWidth > shortWidth, "wider")
		T.equal(longHeight, shortHeight, "this phone has room for the sentence on one line")
		message.set({ kind = "Failed", text = `{longer(LONG)} {LONG}` })
		settle(screens, gui)
		local _, _, _, twoLines = screens.h.rect(gui.Popup)
		T.isTrue(twoLines > longHeight, "two lines are higher")
	end)

	test("long texts keep 14 px in English and stay inside at 40 % more, with and without a window", function()
		for _, size in SIZES do
			RobloxHarness.release()
			local screens, popups, gui = start(size)
			local scale = Layout.scale(size, Ui)
			for _, open in { false, true } do
				if open then
					screens.menu.open("Pets")
				end
				for _, case in { { "Need 999.9K more", 18 }, { LONG, 14 }, { longer(LONG), 8 } } :: { any } do
					local message = popups.message({ kind = "Failed", text = case[1] })
					settle(screens, gui)
					local text = gui.Popup.Body.Text
					local _, _, width, height = screens.h.rect(text)
					local maximum = Layout.px(Ui.TextSize.Popup, scale)
					local fitted = TextMetrics.fit(text.Font.Name, case[1], maximum, width, height)
					local label = `{size.width}x{size.height} window={open} "{case[1]}": {fitted} px`
					T.isTrue(fitted >= case[2], label)
					local px, py, pw, ph = screens.h.rect(gui.Popup)
					T.isTrue(text.TextBounds.X <= pw and text.TextBounds.Y <= ph, `{label} leaves the panel`)
					T.isTrue(px >= 0 and py >= 0 and px + pw <= size.width and py + ph <= size.height, label)
					message.close()
				end
			end
		end
	end)

	test("an open window is never covered; closing it brings the pop-up back to the middle", function()
		local sizes = table.clone(SIZES)
		table.insert(sizes, SMALLEST)
		for _, size in sizes do
			RobloxHarness.release()
			local screens, popups, gui = start(size)
			popups.message({ kind = "Waiting", text = "Teleport failed. Trying again…" })
			settle(screens, gui)
			local x, _, w = screens.h.rect(gui.Popup)
			local label = `{size.width}x{size.height}`
			T.near(x + w / 2, size.width / 2, 1, `{label} centred`)
			screens.menu.open("Pets")
			settle(screens, gui)
			local popup = { screens.h.rect(gui.Popup) }
			local window = { screens.h.rect(screens.gui("PetsHud").PetsWindow) }
			T.isTrue(not overlaps(popup, window), `{label} covers the window`)
			if size.touch then
				local free = window[1] - (popup[1] + popup[3]) - UiTheme.Stroke.Strong
				T.isTrue(free >= 6, `{label}: {free} px free before the window`)
			end
			for _, item in gui:GetChildren() do
				if item:IsA("GuiObject") and item.Visible and item.Name ~= "Popup" then
					T.isTrue(not overlaps(popup, { screens.h.rect(item) }), `{label} covers {item.Name}`)
				end
			end
			screens.menu.close("Pets")
			settle(screens, gui)
			T.equal((screens.h.rect(gui.Popup)), x, `{label} is back`)
		end
	end)

	test("a message stays, lets timed pop-ups through and comes back", function()
		local screens, popups, gui = start()
		local text = gui.Popup.Body.Text
		local message = popups.message({ kind = "Waiting", text = "A" })
		screens.h.finishTweens()
		screens.h.advance(60)
		T.equal(text.Text, "A")
		T.equal(#screens.h.tweens(), 1, "only the turning icon")
		popups.show("PetInventoryFull")
		T.equal(text.Text, Ui.Text.PetInventoryFull)
		screens.h.finishTweens()
		T.equal(#screens.h.tweens(), 0, "the icon stopped")
		screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
		T.equal(text.Text, "A")
		T.isTrue(message.set({ kind = "Failed", text = "B", seconds = 4 }))
		screens.h.finishTweens()
		T.equal(text.Text, "B")
		T.equal(#screens.h.tweens(), 0, "no icon turns")
		screens.h.advance(4.01)
		screens.h.finishTweens()
		T.equal(gui.Popup.Visible, false)
	end)

	test("a new message replaces the old one, whose owner can no longer change it", function()
		local screens, popups, gui = start()
		local old = popups.message({ kind = "Waiting", text = "old" })
		local new = popups.message({ kind = "Failed", text = "new" })
		T.equal(old.set({ kind = "Failed", text = "late" }), false)
		old.close()
		T.equal(gui.Popup.Body.Text.Text, "new")
		new.close()
		screens.h.finishTweens()
		T.equal(gui.Popup.Visible, false)
	end)

	test("an extra part moves the pop-up out of the way", function()
		local screens, popups, gui = start(SIZES[9])
		popups.message({ kind = "Info", text = LONG })
		settle(screens, gui)
		local x, y, w, h = screens.h.rect(gui.Popup)
		local card = { x = 900, y = y, width = 400, height = h }
		popups.avoid("EggCard", card)
		settle(screens, gui)
		T.isTrue(
			not overlaps({ screens.h.rect(gui.Popup) }, { card.x, card.y, card.width, card.height }),
			"clear of the card"
		)
		popups.avoid("EggCard", nil)
		settle(screens, gui)
		T.equal((screens.h.rect(gui.Popup)), x)
		T.isTrue(w > 0)
	end)

	test("without a HUD timed pop-ups are dropped and a message still shows", function()
		local h = RobloxHarness.new()
		local roblox = require("@lune/roblox") :: any
		local player = roblox.Instance.new("Folder")
		local playerGui = roblox.Instance.new("Folder")
		playerGui.Name = "PlayerGui"
		playerGui.Parent = player
		h.services.Players = { LocalPlayer = player }
		h.services.GuiService = {}
		h.services.ContextActionService = {}
		h.stubs["src/shared/Net/init.luau"] = {}
		h.stubs["src/client/Controllers/InputController.luau"] = {}
		local popups = h.load("Client/Controllers/PopupController")
		T.equal(popups.show("PetHatched"), false)
		T.equal(popups.banner("Legendary"), false)
		T.equal(#playerGui:GetChildren(), 0)
		local message = popups.message({ kind = "Waiting", text = "Trying again…" })
		local gui = playerGui:FindFirstChild(PopupUi.FallbackGuiName)
		h.layout(gui)
		h.finishTweens()
		T.equal(gui.Popup.Visible, true)
		local _, _, width = h.rect(gui.Popup)
		T.isTrue(width > 0)
		message.close()
		h.finishTweens()
		T.equal(gui.Popup.Visible, false)
	end)

	test("no part takes a click or keeps a Roblox default font", function()
		local screens, popups, gui = start()
		popups.show("FindRockCrystal")
		screens.h.finishTweens()
		for _, item in gui.Popup:GetDescendants() do
			if item:IsA("GuiObject") then
				T.equal(item.Active, false, item.Name)
				T.equal(item.BorderSizePixel, 0, item.Name)
			end
			if item:IsA("TextLabel") then
				T.isTrue(item.Font ~= screens.h.Enum.Font.Legacy and item.Font ~= screens.h.Enum.Font.SourceSans)
			end
		end
	end)

	test("destroying a pop-up ends its motion", function()
		local h = RobloxHarness.new()
		local C = h.load("Client/Ui/Components")
		local gui = h.screen(844, 390)
		local popup = C.Popup.new("Popup", 1)
		popup.root.Parent = gui
		popup.limit(300, 60, 1)
		popup.show({ kind = "Waiting", text = "Wait" })
		T.isTrue(#h.tweens() > 1)
		h.fire(popup.root, "Destroying")
		h.fire(popup.root.Body.IconSlot.Icon, "Destroying")
		T.equal(#h.tweens(), 0)
	end)
end)
