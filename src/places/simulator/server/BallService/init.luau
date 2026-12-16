--!strict
-- BallService (Simulator only, concept 7.3, 7.4, ADR 0002): every player's snowball. Spawns it
-- in front of the character, gives the owning client network ownership (the client holds and
-- rolls it, see BallController), registers the ball collision groups and decides the size.
--
-- The size is never sent by a client. The server measures the ball's own movement and grows a
-- size fraction 0..1 within the current zone (BallStep, GrowthRules), which the zone optics turn
-- into the part's diameter and the concept's metres. There is no remote.
--
-- In Studio at PlaceId 0, switches on ServerScriptService set zone and size for playtests
-- (ADR 0002 "Playtest hooks"). Live servers skip all of it.

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local BallConfig = require(Config:WaitForChild("Ball")) :: any
local BallTrailConfig = require(Config:WaitForChild("BallTrail")) :: any
local ZonesConfig = require(Config:WaitForChild("Zones")) :: any
local MapConfig = require(Config:WaitForChild("Map")) :: any
local Formulas = require(Shared:WaitForChild("Formulas")) :: any

local AfterHit = require(script:WaitForChild("AfterHit"))
local BallAttributes = require(script:WaitForChild("BallAttributes"))
local BallCore = require(script:WaitForChild("BallCore"))
local BallPart = require(script:WaitForChild("BallPart"))
local BallStep = require(script:WaitForChild("BallStep"))
local CollisionSetup = require(script:WaitForChild("CollisionSetup"))
local GrowthModifiers = require(script:WaitForChild("GrowthModifiers"))
local GrowthRules = require(script:WaitForChild("GrowthRules"))
local HitRules = require(script:WaitForChild("HitRules"))
local ObstacleRules = require(script:WaitForChild("ObstacleRules"))
local Obstacles = require(script:WaitForChild("Obstacles"))
local PlaceBehind = require(script:WaitForChild("PlaceBehind"))
local PlaceOnObstacle = require(script:WaitForChild("PlaceOnObstacle"))
local Recovery = require(script:WaitForChild("Recovery"))
local RecoveryRules = require(script:WaitForChild("RecoveryRules"))
local RunAtObstacle = require(script:WaitForChild("RunAtObstacle"))
local SafeSpot = require(script:WaitForChild("SafeSpot"))
local StudioSwitches = require(script:WaitForChild("StudioSwitches"))
local TestGeometry = require(script:WaitForChild("TestGeometry"))
local TrailTestGeometry = require(script:WaitForChild("TrailTestGeometry"))
local SurfaceService = require(script.Parent:WaitForChild("SurfaceService"))
local UpgradeService = require(script.Parent:WaitForChild("UpgradeService"))

local MAX_PART_SIZE = 2048 -- Roblox engine limit per axis

type BallState = BallStep.BallState

local BallService = {}

local studioTools = RunService:IsStudio() and game.PlaceId == 0

local core = BallCore.new(BallConfig, ZonesConfig, Formulas.Zones.zoneOptics)
local rules = GrowthRules.new(BallConfig, Formulas.Zones.maxSize)
local modifiers = GrowthModifiers.new(Formulas.Upgrades.effect)
-- Growth and Stability levels are read live, so a purchase changes the next growth step.
modifiers.setLevelSource(UpgradeService.GetLevel)
local obstacleRules = ObstacleRules.new(BallConfig)
local recoveryRules = RecoveryRules.new(BallConfig)
local obstacles = Obstacles.new(BallConfig, obstacleRules, studioTools)
local attributes = BallAttributes.new(BallConfig, rules, studioTools, MapConfig.FolderName)
local states: { [Player]: BallState } = {}
local ballsFolder: Folder
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local ballPart = BallPart.new(BallConfig, core.holdDistance, groundParams)

