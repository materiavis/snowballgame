--!strict
-- Config.WorldRules (the game's names for the general world-builder and zone check) is well
-- formed: every tag the rules mention has a known kind, and every limit makes sense.

local T = require("../TestKit")
local BallConfig = require("../../src/shared/Config/Ball")
local Rules = require("../../src/shared/Config/WorldRules")

local KINDS = { Point = true, Part = true, Group = true }

return T.suite("src/shared/Config/WorldRules", function(test)
	test("the basics the builder needs are set", function()
		T.equal(type(Rules.ZoneNumberAttribute), "string")
		T.equal(type(Rules.StartTag), "string")
		T.equal(type(Rules.BoundsFolder), "string")
		T.isTrue(Rules.MaxZoneNumber >= 1 and Rules.MaxZoneNumber % 1 == 0, "MaxZoneNumber")
	end)

	test("the knock-over share lies inside a zone's ball growth (40 % to 100 %)", function()
		T.isTrue(type(Rules.KnockOverShare) == "number", "KnockOverShare is a number")
		T.isTrue(Rules.KnockOverShare > 0.4 and Rules.KnockOverShare <= 1, `KnockOverShare = {Rules.KnockOverShare}`)
	end)

	test("every tag kind is Point, Part or Group", function()
		for tag, kind in Rules.TagKinds do
			T.isTrue(KINDS[kind] ~= nil, `TagKinds.{tag} = {kind}`)
		end
	end)

	-- #149: exactly the ADR 0009 entries, so a drift in either table fails here.
	test("tag kinds and positive attributes are exactly the ADR 0009 entries", function()
		local expected = {
			Obstacle = "Part",
			ScalePlate = "Part",
			ZoneStart = "Point",
			FindPoint = "Point",
			ScaleAnchor = "Point",
			UpgradeStand = "Group",
			EggStation = "Group",
			Barrier = "Group",
			WorldGate = "Group",
		}
		for tag, kind in expected do
			T.equal(Rules.TagKinds[tag], kind, `TagKinds.{tag}`)
		end
		for tag, kind in Rules.TagKinds do
			T.equal(expected[tag], kind, `TagKinds.{tag} is not in ADR 0009`)
		end
		T.equal(#Rules.PositiveAttributes, 1, "PositiveAttributes count")
		T.equal(Rules.PositiveAttributes[1].Tag, "Obstacle")
		T.equal(Rules.PositiveAttributes[1].Attribute, "KnockOverSize")
		T.isTrue(Rules.TagKinds[Rules.StartTag] == "Point", "StartTag is a Point")
	end)

	test("no limits are set for every world", function()
		T.isTrue(next(Rules.Counts) == nil, "Counts")
		T.isTrue(next(Rules.Shares) == nil, "Shares")
	end)

	-- #182: exactly the limits of the issue (concept 6.2, plan 4.3), entered once for all zones.
	test("world1 holds exactly the limits of #182", function()
		local worlds = {}
		for world in Rules.Worlds do
			table.insert(worlds, world)
		end
		T.equal(table.concat(worlds, ","), "world1", "only world1 has limits")
		local limits = Rules.Worlds.world1

		-- { Min, Max }; false = no bound.
		local expected: { [string]: { any } } = {
			Obstacle = { 15, 25 },
			DeepSnow = { 2, 3 },
			FindPoint = { 8, 12 },
			ScaleAnchor = { 1, 1 },
			ScalePlate = { 1, 1 },
			UpgradeStand = { 1, 1 },
			EggStation = { false, 1 },
			Barrier = { false, 1 },
			WorldGate = { false, 1 },
		}
		local counts = limits.Counts :: { [string]: any }
		for tag, range in expected do
			T.isTrue(counts[tag] ~= nil, `Counts.{tag} is missing`)
			T.equal(counts[tag].Min or false, range[1], `Counts.{tag}.Min`)
			T.equal(counts[tag].Max or false, range[2], `Counts.{tag}.Max`)
		end
		for tag in counts do
			T.isTrue(expected[tag] ~= nil, `Counts.{tag} is not a limit of #182`)
		end

		local shares = limits.Shares :: { any }
		T.equal(#shares, 1, "one share")
		T.equal(shares[1].Tag, "Obstacle")
		T.equal(shares[1].Attribute, "KnockOverSize")
		T.equal(shares[1].Min, 0.4)
		T.equal(shares[1].Max, 0.6)
		for key in limits :: { [string]: any } do
			T.isTrue(key == "Counts" or key == "Shares", `Worlds.world1.{key} is not part of the limits format`)
		end
	end)

	test("limits name tags with a kind and stay in range", function()
		local surfaceTags: { [string]: boolean } = {}
		for _, tag in BallConfig.Surfaces do
			surfaceTags[tag] = true
		end
		local function checkLimits(counts: { [string]: any }?, shares: { any }?, label: string)
			for tag, range in counts or {} do
				-- A counted tag is one the game knows: it has a kind, or it is a surface tag
				-- (ADR 0009: ground parts; the zone check counts them without a kind).
				T.isTrue(
					Rules.TagKinds[tag] ~= nil or tag == Rules.StartTag or surfaceTags[tag] ~= nil,
					`{label} Counts.{tag} has a kind or is a surface tag`
				)
				T.isTrue(range.Min == nil or range.Max == nil or range.Min <= range.Max, `{label} Counts.{tag}`)
			end
			for i, share in shares or {} do
				T.isTrue(Rules.TagKinds[share.Tag] ~= nil, `{label} Shares[{i}] tag has a kind`)
				T.isTrue((share.Min or 0) >= 0 and (share.Max or 1) <= 1, `{label} Shares[{i}] in 0..1`)
			end
		end
		checkLimits(Rules.Counts, Rules.Shares, "")
		for world, limits in Rules.Worlds do
			checkLimits(limits.Counts, limits.Shares, `Worlds.{world}`)
		end
		for i, entry in Rules.PositiveAttributes do
			T.isTrue(Rules.TagKinds[entry.Tag] ~= nil, `PositiveAttributes[{i}] tag has a kind`)
		end
	end)
end)
