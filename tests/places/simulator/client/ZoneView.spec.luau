--!strict
-- ZoneView (#39): the unlock window with enough coins and the missing amount with too few
-- (AC2), nothing at a closed barrier (AC7), the label texts and the zone teleport list of only
-- unlocked zones (AC4). Real Config.Ui texts, Config.Zones names and formulas.

local T = require("../../../TestKit")
local E = require("../../../helpers/Economy")
local UiConfig = require("../../../../src/shared/Config/Ui")
local ZoneAttributes = require("../../../../src/shared/ZoneAttributes")
local ZoneView = require("../../../../src/places/simulator/client/ZoneController/ZoneView")

local Text = UiConfig.Text

local function facts(overrides: { [string]: any }?): ZoneView.WalkInFacts
	local base: any = {
		loaded = true,
		unlocked = { [1] = true },
		barrierZone = 1,
		canOpen = true,
		coins = 1000,
		price = E.Zones.barrierPrice(1),
	}
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

local function decode(value: any)
	return ZoneAttributes.decode(value, E.Zones.isZone)
end

return T.suite("ZoneView (#39)", function(test)
	test("AC2: enough coins opens the window, too few shows the missing amount", function()
		T.equal(ZoneView.walkIn(facts({ coins = 320 })), "Window", "exactly the price is enough")
		local action, missing = ZoneView.walkIn(facts({ coins = 100 }))
		T.equal(action, "NeedMore")
		T.equal(missing, 220)
	end)

	test("AC7: a closed barrier shows no window and no missing amount", function()
		T.equal(ZoneView.walkIn(facts({ canOpen = false, coins = 1e12 })), "None")
		T.equal(ZoneView.walkIn(facts({ canOpen = false, coins = 0 })), "None")
		T.equal(ZoneView.canBuy(facts({ canOpen = false })), false, "and no prompt")
		T.equal(ZoneView.barrierSign(facts({ canOpen = false, coins = 1e12 })), "ComingSoon", "visible, closed sign")
	end)

	test("nothing for an open, a far or an unknown barrier", function()
		T.equal(ZoneView.walkIn(facts({ unlocked = { [1] = true, [2] = true } })), "None", "already open")
		T.equal(ZoneView.walkIn(facts({ barrierZone = 2 })), "None", "zone 2 itself is not unlocked")
		T.equal(ZoneView.walkIn(facts({ loaded = false })), "None", "not loaded")
		local noList: any = facts()
		noList.unlocked = nil
		T.equal(ZoneView.walkIn(noList), "None", "no unlocked list")
		local noCoins: any = facts()
		noCoins.coins = nil
		T.equal(ZoneView.walkIn(noCoins), "None", "no Coins attribute")
		for _, coins in { "1000", 0 / 0, math.huge, -1 } :: { any } do
			T.equal(ZoneView.walkIn(facts({ coins = coins })), "None", tostring(coins))
		end
	end)

	test("sign: locked, affordable once the coins are enough, gone once open", function()
		T.equal(ZoneView.barrierSign(facts({ coins = 319 })), "Locked")
		T.equal(ZoneView.barrierSign(facts({ coins = 320 })), "Affordable")
		T.equal(ZoneView.barrierSign(facts({ unlocked = { [1] = true, [2] = true } })), nil)
		T.equal(ZoneView.barrierSign(facts({ loaded = false })), "Locked", "shown while loading")
		T.equal(ZoneView.barrierSign(facts({ barrierZone = 2, coins = 1e12 })), "Locked", "zone 2 comes first")
	end)

	test("unlock window: ready, too few coins, open, unknown", function()
		local one = { [1] = true }
		T.equal(ZoneView.unlockState(true, one, 2, 320, 320), "Ready")
		local state, missing = ZoneView.unlockState(true, one, 2, 100, 320)
		T.equal(state, "Poor")
		T.equal(missing, 220)
		T.equal(ZoneView.unlockState(true, { [1] = true, [2] = true }, 2, 0, 320), "Open")
		T.equal(ZoneView.unlockState(false, one, 2, 320, 320), "Unknown")
		T.equal(ZoneView.unlockState(true, nil, 2, 320, 320), "Unknown")
		T.equal(ZoneView.unlockState(true, one, 2, nil, 320), "Unknown")
	end)

	local function teleport(status: any, value: any, current: any, failed: boolean?): (string, { ZoneView.Row })
		return ZoneView.teleport(
			status,
			failed == true,
			value,
			current,
			decode,
			E.Zones.worldOf,
			1,
			E.Config.Zones.Names,
			Text
		)
	end

	test("AC4: the teleport list holds only unlocked zones, with their names", function()
		local kind, rows = teleport("Loaded", "1,3,2", 3)
		T.equal(kind, "List")
		T.equal(#rows, 3)
		T.equal(rows[1].name, "Snowline")
		T.equal(rows[2].zone, 2)
		T.equal(rows[3].name, "Alpine Hut")
		T.equal(rows[3].here, true, "the current zone")
		T.equal(rows[1].here, false)
		local _, one = teleport("Loaded", "1", nil)
		T.equal(#one, 1, "a new player: zone 1 only")
	end)

	test("AC4: zones of other worlds are not listed here", function()
		local _, rows = teleport("Loaded", "1,2,11", 1)
		T.equal(#rows, 2)
		T.equal((teleport("Loaded", "11", 1)), "Empty")
	end)

	test("AC4: nothing is listed while not loaded or with a broken attribute", function()
		for _, status in { "Loading", "Lost", nil } :: { any } do
			T.equal((teleport(status, "1,2", 1)), "Loading")
		end
		T.equal((teleport("Loaded", nil, 1)), "Loading", "the list follows the status")
		T.equal((teleport("Failed", nil, 1, true)), "Error")
		for _, value in { "", "1,x", "1,,2", "1.5", 1, "0", "51" } :: { any } do
			local kind, rows = teleport("Loaded", value, 1)
			T.equal(kind, "Empty", tostring(value))
			T.equal(#rows, 0)
		end
	end)
end)