local growthPaused = false
local hitTrace = false -- Studio switch BallHitTrace (#97)
local started = false

local afterHit = AfterHit.new({
	config = BallConfig,
	hitRules = HitRules.new(BallConfig),
	holdDistance = core.holdDistance,
	gapTo = obstacles.gapTo,
	verbose = studioTools,
	isTracing = function(): boolean
		return hitTrace
	end,
})

-- Server view (ADR 0003): ground rays ignore every ball and every character.
local function refreshGroundFilter()
	local excluded: { Instance } = { ballsFolder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	groundParams.FilterDescendantsInstances = excluded
end

local function assignOwner(state: BallState)
	local part = state.part
	if part:IsDescendantOf(workspace) and part:CanSetNetworkOwnership() then
		part:SetNetworkOwner(state.player)
	end
end

local function publish(state: BallState)
	attributes.publish(state, os.clock(), true)
end

local function createPart(state: BallState, diameter: number, position: Vector3): Part
	local part = ballPart.create(state.player, diameter, position, ballsFolder)
	part:SetAttribute(BallConfig.RecoveriesAttribute, state.recoveries)
	state.sentPart = {}
	return part
end

-- Where the ball goes on spawn, respawn and every recovery (ADR 0002 "Recovery").
local recovery = Recovery.new({
	config = BallConfig,
	recoveryRules = recoveryRules,
	safeSpot = SafeSpot.new({
		config = BallConfig,
		recoveryRules = recoveryRules,
		obstacleRules = obstacleRules,
		growthRules = rules,
		holdDistance = core.holdDistance,
		fallback = ballPart.spawnPosition,
		groundParams = groundParams,
	}),
	visualDiameter = core.visualDiameter,
	createPart = createPart,
	publish = publish,
	assignOwner = assignOwner,
	verbose = studioTools,
})
local recover = recovery.recover

-- Applies the optics of the current zone and fraction to the part. `force` skips the step
-- check (zone change, Studio switch).
local function applyOptics(state: BallState, force: boolean)
	local part = state.part
	if not part.Parent then
		return
	end
	local target = core.visualDiameter(state.zone, state.fraction)
	local current = part.Size.X
	if not force and not core.shouldResize(current, target, state.fraction) then
		return
	end
	if math.abs(target - current) > 1e-6 then
		-- Move the centre by the change in radius so the bottom stays on the ground instead of
		-- the solver pushing a penetrating ball out (seen as a hop or jitter).
		local cframe = part.CFrame
		part.Size = Vector3.one * target
		part.CFrame = cframe + Vector3.new(0, (target - current) / 2, 0)
		-- Re-assert ownership after the server-side move so the client keeps simulating it.
		assignOwner(state)
	end
	publish(state)
end

local ballStep = BallStep.new({
	config = BallConfig,
	core = core,
	rules = rules,
	obstacleRules = obstacleRules,
	recoveryRules = recoveryRules,
	obstacles = obstacles,
	afterHit = afterHit,
	modifiers = modifiers,
	surfaces = SurfaceService,
	attributes = attributes,
	groundParams = groundParams,
	isPaused = function(): boolean
		return growthPaused
	end,
	recover = recover,
	updatePark = recovery.updatePark,
	applyOptics = applyOptics,
})

local function spawnBall(player: Player, root: BasePart, humanoid: Humanoid?)
	local state = BallStep.newState(player, root, humanoid, BallConfig.DefaultZone, SurfaceService.newTrack())
	-- The state has no part yet, so placing it creates one.
	recovery.place(state, root)
	states[player] = state
end

local function onPlayerAdded(player: Player)
	local function onCharacter(character: Model)
		local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		local foundHumanoid = character:WaitForChild("Humanoid", 10)
		if not root or player.Parent == nil or player.Character ~= character then
			return
		end
		local humanoid = if foundHumanoid and foundHumanoid:IsA("Humanoid") then foundHumanoid else nil
		refreshGroundFilter()
		local state = states[player]
		if state then
			state.root = root
			state.humanoid = humanoid
			recovery.place(state, root)
		else
			spawnBall(player, root, humanoid)
		end
	end

	player.CharacterAdded:Connect(onCharacter)
	player.CharacterRemoving:Connect(function()
		local state = states[player]
		if state then
			state.root = nil
			state.humanoid = nil
		end
		task.defer(refreshGroundFilter)
	end)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local state = states[player]
	if state then
		states[player] = nil
		state.part:Destroy()
	end
	task.defer(refreshGroundFilter)
end

local function setUpCollisions(): (boolean, string)
	local physics = CollisionSetup.fromPhysicsService(PhysicsService)
	CollisionSetup.apply(physics, BallConfig.CollisionGroups, BallConfig.CollisionRules)
	return CollisionSetup.check(physics, BallConfig.CollisionRules)
end

local function setZone(state: BallState, zone: number)
	state.zone = zone
	applyOptics(state, true)
end

local function setFraction(state: BallState, fraction: number)
	state.fraction = fraction
	-- A new measurement of the time to the maximum starts from here.
	state.growthStartedAt = nil
	state.measuredTimeToMax = nil
	applyOptics(state, true)
end

local function setUpStudio()
	local placeBehind = PlaceBehind.new({
		config = BallConfig,
		obstacleRules = obstacleRules,
		recoveryRules = recoveryRules,
		growthRules = rules,
		holdDistance = core.holdDistance,
		groundParams = groundParams,
		obstacles = function(): { Instance }
			return CollectionService:GetTagged(BallConfig.ObstacleTag)
		end,
		moveTo = recovery.moveTo,
	})
	local runAtObstacle = RunAtObstacle.new({
		config = BallConfig,
		obstacleRules = obstacleRules,
		recoveryRules = recoveryRules,
		holdDistance = core.holdDistance,
		groundParams = groundParams,
		obstacles = function(): { Instance }
			return CollectionService:GetTagged(BallConfig.ObstacleTag)
		end,
		unitOf = obstacles.unitOf,
		moveTo = recovery.moveTo,
		clearDistance = PlaceBehind.clearDistance,
	})
	local placeOnObstacle = PlaceOnObstacle.new({
		config = BallConfig,
		obstacleRules = obstacleRules,
		recoveryRules = recoveryRules,
		holdDistance = core.holdDistance,
		groundParams = groundParams,
		knockedOut = obstacles.knockedOut,
		moveTo = recovery.moveTo,
	})
	StudioSwitches.bind(ServerScriptService, {
		targets = function(targetUserId: number): { any }
			local result = {}
			for player, state in states do
				if targetUserId == 0 or player.UserId == targetUserId then
					table.insert(result, state)
				end
			end
			return result
		end,
		isZone = Formulas.Zones.isZone,
		isFraction = core.isFraction,
		zoneCount = ZonesConfig.ZoneCount,
		setZone = setZone,
		setFraction = setFraction,
		recover = function(state: BallState)
			if state.root and state.root.Parent then
				recover(state, state.root, "switch")
			end
		end,
		setPaused = function(paused: boolean)
			growthPaused = paused
		end,
		simulateCollision = function(state: BallState)
			ballStep.applyCollision(state, os.clock())
			applyOptics(state, true)
		end,
		moveCharacterAway = function(state: BallState, studs: number)
			local root = state.root
			if not root or not root.Parent then
				return
			end
			local away = root.Position - state.part.Position
			local direction = Vector3.new(away.X, 0, away.Z)
			if direction.Magnitude < 1e-3 then
				direction = Vector3.new(0, 0, 1)
			end
			root.CFrame = root.CFrame + direction.Unit * studs
		end,
		placeBehindObstacle = placeBehind,
		runAtObstacle = runAtObstacle,
		placeOnObstacle = placeOnObstacle,
		setHitTrace = function(enabled: boolean)
			hitTrace = enabled
		end,
		clearTrack = function(state: BallState)
			state.track.clear()
		end,
		-- #236 (ADR 0024): the client display reads these; nothing here changes the ball.
		setReducedEffects = function(state: BallState, enabled: boolean)
			state.player:SetAttribute(BallTrailConfig.ReducedEffectsAttribute, enabled)
		end,
		respawn = function(state: BallState)
			state.player:LoadCharacter()
		end,
		setTestGeometry = function(enabled: boolean): string
			if enabled then
				return TestGeometry.create(workspace)
			end
			TestGeometry.remove(workspace)
			return "removed"
		end,
		setTrailTestGeometry = function(state: BallState?, enabled: boolean): string
			local map = workspace:FindFirstChild(MapConfig.FolderName)
			if not enabled then
				TrailTestGeometry.remove(map, MapConfig.TrailTest)
				return "removed"
			end
			local root = if state then state.root else nil
			if map == nil or state == nil or root == nil or root.Parent == nil then
				return "not built: needs Workspace.Map and a living target character"
			end
			local layout = MapConfig.TrailTest
			local line, start = TrailTestGeometry.create(map, layout, groundParams)
			-- Like a zone move (ADR 0014): stream in, then character and ball to the start.
			local player = state.player
			task.spawn(function()
				pcall(function()
					player:RequestStreamAroundAsync(start.Position, layout.StreamTimeout)
				end)
				local character = player.Character
				if character and state.root and state.root.Parent == character then
					character:PivotTo(start + Vector3.new(0, 3, 0))
					recovery.place(state, state.root)
				end
			end)
			return `{line}; moving {player.Name} to the start`
		end,
		describe = function(state: BallState): string
			local fraction = string.format("%.3f", state.fraction)
			local diameter = string.format("%.2f", state.part.Size.X)
			local metres = string.format("%.2f", rules.sizeMetres(state.zone, state.fraction))
			return `{state.player.Name} zone={state.zone} fraction={fraction} diameter={diameter} metres={metres}`
		end,
	})
end

function BallService.Start()
	if started then
		return
	end
	started = true

	assert(ZonesConfig.VisualCap <= MAX_PART_SIZE, "Config.Zones.VisualCap exceeds the Roblox part size limit")
	assert(Formulas.Zones.isZone(BallConfig.DefaultZone), "Config.Ball.DefaultZone must be a valid zone")
	-- The ball moves at the character's walk speed, so the base speed must be fully counted.
	assert(
		BallConfig.WalkSpeed < BallConfig.MaxCountedSpeed,
		"Config.Ball.WalkSpeed must be below MaxCountedSpeed, or base pushing would not grow the ball fully"
	)
	assert(BallConfig.HoldGap > 0, "Config.Ball.HoldGap must be positive")
	-- Growth is checked at the hold distance, so the range has to include it.
	assert(BallConfig.GrowthRange > BallConfig.HoldGap, "Config.Ball.GrowthRange must be above HoldGap")

	local collisionsOk, collisionText = setUpCollisions()
	if not collisionsOk then
		warn(`[BallService] collision rules do not hold: {collisionText}`)
	end

	local folder = Instance.new("Folder")
	folder.Name = BallConfig.FolderName
	folder.Parent = workspace
	ballsFolder = folder
	refreshGroundFilter()
	obstacles.start(folder)

	if studioTools then
		setUpStudio()
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator < BallConfig.SampleInterval then
			return
		end
		accumulator = 0
		local now = os.clock()
		for _, state in states do
			ballStep.update(state, now)
		end
	end)

	print(
		`[BallService] started collisions={if collisionsOk then "ok" else "FAILED"} {collisionText} studioSwitches={studioTools}`
	)
end

-- Sets the zone and keeps the size fraction (the ball resizes to the same share of the new
-- zone). Used by the BallSetZone switch (ADR 0002). Returns false for an unknown player or an
-- invalid zone. Gameplay zone changes use EnterZone.
function BallService.SetZone(player: Player, zone: number): boolean
	local state = states[player]
	if state == nil or not Formulas.Zones.isZone(zone) then
		return false
	end
	setZone(state, zone)
	return true
end

-- ZoneService (#39, ADR 0014): the player is now in `zone`. The ball keeps its size in metres
-- (concept 7.6, decision 2026-10-08) and grows on to the new zone's maximum; in a lower zone it
-- is capped at that zone's maximum (GrowthRules.carryFraction). Returns false for an unknown
-- player or an invalid zone.
function BallService.EnterZone(player: Player, zone: number): boolean
	local state = states[player]
	if state == nil or not Formulas.Zones.isZone(zone) then
		return false
	end
	if state.zone == zone then
		return true
	end
	state.fraction = rules.carryFraction(state.zone, state.fraction, zone)
	state.zone = zone
	-- A new measurement of the time to the maximum starts in the new zone.
	state.growthStartedAt = nil
	state.measuredTimeToMax = nil
	applyOptics(state, true)
	return true
end

-- ZoneService (#39): the server moved the character (zone start, zone teleport); put the ball in
-- front of it again, not counted as a recovery. False while BallService has not bound this
-- character yet: its own CharacterAdded handler then places the ball at the moved character.
function BallService.PlaceAtCharacter(player: Player): boolean
	local state = states[player]
	local character = player.Character
	local root = state and state.root
	if state == nil or root == nil or character == nil or root.Parent ~= character then
		return false
	end
	recovery.place(state, root)
	return true
end

function BallService.GetZone(player: Player): number?
	local state = states[player]
	return if state then state.zone else nil
end

-- Size fraction 0..1 within the current zone, decided here.
function BallService.GetSizeFraction(player: Player): number?
	local state = states[player]
	return if state then state.fraction else nil
end

-- Real size in metres (concept 7.4), the value selling (7.5) reads.
function BallService.GetSizeMetres(player: Player): number?
	local state = states[player]
	return if state then rules.sizeMetres(state.zone, state.fraction) else nil
end

-- For selling (#38, ADR 0012): the ball part as the server sees it, nil without a ball.
function BallService.GetBallPart(player: Player): BasePart?
	local state = states[player]
	return if state and state.part.Parent then state.part else nil
end

-- Whether the owner's living character is at the ball: the growth range of 7.4.
function BallService.IsHeld(player: Player): boolean
	local state = states[player]
	local root = state and state.root
	local humanoid = state and state.humanoid
	if not state or not root or not root.Parent or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local offset = root.Position - state.part.Position
	return rules.inGrowthRange(Vector3.new(offset.X, 0, offset.Z).Magnitude, offset.Y, state.part.Size.X)
end

-- Shrinks the ball to the start size of its zone (after a sale, 7.5). False without a ball.
function BallService.ResetSize(player: Player): boolean
	local state = states[player]
	if state == nil then
		return false
	end
	setFraction(state, 0)
	return true
end

return BallService
