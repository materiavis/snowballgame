--!strict
-- Teleports between Places (concept 5.6, 6.5; ADR 0003, ADR 0011). Startwerte, seconds unless
-- noted. The Simulator server size is Config.Lobby.SimulatorPlayers; PlaceIds are Config.Places.

local Travel = {
	-- Save before teleport (6.5). DataService.PrepareTeleport already retries its store call
	-- with backoff (Config.Data); these are whole PrepareTeleport calls on top of that.
	SaveAttempts = 2,
	SaveRetryDelay = 5,

	-- Teleport attempts per travel, each one saves first. Waits between attempts:
	-- TeleportRetryBase * TeleportRetryFactor ^ (attempt - 1), capped at TeleportRetryMax.
	TeleportAttempts = 3,
	TeleportRetryBase = 2,
	TeleportRetryFactor = 2,
	TeleportRetryMax = 8,
	-- No failure signal and the player is still here after this long: counts as a failed attempt.
	TeleportTimeout = 30,
	TeleportPoll = 0.25,

	-- ResumeAfterTeleportFailure calls that hit a store error before the player is sent to rejoin.
	ResumeAttempts = 3,
	ResumeRetryDelay = 2,

	-- Load failure outside the Lobby (ADR 0003): after this many failed load attempts
	-- (each one is a full DataService load with its own retries) the player is sent back to the
	-- Lobby, after showing the message for LoadFailReturnDelay. Without a published Lobby on a
	-- live server the player stays and sees LoadFailedRetry once per this many failed loads.
	LoadFailuresBeforeLobby = 2,
	LoadFailReturnDelay = 5,

	-- Presence in MemoryStore (ADR 0003: TTL 60 s, refresh at most every 30 s). Losing it only
	-- loses the friend preference, never progress.
	PresenceTtl = 60,
	PresenceRefresh = 30,
	-- Private server -> reserved Simulator server mapping. The reserved servers stay valid, so
	-- the mapping lives long and is refreshed on every use (MemoryStore allows up to 45 days).
	PrivateMappingTtl = 86400,
	-- Online friends checked for the friend preference (5.6), one presence read each.
	FriendLookupMax = 20,
	-- MemoryStore calls per request before giving up (presence is best effort).
	PresenceAttempts = 2,
	PresenceRetryDelay = 0.5,

	-- MemoryStore names. Part of the cross-server format, but short-lived (TTL), so renaming one
	-- only loses current presence.
	PresenceMapName = "Presence",
	UserKeyPrefix = "user_",
	ServerKeyPrefix = "server_",
	PrivateKeyPrefix = "private_",
	ReservedKeyPrefix = "reserved_",
	-- Players per mode for the Lobby portal labels (#37, ADR 0015): one entry per mode,
	-- mode_<PortalMode> = { [jobId] = { c = players, t = Unix time } }, refreshed by each server
	-- with its presence. Entries older than PresenceTtl do not count. At most ModeMaxServers
	-- servers per entry (MemoryStore values are limited to 32 KB); beyond that the oldest are
	-- dropped and the label shows a lower bound.
	ModeKeyPrefix = "mode_",
	ModeMaxServers = 400,
	-- The portal mode a public Simulator server counts towards (Config.Map.PortalModes).
	SimulatorMode = "Singleplayer",

	-- On-screen message (ADR 0025): the shared pop-up, so its look and place are Config.PopupUi's.
	MessageSeconds = 4, -- how long an answer shows
	-- A message about a travel that still runs stays until the next one or until the profile is
	-- loaded again. This limit only counts if neither comes: longer than a retry with its save.
	MessageMaxSeconds = 60,
	-- The server sends the profile status and the notice of one failed attempt right after each
	-- other. Within this time the two belong together.
	MessageGraceSeconds = 0.5,

	-- Server -> client message keys and their text (English source, short, for kids).
	Messages = {
		SaveRetry = "Saving failed. Trying again…",
		SaveFailed = "Saving failed. You stay here.",
		TeleportRetry = "Teleport failed. Trying again…",
		TeleportFailed = "Teleport failed. You stay here.",
		NotReady = "Your progress is still loading…", -- the one sentence, Config.Ui.Text.StillLoading
		LoadFailedReturn = "Load failed. Back to the Lobby…",
		LoadFailedRetry = "Load failed. Trying again…", -- no Lobby on this server (ADR 0029)
		ResumeFailed = "Connection lost. Please rejoin.",
	},
	-- Their look (a key of Config.PopupUi.Kinds). Stays: the travel goes on after it.
	MessageLooks = {
		SaveRetry = table.freeze({ Kind = "Waiting", Stays = true }),
		SaveFailed = table.freeze({ Kind = "Failed", Stays = false }),
		TeleportRetry = table.freeze({ Kind = "Waiting", Stays = true }),
		TeleportFailed = table.freeze({ Kind = "Failed", Stays = false }),
		NotReady = table.freeze({ Kind = "Waiting", Stays = false }),
		LoadFailedReturn = table.freeze({ Kind = "Failed", Stays = true }),
		LoadFailedRetry = table.freeze({ Kind = "Waiting", Stays = true }),
		ResumeFailed = table.freeze({ Kind = "Failed", Stays = true }),
	},
}

table.freeze(Travel.Messages)
table.freeze(Travel.MessageLooks)

return table.freeze(Travel)
