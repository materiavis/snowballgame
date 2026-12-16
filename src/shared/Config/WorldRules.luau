--!strict
-- World rules: the one file where THIS game tells the general world-builder and the zone check
-- its own names. The world-builder agent, tools/world/build.luau and the zone check know no
-- game; everything game-specific they need comes from here. Another game copies the generic
-- parts and writes its own version of this file.
--
-- Kept to what the builder itself needs. Tag kinds, positive attributes and limits are added
-- only when a world task asks for them, with the line from the issue as a comment.

export type Range = { Min: number?, Max: number? }
-- "Point": Attachment or BasePart. "Part": BasePart. "Group": Model with PrimaryPart and the
-- streaming mode GroupStreamingMode.
export type Kind = "Point" | "Part" | "Group"
export type Share = { Tag: string, Attribute: string, Min: number?, Max: number? }
export type Limits = { Counts: { [string]: Range }?, Shares: { Share }? }

return table.freeze({
	-- Zone files: world/<world>/ZoneNN.rbxmx, NN = zone number with two digits.
	ZoneFilePattern = "^Zone(%d%d)%.rbxmx$",
	-- Attribute on the zone root with its number, 1..MaxZoneNumber. The game reads it to know
	-- which zone a player is in.
	ZoneNumberAttribute = "ZoneIndex",
	MaxZoneNumber = 50,
	-- Folder in every zone root with the invisible walls at the zone edge.
	BoundsFolder = "Bounds",
	-- Tag of the zone start; every zone has exactly one. The game puts arriving players there.
	StartTag = "ZoneStart",
	-- Which kind of object a tag must sit on: [<tag>] = "Point" | "Part" | "Group".
	-- Tags not listed here are not checked. #149: "only the ADR 0009 entries, no limits", so the
	-- kit check enforces the map contract before the first kit (#142) is built.
	TagKinds = table.freeze({
		-- The game reads the part's volume: contact test (Obstacle), sell area (ScalePlate).
		Obstacle = "Part",
		ScalePlate = "Part",
		-- Only a position is read; an Attachment costs no physics.
		ZoneStart = "Point",
		FindPoint = "Point",
		ScaleAnchor = "Point",
		-- Stations: several parts that must stream in together.
		UpgradeStand = "Group",
		EggStation = "Group",
		Barrier = "Group",
		WorldGate = "Group",
	}) :: { [string]: Kind },
	-- Streaming mode every "Group" must use.
	GroupStreamingMode = "Atomic",
	-- Attributes that must be a positive number when set: { Tag = "<tag>", Attribute = "<name>" }.
	-- #149 / ADR 0009: the game treats KnockOverSize <= 0 as "never knocked over" without a
	-- warning, so a typo would silently make an obstacle unbreakable. Leave it out for that.
	PositiveAttributes = table.freeze({
		table.freeze({ Tag = "Obstacle", Attribute = "KnockOverSize" }),
	}) :: { { Tag: string, Attribute: string } },
	-- Optional limits for every world, counted per object (a Model counts once).
	-- Counts: [<tag>] = { Min, Max }. Shares: the share of <tag> objects that carry a positive
	-- <attribute>, between 0 and 1.
	Counts = table.freeze({}) :: { [string]: Range },
	Shares = table.freeze({}) :: { Share },
	-- Per-world limits replace the ones above: Worlds["<folder name>"] = { Counts = ..., Shares = ... }.
	-- #182: the limits of World 1 are entered once for all its zones, so no world task edits this
	-- file for limits again. They hold for every zone of world/world1. Decoration limits (plan
	-- F10) differ per zone and the rules only know limits per world: they stay a review item of
	-- the world task (docs/kits/welt1-plan.md, section 12).
	Worlds = table.freeze({
		world1 = table.freeze({
			Counts = table.freeze({
				-- Concept 6.2 (#29, Fix): "15 bis 25 Hindernisse".
				Obstacle = table.freeze({ Min = 15, Max = 25 }),
				-- Concept 6.2 (#29, Fix): "2 bis 3 Tiefschnee-Felder". One ground block per field.
				DeepSnow = table.freeze({ Min = 2, Max = 3 }),
				-- Concept 6.2 (#29, Fix): "8 bis 12 Fundstück-Punkte"; plan 4.3: marker in zones 1-10.
				FindPoint = table.freeze({ Min = 8, Max = 12 }),
				-- Plan 4.3: the scale stands in zones 1-10, exactly one. Since F18 (#192) it stands on the
				-- village square in the middle of the zone, not at its end.
				ScaleAnchor = table.freeze({ Min = 1, Max = 1 }),
				-- Plan 4.3: the scale's sell volume, one per scale.
				ScalePlate = table.freeze({ Min = 1, Max = 1 }),
				-- Plan 4.3: the upgrade stand stands in zones 1-10, exactly one.
				UpgradeStand = table.freeze({ Min = 1, Max = 1 }),
				-- Plan 4.3: the egg station stands in zones 1 and 5 only. The world task says which
				-- zone has it; here only "never two".
				EggStation = table.freeze({ Max = 1 }),
				-- Plan 4.3: the barrier stands in zones 1-9; the world task says which zone has it.
				Barrier = table.freeze({ Max = 1 }),
				-- Plan 4.3: the world gate stands in zone 10; the world task says which zone has it.
				WorldGate = table.freeze({ Max = 1 }),
			}),
			Shares = table.freeze({
				-- Concept 6.2 (#29, Fix): "etwa die Hälfte umrollbar". 0.4-0.6 is a starting value (#182).
				table.freeze({ Tag = "Obstacle", Attribute = "KnockOverSize", Min = 0.4, Max = 0.6 }),
			}),
		}),
	}) :: { [string]: Limits },
	-- Kit sizes, not used by the builder or the zone check. Share of a zone's visual ball maximum
	-- (concept 7.3) at which a small obstacle becomes knock-over-able: the asset-builder sets
	-- KnockOverSize = KnockOverShare x D(zone) / Config.Ball.KnockOverSizeRatio. PLAYTEST TUNING,
	-- provisional (docs/kits/welt1-plan.md, F4). Must stay above 0.4, the ball's start share.
	KnockOverShare = 0.7,
})
