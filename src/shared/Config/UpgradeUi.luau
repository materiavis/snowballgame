--!strict
-- Look and feel of the Upgrades window (#36, ADR 0010), moved out of Config.Ui with #196 so the
-- screen's lane can tune it alone. Pure data. Shared tokens (colours, fonts, text sizes, 44 px
-- floor) and the existing texts stay in Config.Ui; new texts of this screen go here.

local UpgradeUi = {
	-- Upgrades window rows (#36, ADR 0010). Spielraum (concept 7.8: look of the menu). A row is two
	-- lines of ButtonBase height (scaled, at least MinTouchTarget): name and level over the effect
	-- on the left, the price over the buy button on the right.
	UpgradesWindow = table.freeze({
		RowGap = 8,
		-- Share of the row width for the price and buy column.
		BuyColumnFraction = 0.35,
		BuyMinWidth = 80,
		ScrollBarThickness = 6,
		-- How long the "Need … more" message stays after a tap on a greyed buy button.
		MissingMessageSeconds = 2,
		-- Share of a row's info column for the name; the level takes the rest.
		NameFraction = 0.65,
	}),

	-- How each upgrade reads in the window (Spielraum). The effect is shown as
	-- Prefix .. value .. Unit, with value = effect * Scale at Decimals decimals.
	UpgradeRows = table.freeze({
		growth = table.freeze({ Name = "Growth", Prefix = "", Unit = " s to MAX", Scale = 1, Decimals = 2 }),
		walkSpeed = table.freeze({ Name = "Walk speed", Prefix = "", Unit = " studs/s", Scale = 1, Decimals = 2 }),
		magnet = table.freeze({ Name = "Magnet", Prefix = "", Unit = " studs", Scale = 1, Decimals = 1 }),
		sellValue = table.freeze({ Name = "Sell value", Prefix = "×", Unit = "", Scale = 1, Decimals = 2 }),
		stability = table.freeze({
			Name = "Stability",
			Prefix = "",
			Unit = " % lost per hit",
			Scale = 100,
			Decimals = 2,
		}),
	}),
}

return table.freeze(UpgradeUi)
