--!strict
-- Client display rules of #41 (AC3, ADR 0013): the egg station label shows every pet of Egg 1
-- with its rarity (stars and name) and chance and the price before the purchase, the missing
-- amount rounds up ("Need 1.2K more"). The pets window has its own spec, PetsWindow.

local T = require("../../../TestKit")
local E = require("../../../helpers/Economy")
local P = require("../../../helpers/Pets")
local PetUi = require("../../../../src/shared/Config/PetUi")
local UiConfig = require("../../../../src/shared/Config/Ui")
local EggStationView = require("../../../../src/places/simulator/client/EggStationController/EggStationView")

local deps = {
	catalogue = P.Catalogue,
	rarity = E.Rarity,
	text = UiConfig.Text,
	multiplierDecimals = PetUi.PetsWindow.MultiplierDecimals,
	star = "★",
}

return T.suite("Egg station label views (ADR 0013)", function(test)
	test("AC3: the label lists every Egg 1 pet with stars, rarity name and its chance", function()
		local rows = EggStationView.oddsRows(1, E.Odds.eggOdds(1, false), deps :: any)
		local expected = {
			{ "Snow Hare", "★", "Common", "60%" },
			{ "Alpine Chough", "★★", "Uncommon", "25%" },
			{ "Marmot", "★★★", "Rare", "10%" },
			{ "Red Fox", "★★★★", "Epic", "4%" },
			{ "Snowy Owl", "★★★★★", "Legendary", "1%" },
		}
		T.equal(#rows, 5)
		for index, row in expected do
			T.equal(rows[index].pet, row[1])
			T.equal(rows[index].stars, row[2])
			T.equal(rows[index].rarityName, row[3])
			T.equal(rows[index].chance, row[4])
			T.equal(#rows[index].rgb, 3)
		end
	end)

	test("chance text: whole numbers plain, fractions with up to two decimals", function()
		T.equal(EggStationView.chanceText(60), "60%")
		T.equal(EggStationView.chanceText(0.01), "0.01%")
		T.equal(EggStationView.chanceText(59.994), "59.99%")
		T.equal(EggStationView.chanceText(2.5), "2.5%")
	end)

	test("missing coins: rounded up, nil when affordable or unknown", function()
		T.equal(EggStationView.missingText(240, 100, E.NumberFormat.price, UiConfig.Text), "Need 140 more")
		T.equal(EggStationView.missingText(2400, 1250, E.NumberFormat.price, UiConfig.Text), "Need 1.2K more")
		T.equal(EggStationView.missingText(240, 240, E.NumberFormat.price, UiConfig.Text), nil)
		T.equal(EggStationView.missingText(240, nil, E.NumberFormat.price, UiConfig.Text), nil)
	end)

	test("hatch reveal: EggLastHatch parses, the pet shows with rarity and bonus", function()
		local uid, kind = EggStationView.parseHatch("1001_6553f100_0001:Marmot")
		T.equal(uid, "1001_6553f100_0001")
		T.equal(kind, "Marmot")
		T.equal(EggStationView.parseHatch("garbage"), nil)
		local reveal = EggStationView.reveal("Marmot", deps :: any) :: any
		T.equal(reveal.name, "Marmot")
		T.equal(reveal.stars, "★★★")
		T.equal(reveal.rarityName, "Rare")
		T.equal(reveal.bonusText, "×1.22")
		T.equal(EggStationView.reveal("Dragon", deps :: any), nil)
	end)
end)
