--!strict
-- Server events, daily rewards and boosts (concept 7.11, 7.12, 9.3). Startwerte. Seconds.

local Events = {
	-- Fresh snow: every 15 minutes for 2 minutes, double growth, announced 10 s ahead.
	FreshSnowInterval = 900,
	FreshSnowDuration = 120,
	FreshSnowAnnounce = 10,
	FreshSnowGrowthMultiplier = 2,

	-- Golden snow: about once per hour for 1 minute, every sold ball counts three times
	-- (the multiplier itself is Config.Economy.SellMultipliedBonuses.GoldenSnow).
	GoldenSnowInterval = 3600,
	GoldenSnowDuration = 60,

	-- Server events (7.11, ADR 0019). Technical values; the schedule above is the Fix part.
	-- Event kinds in display order (a tie for "next event" goes to the first).
	Kinds = table.freeze({ "FreshSnow", "GoldenSnow" }),
	-- The sale bonus flag Golden snow turns on (a key of Config.Economy.SellMultipliedBonuses).
	GoldenSnowSellBonus = "GoldenSnow",
	-- How often the server checks the schedule (seconds). Effects are exact either way: whether
	-- an event is active is decided from its end time at the moment growth or a sale asks.
	StepInterval = 0.25,
	-- Replicated state: a Folder in ReplicatedStorage with these server-written attributes.
	-- Times are server time (workspace:GetServerTimeNow()), so a client computes the countdown
	-- itself. EndsAt is 0 while the event is not running. The client sends nothing.
	StateFolderName = "ServerEvents",
	StateAttributes = table.freeze({
		FreshSnowNextAt = "FreshSnowNextAt",
		FreshSnowEndsAt = "FreshSnowEndsAt",
		-- Display name of the player who bought the running extra Fresh Snow ("" if none).
		FreshSnowBuyer = "FreshSnowBuyer",
		GoldenSnowNextAt = "GoldenSnowNextAt",
		GoldenSnowEndsAt = "GoldenSnowEndsAt",
	}),

	-- Client effects (Spielraum 7.11): falling particles around the camera, no assets.
	Snowfall = table.freeze({
		Height = 30, -- studs above the camera
		SpreadAngle = 70, -- degrees around straight down, so the snow covers the view
		Rate = 120, -- particles per second
		Lifetime = 4, -- seconds
		Speed = 8, -- studs per second, downwards
		Size = 0.35, -- studs
		LightEmission = 0.5,
		FreshColourRGB = table.freeze({ 255, 255, 255 }),
		GoldenColourRGB = table.freeze({ 255, 205, 60 }),
	}),

	-- Studio-only playtest support (ADR 0019). Not design values.
	Studio = table.freeze({
		-- EventTimeScale multiplies every interval, duration and announce lead.
		MinTimeScale = 0.01,
		MaxTimeScale = 1,
	}),
	-- Read-only diagnostics on the state folder, written only in Studio at PlaceId 0.
	DiagnosticAttributes = table.freeze({
		Active = "EventActive",
		Next = "EventNext",
		NextAt = "EventNextAt",
		NextIn = "EventNextIn",
		GrowthMultiplier = "EventGrowthMultiplier",
		SellBonusFlags = "EventSellBonusFlags",
		TimeScale = "EventTimeScale",
		LastLine = "EventLastLine",
		FreshSnowStarts = "EventFreshSnowStarts",
		FreshSnowLastStartedAt = "EventFreshSnowLastStartedAt",
		FreshSnowLastEndedAt = "EventFreshSnowLastEndedAt",
		GoldenSnowStarts = "EventGoldenSnowStarts",
		GoldenSnowLastStartedAt = "EventGoldenSnowLastStartedAt",
		GoldenSnowLastEndedAt = "EventGoldenSnowLastEndedAt",
		Announcements = "EventAnnouncements",
		LastAnnouncement = "EventLastAnnouncement",
	}),

	-- Daily reward (7.12): the day changes for everyone at midnight UTC. Missing a day starts
	-- again at day 1. Coin rewards are minutes of the player's own income (8.2).
	DayLength = 86400,
	DailyStreak = table.freeze({
		table.freeze({ Kind = "Coins", Minutes = 10 }),
		table.freeze({ Kind = "Boost", Boost = "Growth", Duration = 900 }),
		table.freeze({ Kind = "Coins", Minutes = 20 }),
		table.freeze({ Kind = "Egg", Egg = "Highest" }), -- an egg of the highest egg station
		table.freeze({ Kind = "Coins", Minutes = 30 }),
		table.freeze({ Kind = "Boost", Boost = "Luck", Duration = 900 }), -- free, never for Robux
		table.freeze({ Kind = "Pet", Rarity = "Epic", Egg = "HighestUnlocked" }),
	}),
	-- Daily quests (Update 1): 3 random per day, each 10 to 20 minutes of play.
	DailyQuestCount = 3,

	-- Boosts (9.3): buying again extends the remaining time instead of stacking. The time only
	-- runs while the player is in the game.
	BoostDurations = table.freeze({
		Growth = 900,
		Coins = 900,
		Luck = 900,
	}),
	GrowthBoostMultiplier = 2,
	StarterPackCoinsBoost = 1800, -- 30 minutes of coins boost in the starter pack
}

return table.freeze(Events)
