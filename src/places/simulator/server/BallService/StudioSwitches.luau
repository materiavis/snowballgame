--!strict
-- Studio-only playtest switches for BallService (ADR 0002 "Playtest hooks"). BallService
-- binds them only in Studio at game.PlaceId == 0. Attributes on `host` (ServerScriptService):
--   BallTargetUserId    number, player the switches act on; 0 = every player
--   BallSetZone         number, idle 0: zone 1..50, applied at once
--   BallSetSizeFraction number, idle -1: size fraction 0..1, applied at once
--   BallGrowthPaused    bool: hold the current size while walking
--   BallRecover         bool: put the ball back in front now
--   BallSimulateCollision bool: one obstacle collision now (respects the protection time)
--   BallMoveCharacterAway number, idle 0: moves the character this many studs away from the
--                       ball, because the hold keeps the ball at the character otherwise
--   BallClearTrack      bool: forget the track of the target
--   BallReducedEffects  bool, kept until changed: sets the target players' ReducedEffects
--                       attribute, which the client's track and dust read (#236, ADR 0024)
--   BallRespawn         bool: respawns the target's character now (LoadCharacter, #236)
--   BallTrailTestGeometry bool: true builds ice, grass and deep snow patches and a square
--                       floor stand-in in front of the first target (TrailTestGeometry,
--                       #236), false removes them
--   BallPlaceBehindObstacle bool: puts the ball behind the Obstacle next to the character
--                       (PlaceBehind, #94 AC8); not a recovery
--   BallRecoveryTestGeometry bool: true builds the temporary cliff and hole pier
--                       (TestGeometry, #94), false removes them
--   BallRunAtObstacle   string, idle "": lines the target up in front of the Obstacle with
--                       this name and walks it in (RunAtObstacle, #97); "<name>,<offset>,<angle>"
--                       aims off-centre and walks at an angle; not a recovery
--   BallHitTrace        bool: one log line per sample while a rebound is watched (#97)
--   BallPlaceOnObstacle string, idle "": puts the ball resting on the spot of the knocked-over
--                       obstacle with this name, character behind it (PlaceOnObstacle, #166);
--                       not a recovery
-- A value switch runs once and resets itself to idle. Invalid values only warn.

export type Hooks = {
	-- Ball states of the target (0 = all). Opaque to this module.
	targets: (targetUserId: number) -> { any },
	isZone: (value: any) -> boolean,
	isFraction: (value: any) -> boolean,
	zoneCount: number,
	setZone: (state: any, zone: number) -> (),
	setFraction: (state: any, fraction: number) -> (),
	recover: (state: any) -> (),
	setPaused: (paused: boolean) -> (),
	simulateCollision: (state: any) -> (),
	moveCharacterAway: (state: any, studs: number) -> (),
	clearTrack: (state: any) -> (),
	setReducedEffects: (state: any, enabled: boolean) -> (),
	respawn: (state: any) -> (),
	-- Prints its own line or warns (PlaceBehind).
	placeBehindObstacle: (state: any) -> (),
	-- Prints its own line or warns (RunAtObstacle).
	runAtObstacle: (state: any, value: string) -> (),
	-- Prints its own line or warns (PlaceOnObstacle).
	placeOnObstacle: (state: any, value: string) -> (),
	setHitTrace: (enabled: boolean) -> (),
	-- Builds (true) or removes (false) the recovery test geometry; returns a log line.
	setTestGeometry: (enabled: boolean) -> string,
	-- Builds (state given, enabled) or removes the track test row; returns a log line.
	setTrailTestGeometry: (state: any?, enabled: boolean) -> string,
	describe: (state: any) -> string, -- "<name> zone=… fraction=… diameter=… metres=…"
}

local TARGET_SWITCH = "BallTargetUserId"
local ZONE_SWITCH = "BallSetZone"
local FRACTION_SWITCH = "BallSetSizeFraction"
local PAUSE_SWITCH = "BallGrowthPaused"
local RECOVER_SWITCH = "BallRecover"
local COLLISION_SWITCH = "BallSimulateCollision"
local MOVE_AWAY_SWITCH = "BallMoveCharacterAway"
local CLEAR_TRACK_SWITCH = "BallClearTrack"
local REDUCED_EFFECTS_SWITCH = "BallReducedEffects"
local RESPAWN_SWITCH = "BallRespawn"
local TEST_GEOMETRY_SWITCH = "BallRecoveryTestGeometry"
local TRAIL_TEST_SWITCH = "BallTrailTestGeometry"
local PLACE_BEHIND_SWITCH = "BallPlaceBehindObstacle"
local RUN_AT_SWITCH = "BallRunAtObstacle"
local HIT_TRACE_SWITCH = "BallHitTrace"
local PLACE_ON_SWITCH = "BallPlaceOnObstacle"
local PLACE_ON_IDLE = ""
local RUN_AT_IDLE = ""
local ZONE_IDLE = 0
local FRACTION_IDLE = -1
local MOVE_AWAY_IDLE = 0

local StudioSwitches = {}

function StudioSwitches.bind(host: Instance, hooks: Hooks)
	local function ensure(name: string, default: any)
		if host:GetAttribute(name) == nil then
			host:SetAttribute(name, default)
		end
	end

	local function targets(): { any }
		local target = host:GetAttribute(TARGET_SWITCH)
		return hooks.targets(if type(target) == "number" then target else 0)
	end

	local function bindValue(name: string, idle: any, action: (value: any) -> ())
		ensure(name, idle)
		host:GetAttributeChangedSignal(name):Connect(function()
			local value = host:GetAttribute(name)
			if value == idle or value == nil then
				return
			end
			host:SetAttribute(name, idle)
			action(value)
		end)
	end

	ensure(TARGET_SWITCH, 0)

	bindValue(ZONE_SWITCH, ZONE_IDLE, function(zone)
		if not hooks.isZone(zone) then
			warn(`[BallService] {ZONE_SWITCH}: zone must be a whole number 1..{hooks.zoneCount}, got {zone}`)
			return
		end
		for _, state in targets() do
			hooks.setZone(state, zone)
			print(`[BallService] {ZONE_SWITCH} -> {hooks.describe(state)}`)
		end
	end)

	bindValue(FRACTION_SWITCH, FRACTION_IDLE, function(fraction)
		if not hooks.isFraction(fraction) then
			warn(`[BallService] {FRACTION_SWITCH}: fraction must be a number 0..1, got {fraction}`)
			return
		end
		for _, state in targets() do
			hooks.setFraction(state, fraction)
			print(`[BallService] {FRACTION_SWITCH} -> {hooks.describe(state)}`)
		end
	end)

	bindValue(RECOVER_SWITCH, false, function(value)
		if value == true then
			for _, state in targets() do
				hooks.recover(state)
			end
		end
	end)

	bindValue(COLLISION_SWITCH, false, function(value)
		if value == true then
			for _, state in targets() do
				hooks.simulateCollision(state)
				print(`[BallService] {COLLISION_SWITCH} -> {hooks.describe(state)}`)
			end
		end
	end)

	bindValue(MOVE_AWAY_SWITCH, MOVE_AWAY_IDLE, function(studs)
		if type(studs) ~= "number" or studs <= 0 or studs ~= studs or studs == math.huge then
			warn(`[BallService] {MOVE_AWAY_SWITCH}: studs must be a positive number, got {studs}`)
			return
		end
		for _, state in targets() do
			hooks.moveCharacterAway(state, studs)
			print(`[BallService] {MOVE_AWAY_SWITCH} -> {hooks.describe(state)}`)
		end
	end)

	bindValue(CLEAR_TRACK_SWITCH, false, function(value)
		if value == true then
			for _, state in targets() do
				hooks.clearTrack(state)
				print(`[BallService] {CLEAR_TRACK_SWITCH} -> {hooks.describe(state)}`)
			end
		end
	end)

	bindValue(RESPAWN_SWITCH, false, function(value)
		if value == true then
			for _, state in targets() do
				hooks.respawn(state)
				print(`[BallService] {RESPAWN_SWITCH} -> {hooks.describe(state)}`)
			end
		end
	end)

	bindValue(PLACE_BEHIND_SWITCH, false, function(value)
		if value == true then
			for _, state in targets() do
				hooks.placeBehindObstacle(state)
			end
		end
	end)

	bindValue(RUN_AT_SWITCH, RUN_AT_IDLE, function(obstacleName)
		if type(obstacleName) ~= "string" then
			warn(`[BallService] {RUN_AT_SWITCH}: needs "<name>[,<offset>[,<angle>]]", got {obstacleName}`)
			return
		end
		for _, state in targets() do
			hooks.runAtObstacle(state, obstacleName)
		end
	end)

	bindValue(PLACE_ON_SWITCH, PLACE_ON_IDLE, function(obstacleName)
		if type(obstacleName) ~= "string" then
			warn(`[BallService] {PLACE_ON_SWITCH}: needs "<name>" of a knocked-over obstacle, got {obstacleName}`)
			return
		end
		for _, state in targets() do
			hooks.placeOnObstacle(state, obstacleName)
		end
	end)

	ensure(HIT_TRACE_SWITCH, false)
	host:GetAttributeChangedSignal(HIT_TRACE_SWITCH):Connect(function()
		local enabled = host:GetAttribute(HIT_TRACE_SWITCH) == true
		hooks.setHitTrace(enabled)
		print(`[BallService] {HIT_TRACE_SWITCH}={enabled}`)
	end)

	ensure(REDUCED_EFFECTS_SWITCH, false)
	host:GetAttributeChangedSignal(REDUCED_EFFECTS_SWITCH):Connect(function()
		local enabled = host:GetAttribute(REDUCED_EFFECTS_SWITCH) == true
		for _, state in targets() do
			hooks.setReducedEffects(state, enabled)
		end
		print(`[BallService] {REDUCED_EFFECTS_SWITCH}={enabled}`)
	end)

	ensure(PAUSE_SWITCH, false)
	host:GetAttributeChangedSignal(PAUSE_SWITCH):Connect(function()
		local paused = host:GetAttribute(PAUSE_SWITCH) == true
		hooks.setPaused(paused)
		print(`[BallService] {PAUSE_SWITCH}={paused}`)
	end)

	ensure(TEST_GEOMETRY_SWITCH, false)
	host:GetAttributeChangedSignal(TEST_GEOMETRY_SWITCH):Connect(function()
		local enabled = host:GetAttribute(TEST_GEOMETRY_SWITCH) == true
		print(`[BallService] {TEST_GEOMETRY_SWITCH}={enabled} {hooks.setTestGeometry(enabled)}`)
	end)

	ensure(TRAIL_TEST_SWITCH, false)
	host:GetAttributeChangedSignal(TRAIL_TEST_SWITCH):Connect(function()
		local enabled = host:GetAttribute(TRAIL_TEST_SWITCH) == true
		print(`[BallService] {TRAIL_TEST_SWITCH}={enabled} {hooks.setTrailTestGeometry(targets()[1], enabled)}`)
	end)
end

return table.freeze(StudioSwitches)
