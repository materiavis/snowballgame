--!strict
-- BallTrailController (Simulator only, concept 7.4, issue #236, ADR 0019): the visible track
-- behind the own ball and the snow dust at every ball. Display only: it reads positions, sizes
-- and CollectionService tags this client already has, decides nothing and sends nothing.
--
-- Track: only the own ball (owner decision Q1). Every Config.Ball.SampleInterval the own ball's
-- contact point goes through the shared TrackGrid with the server's rule (TrackPath), and only
-- cells that grid marks as track are drawn (TrackPieces), for at most TrackRegrowTime.
-- Dust: every ball rolling on snow, weaker on other players' balls (owner decision Q2), within a
-- particle budget (DustEmitters). The local Player attribute ReducedEffects (bool) reduces both.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local BallConfig = require(ConfigFolder:WaitForChild("Ball")) :: any
local TrailConfig = require(ConfigFolder:WaitForChild("BallTrail")) :: any
local TrackGrid = require(Shared:WaitForChild("TrackGrid"))

local DustEmitters = require(script:WaitForChild("DustEmitters"))
local TrackPath = require(script:WaitForChild("TrackPath"))
local TrackPieces = require(script:WaitForChild("TrackPieces"))
local TrailRules = require(script:WaitForChild("TrailRules"))

type BallView = {
	part: BasePart,
	own: boolean,
	lastX: number?,
	lastZ: number,
	lastAt: number,
	speed: number,
	dirX: number, -- last rolling direction on the ground plane, for the dust spot behind the ball
	dirZ: number,
	surface: string,
	emitter: DustEmitters.Emitter?,
	dust: number,
	glitter: number,
}

local AIR = "Air"
local DUST_OFF = "Off"
local NAMES = TrailConfig.DiagnosticAttributes

local localPlayer = Players.LocalPlayer
local studioTools = RunService:IsStudio() and game.PlaceId == 0
local rules = TrailRules.new(TrailConfig, BallConfig)
local path = TrackPath.new(TrackGrid.new(BallConfig), TrailConfig, BallConfig, rules.isJump)
local emitters = DustEmitters.new(TrailConfig, rules, 1 + TrailConfig.DustMaxForeignBalls)
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude

local BallTrailController = {}

local started = false
local ballsFolder: Instance
local pieces: TrackPieces.TrackPieces
local views: { [BasePart]: BallView } = {}
local ownView: BallView? = nil
local reduced = false
local sent: { [string]: any } = {}
local foreign: { BallView } = {}

-- Studio diagnostics: written only when the value changed.
local function diagnose(name: string, value: any)
	if studioTools and sent[name] ~= value then
		sent[name] = value
		localPlayer:SetAttribute(name, value)
	end
end

local function round(value: number, places: number): number
	local scale = 10 ^ places
	return math.floor(value * scale + 0.5) / scale
end

-- Same view as the server's ground ray (ADR 0003): every ball and every character is ignored.
local function refreshGroundFilter()
	local excluded: { Instance } = { ballsFolder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	groundParams.FilterDescendantsInstances = excluded
end

local function groundUnder(part: BasePart): (string, RaycastResult?)
	local length = rules.groundRayLength(part.Size.X)
	local hit = workspace:Raycast(part.Position, Vector3.new(0, -length, 0), groundParams)
	if hit == nil then
		return AIR, nil
	end
	local instance = hit.Instance
	return rules.classify(function(tag: string): boolean
		return CollectionService:HasTag(instance, tag)
	end), hit
end

-- Horizontal speed over the last sample. A server move counts as standing, not as rolling.
local function measure(view: BallView, now: number)
	local position = view.part.Position
	local lastX = view.lastX
	if lastX ~= nil then
		local dx, dz = position.X - lastX, position.Z - view.lastZ
		local distance = math.sqrt(dx * dx + dz * dz)
		local elapsed = now - view.lastAt
		view.speed = if elapsed > 0 and not rules.isJump(distance, elapsed) then distance / elapsed else 0
		if distance > 1e-3 then
			view.dirX, view.dirZ = dx / distance, dz / distance
		end
	end
	view.lastX, view.lastZ, view.lastAt = position.X, position.Z, now
end

local function sampleOwn(view: BallView, now: number)
	local part = view.part
	local surface, hit = groundUnder(part)
	view.surface = surface
	local position = part.Position
	local diameter = part.Size.X
	local ground = if hit then hit.Position.Y else position.Y - diameter / 2
	local normal = if hit then hit.Normal else Vector3.yAxis
	path.sample({
		x = position.X,
		y = ground,
		z = position.Z,
		nx = normal.X,
		ny = normal.Y,
		nz = normal.Z,
		now = now,
		onSnow = rules.isSnow(surface),
		width = rules.trackWidth(diameter),
	})
	diagnose(NAMES.Surface, surface)
	diagnose(NAMES.Width, round(rules.trackWidth(diameter), 2))
end

local function syncTrack(now: number)
	local cap = rules.pieceCap(reduced)
	path.prune(now, cap, pieces.release)
	local stats = pieces.sync(path, now, cap)
	diagnose(NAMES.Pieces, stats.visible)
	diagnose(NAMES.Stored, #path.pieces())
	diagnose(NAMES.OldestAge, round(stats.oldestAge, 1))
	diagnose(NAMES.Longest, round(stats.longest, 2))
	diagnose(NAMES.Breaks, path.breaks())
	diagnose(NAMES.MaxPieces, cap)
	diagnose(NAMES.Reduced, reduced)
end

local function applyDust(view: BallView, dust: number, glitter: number)
	view.dust, view.glitter = dust, glitter
	local emitter = view.emitter
	if emitter == nil and dust + glitter > 0 then
		emitter = emitters.acquire()
		view.emitter = emitter
	end
	if emitter then
		emitters.setDiameter(emitter, view.part.Size.X)
		emitters.setRates(emitter, dust, glitter)
		-- Other balls give their emitter back as soon as they stop; the own ball keeps it.
		if dust + glitter <= 0 and not view.own then
			emitters.release(emitter)
			view.emitter = nil
		end
	end
end

-- Other balls near the camera, nearest first, at most DustMaxForeignBalls.
local function nearForeign(): { BallView }
	table.clear(foreign)
	local camera = workspace.CurrentCamera
	local origin = if camera then camera.CFrame.Position else Vector3.zero
	for part, view in views do
		if not view.own and part.Parent then
			if (part.Position - origin).Magnitude <= TrailConfig.DustForeignRange then
				table.insert(foreign, view)
			else
				applyDust(view, 0, 0)
			end
		end
	end
	table.sort(foreign, function(a: BallView, b: BallView): boolean
		return (a.part.Position - origin).Magnitude < (b.part.Position - origin).Magnitude
	end)
	for index = #foreign, TrailConfig.DustMaxForeignBalls + 1, -1 do
		applyDust(foreign[index], 0, 0)
		foreign[index] = nil
	end
	return foreign
end

local function sampleDust(now: number)
	local budget = TrailConfig.DustMaxParticles
	local own = ownView
	local used = 0
	if own and own.part.Parent then
		measure(own, now)
		local dust, glitter = rules.dustRates(own.surface, own.speed, true, reduced)
		local scale = rules.budgetScale(rules.particles(dust, glitter), budget)
		applyDust(own, dust * scale, glitter * scale)
		used = rules.particles(own.dust, own.glitter)
		diagnose(NAMES.DustState, if own.dust <= 0 then DUST_OFF else own.surface)
		diagnose(NAMES.DustRate, round(own.dust, 1))
		diagnose(NAMES.GlitterRate, round(own.glitter, 1))
		diagnose(NAMES.DustSize, round(rules.dustSize(own.part.Size.X), 2))
	end

	local wanted = 0
	local near = nearForeign()
	for _, view in near do
		measure(view, now)
		view.surface = groundUnder(view.part)
		view.dust, view.glitter = rules.dustRates(view.surface, view.speed, false, reduced)
		wanted += rules.particles(view.dust, view.glitter)
	end
	local scale = rules.budgetScale(wanted, budget - used)
	local emitting, foreignRate = 0, 0
	for _, view in near do
		applyDust(view, view.dust * scale, view.glitter * scale)
		if view.dust > 0 then
			emitting += 1
			foreignRate += view.dust
		end
		used += rules.particles(view.dust, view.glitter)
	end
	diagnose(NAMES.ForeignEmitting, emitting)
	diagnose(NAMES.ForeignRate, round(foreignRate, 1))
	diagnose(NAMES.Particles, round(used, 1))
end

local function sample()
	local now = os.clock()
	local own = ownView
	if own and own.part.Parent then
		sampleOwn(own, now)
	end
	syncTrack(now)
	diagnose(NAMES.Cells, path.cellCount())
	sampleDust(now)
end

-- Every frame: the emitters follow their ball, on the ground just behind it.
local function placeEmitters()
	for part, view in views do
		local emitter = view.emitter
		if emitter and part.Parent then
			local diameter = part.Size.X
			local behind = diameter * TrailConfig.DustBehindPerDiameter
			local position = part.Position
			emitters.place(
				emitter,
				Vector3.new(position.X - view.dirX * behind, position.Y - diameter / 2, position.Z - view.dirZ * behind)
			)
		end
	end
end

local function onBallAdded(child: Instance)
	if not child:IsA("BasePart") or views[child] then
		return
	end
	local own = child:GetAttribute(BallConfig.OwnerAttribute) == localPlayer.UserId
	local view: BallView = {
		part = child,
		own = own,
		lastX = nil,
		lastZ = 0,
		lastAt = 0,
		speed = 0,
		dirX = 0,
		dirZ = 1,
		surface = AIR,
		emitter = nil,
		dust = 0,
		glitter = 0,
	}
	views[child] = view
	if not own then
		return
	end
	ownView = view
	-- A new part, a respawn, a recovery or a zone teleport: the server moved the ball, so the
	-- path breaks there instead of drawing a piece across the map (AC6).
	path.breakPath()
	local function onServerMove()
		if ownView == view then
			path.breakPath()
		end
	end
	child:GetAttributeChangedSignal(BallConfig.RecoveriesAttribute):Connect(onServerMove)
	child:GetAttributeChangedSignal(BallConfig.PlacementsAttribute):Connect(onServerMove)
	if studioTools then
		-- Studio switch BallClearTrack empties the server's grid; follow it, so nothing stays
		-- visible that the server no longer counts as track.
		local cellsName = BallConfig.DiagnosticAttributes.TrackCells
		child:GetAttributeChangedSignal(cellsName):Connect(function()
			if ownView == view and child:GetAttribute(cellsName) == 0 and path.cellCount() > 0 then
				path.clear()
			end
		end)
	end
end

local function onBallRemoved(child: Instance)
	local view = views[child :: BasePart]
	if view == nil then
		return
	end
	views[child :: BasePart] = nil
	if view.emitter then
		emitters.release(view.emitter)
		view.emitter = nil
	end
	if ownView == view then
		ownView = nil
	end
end

local function watchCharacters(player: Player)
	player.CharacterAdded:Connect(refreshGroundFilter)
	player.CharacterRemoving:Connect(function()
		task.defer(refreshGroundFilter)
	end)
end

local function onReducedChanged()
	reduced = localPlayer:GetAttribute(TrailConfig.ReducedEffectsAttribute) == true
end

function BallTrailController.Start()
	if started then
		return
	end
	started = true
	local ok, problem = rules.check()
	if not ok then
		warn(`[BallTrailController] not started: Config.BallTrail {problem}`)
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "BallTrail"
	gui.ResetOnSpawn = false
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	pieces = TrackPieces.new(gui, TrailConfig)

	ballsFolder = workspace:WaitForChild(BallConfig.FolderName)
	for _, player in Players:GetPlayers() do
		watchCharacters(player)
	end
	Players.PlayerAdded:Connect(watchCharacters)
	Players.PlayerRemoving:Connect(function()
		task.defer(refreshGroundFilter)
	end)
	refreshGroundFilter()

	localPlayer:GetAttributeChangedSignal(TrailConfig.ReducedEffectsAttribute):Connect(onReducedChanged)
	onReducedChanged()

	ballsFolder.ChildAdded:Connect(onBallAdded)
	ballsFolder.ChildRemoved:Connect(onBallRemoved)
	for _, child in ballsFolder:GetChildren() do
		onBallAdded(child)
	end

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator < BallConfig.SampleInterval then
			return
		end
		accumulator = 0
		sample()
	end)
	RunService.RenderStepped:Connect(placeEmitters)

	print(
		`[BallTrailController] started ownBall={ownView ~= nil} maxPieces={TrailConfig.TrackMaxPieces} maxParticles={TrailConfig.DustMaxParticles} reduced={reduced} studioDiagnostics={studioTools}`
	)
end

return BallTrailController
