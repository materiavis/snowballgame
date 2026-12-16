--!strict
-- Upgrades window rows (#36 AC1, AC3, ADR 0010): level x/100, effect now -> after the next level,
-- the price with price rounding, the buy state, MAX at level 100 and "–" while not loaded. The list
-- layout keeps the 44 px floor on the smallest screens of ADR 0008. What the window does with it is
-- in UpgradesPanel.spec.

local T = require("../../../TestKit")
local E = require("../../../helpers/Economy")
local Ui = require("../../../../src/shared/Config/Ui")
local UpgradeUi = require("../../../../src/shared/Config/UpgradeUi")
local UiTheme = require("../../../../src/shared/Config/UiTheme")
local Layout = require("../../../../src/client/Ui/Layout")
local Placement = require("../../../../src/client/Ui/Placement")
local UpgradesView = require("../../../../src/places/simulator/client/SimulatorHudController/UpgradesView")

local Upgrades = E.Config.Upgrades

-- The lock itself stays (owner decision 2026-11-12): checked with a test-only Locked table,
-- since the shipped one is empty since #40.
local LockedMagnet = table.freeze({
	MaxLevel = Upgrades.MaxLevel,
	Order = Upgrades.Order,
	Definitions = Upgrades.Definitions,
	Locked = table.freeze({ magnet = true }),
})

local function input(levels: { [string]: any }, coins: any, status: any?, upgrades: any?): UpgradesView.Input
	return {
		upgrades = upgrades or Upgrades,
		formulas = E.Upgrades,
		formatPrice = E.NumberFormat.price,
		ui = { Text = Ui.Text, UpgradeRows = UpgradeUi.UpgradeRows },
		status = if status == nil then "Loaded" else status,
		coins = coins,
		levels = levels,
	}
end

local ZERO = { growth = 0, walkSpeed = 0, magnet = 0, sellValue = 0, stability = 0 }

local function byId(rows: { UpgradesView.Row }): { [string]: UpgradesView.Row }
	local out = {}
	for _, row in rows do
		out[row.id] = row
	end
	return out
end

return T.suite("Upgrades window rows (7.8)", function(test)
	test("AC1: one row per upgrade, in Config order, with a name from Config.UpgradeUi", function()
		local rows = UpgradesView.rows(input(ZERO, 0))
		T.equal(#rows, 5)
		for index, id in Upgrades.Order do
			T.equal(rows[index].id, id)
			T.equal(rows[index].name, UpgradeUi.UpgradeRows[id].Name)
		end
	end)

	test("AC3: level 0 shows the effect now and after the next level", function()
		local rows = byId(UpgradesView.rows(input(ZERO, 1000)))
		T.equal(rows.growth.levelText, "0/100")
		local function shown(row: UpgradesView.Row): string
			return `{row.effectText} {row.nextText} {row.unitText}`
		end
		T.equal(shown(rows.growth), "40.00 → 39.68 s to MAX")
		T.equal(shown(rows.walkSpeed), "16.00 → 16.16 studs/s")
		T.equal(shown(rows.magnet), "4.0 → 4.2 studs", "unlocked by finds (#40)")
		local locked = byId(UpgradesView.rows(input(ZERO, 1000, nil, LockedMagnet)))
		T.equal(locked.magnet.effectText, "4.0", "a locked row shows the current effect only")
		T.equal(locked.magnet.nextText, nil)
		T.equal(shown(rows.sellValue), "×1.00 → ×1.05 Coins per ball", "unlocked by selling (#38)")
		T.equal(shown(rows.stability), "10.00 → 9.92 % lost per hit")
	end)

	test("AC2: the price is the next level's formula price, shown with price rounding", function()
		local rows = byId(UpgradesView.rows(input(ZERO, 1000)))
		T.equal(rows.growth.priceText, "25")
		T.equal(rows.walkSpeed.priceText, "40")
		T.equal(rows.stability.priceText, "100")

		local levels = table.clone(ZERO)
		levels.growth = 30
		local row = UpgradesView.row(input(levels, 0), "growth")
		T.equal(row.priceText, E.NumberFormat.price(E.Upgrades.cost("growth", 31)))
		T.equal(row.levelText, "30/100")
	end)

	test("buy state follows the coins: Buy when affordable, greyed TooFewCoins otherwise", function()
		local rows = byId(UpgradesView.rows(input(ZERO, 100)))
		T.equal(rows.growth.state, "Buy")
		T.equal(rows.growth.canBuy, true)
		T.equal(rows.growth.missingText, nil)
		T.equal(rows.stability.state, "Buy", "exactly the price is enough")
		local poor = byId(UpgradesView.rows(input(ZERO, 30)))
		T.equal(poor.walkSpeed.state, "TooFewCoins")
		T.equal(poor.walkSpeed.canBuy, false)
	end)

	test("R1-2: the missing amount is price - Coins from the same price as the shown price", function()
		local poor = byId(UpgradesView.rows(input(ZERO, 30)))
		T.equal(poor.walkSpeed.missing, 10)
		T.equal(poor.walkSpeed.missingText, "Need 10 more")
		T.equal(poor.stability.missing, 70)
		T.equal(poor.stability.missingText, "Need 70 more")
		T.equal(poor.growth.state, "Buy")

		-- Large amounts use price rounding (up), so the message never understates what is missing.
		local levels = table.clone(ZERO)
		levels.growth = 20
		local price = E.Upgrades.cost("growth", 21)
		local coins = price - 1_150
		local row = UpgradesView.row(input(levels, coins), "growth")
		T.equal(row.priceText, E.NumberFormat.price(price), "shown price")
		T.equal(row.missing, 1_150)
		T.equal(row.missingText, "Need 1.2K more", "1,150 rounds up to 1.2K, not down to 1.1K")
		local high = table.clone(ZERO)
		high.growth = 60
		local highPrice = E.Upgrades.cost("growth", 61)
		T.isTrue(highPrice > 3_755_901, "level 61 costs more than every shortfall below")
		for _, shortfall in { 1, 999, 1_001, 1_234_567, 3_755_901 } do
			local r = UpgradesView.row(input(high, highPrice - shortfall), "growth")
			T.equal(r.missing, shortfall)
			T.equal(r.missingText, UpgradesView.missingText(Ui.Text.UpgradeNeedMore, E.NumberFormat.price(shortfall)))
		end
		T.equal(UpgradesView.missingText("Need {amount} more", "3.8M"), "Need 3.8M more")
		T.equal(UpgradesView.missingText("{amount}", "50%"), "50%", "a % in the amount is kept")
	end)

	test("#40 AC6: Magnet is unlocked: price and buy button like every other row", function()
		T.equal(Upgrades.Locked.magnet, nil, "unlocked by finds (#40)")
		T.equal(Upgrades.Locked.sellValue, nil, "unlocked by selling (#38)")
		local rows = byId(UpgradesView.rows(input(ZERO, 150)))
		T.equal(rows.magnet.state, "Buy")
		T.equal(rows.magnet.canBuy, true)
		T.equal(rows.magnet.priceText, "150")
		T.equal(byId(UpgradesView.rows(input(ZERO, 149))).magnet.state, "TooFewCoins")
	end)

	test("R1-1: a locked upgrade is visible, locked and marked Coming soon", function()
		for _, coins in { 0, 1e30 } do
			local rows = byId(UpgradesView.rows(input(ZERO, coins, nil, LockedMagnet)))
			for _, id in { "magnet" } do
				local row = rows[id]
				T.equal(row.state, "Locked", id)
				T.equal(row.canBuy, false, `{id} never buyable`)
				T.equal(row.priceText, Ui.Text.UpgradeComingSoon)
				T.equal(row.priceText, "Coming soon")
				T.equal(row.missingText, nil)
				T.equal(row.name, UpgradeUi.UpgradeRows[id].Name, "still listed by name")
				T.equal(row.levelText, "0/100")
			end
			for _, id in { "growth", "walkSpeed", "sellValue", "stability" } do
				T.isTrue(rows[id].state ~= "Locked", `{id} is not locked`)
			end
		end
		local notLoaded = UpgradesView.row(input(ZERO, 1000, "Loading", LockedMagnet), "magnet")
		T.equal(notLoaded.state, "Locked", "locked also while loading")
		T.equal(notLoaded.levelText, Ui.Text.Missing)
	end)

	test("AC2: level 100 shows MAX, the final effect and no buy", function()
		local levels = table.clone(ZERO)
		levels.walkSpeed = 100
		local row = UpgradesView.row(input(levels, 1e30), "walkSpeed")
		T.equal(row.state, "Max")
		T.equal(row.canBuy, false)
		T.equal(row.levelText, "100/100")
		T.equal(row.effectText, "32.00")
		T.equal(row.nextText, nil)
		T.equal(row.unitText, "studs/s")
		T.equal(row.priceText, Ui.Text.UpgradeMax)
	end)

	test("not loaded, a missing or broken level, or a broken balance never offers a purchase", function()
		for _, status in { "Loading", "Failed", "Lost", "Teleported", "Released", 5 } do
			local row = UpgradesView.row(input(ZERO, 1000, status), "growth")
			T.equal(row.state, "Unavailable", tostring(status))
			T.equal(row.levelText, Ui.Text.Missing)
			T.equal(row.priceText, Ui.Text.Missing)
		end
		for _, broken in { -1, 101, 2.5, 0 / 0, "3" } do
			local levels = table.clone(ZERO) :: { [string]: any }
			levels.growth = broken
			T.equal(UpgradesView.row(input(levels, 1000), "growth").state, "Unavailable", tostring(broken))
		end
		T.equal(UpgradesView.row(input({}, 1000), "growth").state, "Unavailable", "no attribute yet")
		local badCoins: { any } = { 0 / 0, math.huge, "1000", -5 }
		for _, coins in badCoins do
			T.equal(UpgradesView.row(input(ZERO, coins), "growth").canBuy, false, tostring(coins))
		end
		T.equal(UpgradesView.row(input(ZERO, nil), "growth").canBuy, false, "no Coins attribute")
	end)

	local CONFIG = UpgradeUi.UpgradesWindow
	type Screen = { width: number, height: number, touch: boolean }

	local function list(screen: Screen): (UpgradesView.ListLayout, number, number)
		local window = Layout.window(screen, Ui)
		local scale = Layout.scale(screen, Ui)
		local height = window.rect.height - window.titleHeight - 2 * window.padding
		local width = window.rect.width - 2 * window.padding
		return UpgradesView.layout({
			width = width,
			height = height,
			button = Layout.button(screen, Ui),
			scale = scale,
			rows = #Upgrades.Order,
			config = CONFIG,
			textSize = Ui.TextSize,
			bar = UiTheme.Scroll.Thickness,
		}),
			width,
			scale
	end

	local SCREENS: { [string]: Screen } = {
		small = { width = 667, height = 317, touch = true }, -- iPhone SE under the top bar
		phone = { width = 844, height = 390, touch = true },
		short = { width = 844, height = 332, touch = true },
		tablet = { width = 1024, height = 744, touch = true },
		desktop = { width = 1920, height = 1080, touch = false },
		tiny = { width = 568, height = 262, touch = true },
		portrait = { width = 375, height = 667, touch = true },
	}

	test("the buy button keeps 44 px and every part stays inside its row", function()
		for name, screen in SCREENS do
			local r, width = list(screen)
			T.isTrue(r.buy.width >= Ui.MinTouchTarget and r.buy.height >= Ui.MinTouchTarget, `{name}: button`)
			T.isTrue(r.x >= 0 and r.x + r.width <= width, `{name}: row inside the list`)
			for part, box in
				{ name = r.name, level = r.level, effect = r.effect, unit = r.unit, message = r.message, buy = r.buy }
			do
				local label = `{name}: {part} {box.x},{box.y} {box.width}x{box.height}`
				T.isTrue(box.x >= 0 and box.y >= 0 and box.width > 0, label)
				T.isTrue(box.x + box.width <= r.width and box.y + box.height <= r.height, label)
				T.isTrue(part == "buy" or box.x + box.width <= r.buy.x, `{label} left of the button`)
			end
		end
	end)

	test("the mode follows the width, and only a list that scrolls gives room to the bar", function()
		T.equal(list(SCREENS.small).mode, "Narrow")
		T.equal(list(SCREENS.phone).mode, "Compact")
		T.equal(list(SCREENS.short).mode, "Compact")
		T.equal(list(SCREENS.tablet).mode, "Compact")
		local desktop, width = list(SCREENS.desktop)
		T.equal(desktop.mode, "Wide")
		T.equal(desktop.width, width - 2 * CONFIG.Edge, "all five rows fit: no bar")
		local small, smallWidth = list(SCREENS.small)
		T.equal(small.x + small.width, smallWidth - UiTheme.Scroll.Thickness - CONFIG.ScrollGap)
	end)

	test("the widest price has room on every real button, and the coin beside it on phones", function()
		for name, screen in SCREENS do
			if name == "portrait" then
				continue -- narrower than the window is made for: the price shrinks
			end
			local r, _, scale = list(screen)
			local price = math.floor(Ui.TextSize.KeyValue * scale + 0.5)
			T.isTrue(price >= 18, `{name}: price {price} px`)
			local room = r.buy.width - 2 * UiTheme.Price.PaddingX
			T.isTrue(room >= UiTheme.Price.LongestEms * price, `{name}: {room} px for the price`)
		end
		for _, name in { "phone", "short", "desktop" } do
			local r, _, scale = list(SCREENS[name])
			local price = math.floor(Ui.TextSize.KeyValue * scale + 0.5)
			local lip = math.ceil(r.buy.height * UiTheme.Gradient.LipFraction)
			local spot = Placement.priced(r.buy.width, r.buy.height, lip, price, 0, 0, UiTheme.Price)
			T.equal(spot.wide, true, `{name}: coin beside the price`)
		end
	end)

	test("a list that scrolls never looks finished: it ends inside a card", function()
		-- The third card's name on the phone, and a piece of the card under the top bar (#206 review).
		local phone = list(SCREENS.phone)
		local content = Layout.window(SCREENS.phone, Ui)
		local shown = content.rect.height - content.titleHeight - 2 * content.padding
		T.isTrue(phone.y + 2 * phone.step + phone.name.y + phone.name.height <= shown, "third name at 844x390")
		local short = list(SCREENS.short)
		content = Layout.window(SCREENS.short, Ui)
		shown = content.rect.height - content.titleHeight - 2 * content.padding
		T.isTrue(shown - short.y - 2 * short.step >= CONFIG.Peek, "third card at 844x332")

		for width = 667, 1366, 7 do
			for height = 302, 800, 6 do
				local screen = { width = width, height = height, touch = true }
				local r = list(screen)
				local window = Layout.window(screen, Ui)
				local visible = window.rect.height - window.titleHeight - 2 * window.padding
				if r.canvas <= visible then
					continue
				end
				local rest = (visible - r.y) % r.step
				local label = `{width}x{height}: {rest} px of a {r.height} px card`
				T.isTrue(rest >= CONFIG.Peek and rest <= r.height - CONFIG.Peek, label)
			end
		end
	end)

	test("lines that stand closer overlap only by the empty edges of their boxes", function()
		for name, screen in SCREENS do
			local r, _, scale = list(screen)
			if r.mode == "Wide" then
				continue
			end
			for _, pair in
				{
					{ r.name, r.effect, Ui.TextSize.Body },
					{ r.effect, r.unit, Ui.TextSize.Hint },
				} :: { any }
			do
				local upper, lower = pair[1], pair[2]
				local size = math.floor(pair[3] * scale + 0.5)
				local centres = (lower.y + lower.height / 2) - (upper.y + upper.height / 2)
				-- Capitals and descenders together take less than one text size.
				T.isTrue(centres >= 0.94 * size, `{name}: {centres} px from line to line at {size} px`)
			end
		end
	end)

	test("no line is lower than its letters need", function()
		for name, screen in SCREENS do
			local r, _, scale = list(screen)
			local function line(size: number): number
				return math.floor(size * scale + 0.5) * CONFIG.LineHeight
			end
			T.isTrue(r.name.height >= line(Ui.TextSize.Body), `{name}: name`)
			T.isTrue(r.effect.height >= line(Ui.TextSize.Hint), `{name}: effect`)
			T.isTrue(r.level.height >= line(Ui.TextSize.Caption), `{name}: level`)
			local sentence = if r.mode == "Wide"
				then line(Ui.TextSize.Hint)
				else 2 * CONFIG.MessageFloor * CONFIG.LineHeight
			T.isTrue(r.message.height >= sentence, `{name}: message`)
		end
	end)
end)
