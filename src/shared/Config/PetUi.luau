--!strict
-- Look and feel of the pets window and the egg station label (#41, ADR 0013), moved out of
-- Config.Ui with #196 so the screens' lane can tune them alone. Pure data. Shared tokens
-- (colours, fonts, text sizes, 44 px floor) and the existing texts stay in Config.Ui; new texts
-- of the pet, egg and find screens go here.

local PetUi = {
	-- Pets window (#41, ADR 0013). Spielraum (concept 7.9: look of the inventory). Pets show as a
	-- grid of cells: name, rarity (stars and name in the rarity colour), bonus, and an equip
	-- button. A cell is three lines; the button line keeps the 44 px floor.
	PetsWindow = table.freeze({
		CellMinWidth = 150, -- before scaling; the grid uses as many columns as fit
		CellGap = 8,
		LineHeight = 22, -- name and rarity lines, before scaling
		ScrollBarThickness = 6,
		-- "×1.15": at most this many decimals, trailing zeros dropped (concept writes ×1.1, ×4.4).
		MultiplierDecimals = 2,
	}),

	-- Egg station label (#41, ADR 0013): a BillboardGui at the station's LabelAnchor (or above its
	-- PrimaryPart) with the price and the chances of every pet (concept 7.9, 8.5: chances always
	-- visible before the purchase). Sizes in studs, so the label belongs to the station.
	EggStationLabel = table.freeze({
		SizeStuds = table.freeze({ 9, 8 }),
		-- Above the PrimaryPart when the station has no LabelAnchor.
		OffsetStuds = table.freeze({ 0, 6, 0 }),
		MaxDistance = 80,
		-- Lines: title, price, one per pet, the message line.
		TitleTextSize = 28,
		LineTextSize = 22,
		-- How long "Need … more" stays after a tap without enough coins.
		MissingMessageSeconds = 2,
	}),
}

return table.freeze(PetUi)
