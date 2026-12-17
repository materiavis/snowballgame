--!strict
-- Eggs that can be bought and how hatching runs (concept 7.9, 6.5, ADR 0013). Prices, chances and
-- the egg zones stay in Config.Pets and Formulas.Pets; the pets of an egg are the Config.Pets
-- Catalogue entries with that egg number.

local Eggs = {
	-- Eggs on sale, by egg number. An egg station of an egg that is not listed here shows
	-- "Coming soon" and sells nothing. Egg 2 joins with #103. The name is what the station shows
	-- (Spielraum: the concept names eggs only by number).
	Available = table.freeze({
		[1] = table.freeze({ Name = "Egg 1" }),
	}),

	-- Concept 6.5 "Ei doppelt angetippt: nur ein Kauf". After a hatch the server refuses the next
	-- hatch of that player for this long (Spielraum: about one hatch animation).
	HatchCooldownSeconds = 1,

	-- A hatch request counts only while the character stands this far beyond the prompt's
	-- MaxActivationDistance from the station at most (network delay, the character moving away).
	StationReachTolerance = 6, -- studs

	-- Hatch reveal at the station (Spielraum "Schlüpf-Animation"), seconds after the server's answer:
	-- the egg wobbles, cracks in the light of its rarity, and the pet pops out. The egg cannot be
	-- bought meanwhile, because the chances are hidden. A press from HoldAt on ends it early.
	Reveal = table.freeze({
		WobbleDegrees = 15,
		WobbleSwing = 0.1, -- one swing from side to side
		CrackAt = 0.6,
		BurstAt = 0.75,
		PopSeconds = 0.15,
		HoldAt = 1.2, -- the burst has come to rest
		EndAt = 2.4,
		BigEndAt = 3.1, -- Legendary and Secret
	}),

	-- Studio-only test station (EggStationTestGeometry, ADR 0013), in studs. Not design values.
	StudioTest = table.freeze({
		AreaName = "EggTestZone",
		ZoneIndex = 1, -- Egg 1 sits in zone 1 (Config.Pets.EggZones)
		Distance = 14, -- in front of the target character
		BaseSize = table.freeze({ 6, 1, 6 }),
		EggSize = table.freeze({ 3, 4, 3 }),
		LabelHeight = 6, -- LabelAnchor above the base
	}),
}

return table.freeze(Eggs)
