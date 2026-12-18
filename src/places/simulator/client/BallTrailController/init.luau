--!strict
-- BallTrailController (Simulator only, concept 7.4, issue #236, ADR 0024): the visible track
-- behind the own ball and the snow dust at every ball. Display only: it reads positions, sizes
-- and CollectionService tags this client already has, decides nothing and sends nothing.
-- Track: only the own ball (Q1). Every SampleInterval its contact point goes through the shared
-- TrackGrid with the server's rule (TrackPath); cells that grid marks are drawn (TrackPieces) for
-- at most TrackRegrowTime, and every frame a head piece runs from there to just behind the ball.
-- Dust: every ball rolling on snow, weaker on other players' balls (Q2), within a particle
-- budget (DustEmitters). The local Player attribute ReducedEffects (bool) reduces both.
-- Neither appears on the square floor (owner decision, #246 AC3; GroundProbe, shared/SquareFloor).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local BallConfig = require(ConfigFolder:WaitForChild("Ball")) :: any
local MapConfig = require(ConfigFolder:WaitForChild("Map")) :: any
local TrailConfig = require(ConfigFolder:WaitForChild("BallTrail")) :: any
local TrackGrid = require(Shared:WaitForChild("TrackGrid"))

local DustEmitters = require(script:WaitForChild("DustEmitters"))
local GroundProbe = require(script:WaitForChild("GroundProbe"))
local TrackCheck = require(script:WaitForChild("TrackCheck"))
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
	surface: string, -- what the dust sees: the surface tag, or FLOOR on the square floor
	groundY: number?, -- ground height under the ball at the last sample (the dust sits on it)
	emitter: DustEmitters.Emitter?,
	dust: number,
	glitter: number,
}

local AIR = "Air"
local FLOOR = "SquareFloor" -- not a surface tag: no growth surface, so no dust (TrailRules)
local DUST_OFF = "Off"
local NAMES = TrailConfig.DiagnosticAttributes

local localPlayer = Players.LocalPlayer
local studioTools = RunService:IsStudio() and game.PlaceId == 0
local rules = TrailRules.new(TrailConfig, BallConfig)
local path = TrackPath.new(TrackGrid.new(BallConfig), TrailConfig, BallConfig, rules.isJump)
local emitters = DustEmitters.new(TrailConfig, rules, 1 + TrailConfig.DustMaxForeignBalls)
local check = TrackCheck.new(rules.checkSettleTime())

local BallTrailController = {}

local started = false
local ground: GroundProbe.GroundProbe
local pieces: TrackPieces.TrackPieces
local views: { [BasePart]: BallView } = {}
local ownView: BallView? = nil
local reduced = false
local sent: { [string]: any } = {}
local foreign: { BallView } = {}
local headLength = 0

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
	local surface, hit, onFloor = ground.probe(part)
	view.surface = if onFloor then FLOOR else surface
	view.groundY = if hit then hit.Position.Y else nil
	local position = part.Position
	local diameter = part.Size.X
	local normal = if hit then hit.Normal else Vector3.yAxis
	local width = rules.trackWidth(diameter)
	local onTrack = path.sample({
		x = position.X,
		y = if hit then hit.Position.Y else position.Y - diameter / 2,
		z = position.Z,
		nx = normal.X,
		ny = normal.Y,
		nz = normal.Z,
		now = now,
		-- The grid gets the server's surface: since #246 the floor is no snow there either.
		onSnow = rules.isSnow(surface) and not onFloor,
		draw = not onFloor,
		width = width,
	})
	diagnose(NAMES.Surface, surface)
	diagnose(NAMES.OnFloor, onFloor)
	diagnose(NAMES.OnTrack, onTrack)
	diagnose(NAMES.Width, round(width, 2))
	-- AC3 check: growth the client sees while the ball sits on visible track (TrackCheck).
	local onVisible = path.onVisibleTrack(now)
	check.sample(now, onVisible)
	local counts = check.counts()
	diagnose(NAMES.OnVisible, onVisible)
	diagnose(NAMES.OnTrackSamples, counts.onTrackSamples)
	diagnose(NAMES.GrewOnTrack, counts.grewOnTrack)
	diagnose(NAMES.GrewOffTrack, counts.grewOffTrack)
end

local function syncTrack(now: number)
	local cap = rules.pieceCap(reduced)
	path.prune(now, cap, pieces.release)
	local stats = pieces.sync(path, now, cap)
	diagnose(NAMES.Pieces, stats.visible)
	diagnose(NAMES.Stored, #path.pieces())
	diagnose(NAMES.Parts, pieces.created())
	diagnose(NAMES.OldestAge, round(stats.oldestAge, 1))
	diagnose(NAMES.Longest, round(stats.longest, 2))
	diagnose(NAMES.Breaks, path.breaks())
	diagnose(NAMES.Laid, path.laid())
	diagnose(NAMES.MaxPieces, cap)
	diagnose(NAMES.Reduced, reduced)
	diagnose(NAMES.Floors, ground.floorCount())
	diagnose(NAMES.Head, round(headLength, 1))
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
		local surface, hit, onFloor = ground.probe(view.part)
		view.surface = if onFloor then FLOOR else surface
		view.groundY = if hit then hit.Position.Y else nil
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

-- Every frame: the head follows the own ball (on snow, off the floor), and the emitters follow
-- their ball, just above the ground behind it.
local function frame()
	local own = ownView
	local head = nil
	if own and own.part.Parent then
		local part = own.part
		local surface, hit, onFloor = ground.probe(part)
		if hit and rules.isSnow(surface) and not onFloor then
			local diameter, position = part.Size.X, part.Position
			local gap = rules.headGap(diameter)
			head = path.head(position.X, hit.Position.Y, position.Z, gap, TrailConfig.TrackHeadMaxLength)
			if head then
				head.nx, head.ny, head.nz = hit.Normal.X, hit.Normal.Y, hit.Normal.Z
				head.width = rules.trackWidth(diameter)
			end
		end
	end
	headLength = pieces.drawHead(head)

	for part, view in views do
		local emitter = view.emitter
		if emitter and part.Parent then
			local diameter = part.Size.X
			local behind = diameter * TrailConfig.DustBehindPerDiameter
			local position = part.Position
			local y = (view.groundY or position.Y - diameter / 2) + rules.dustLift(diameter)
			emitters.place(emitter, Vector3.new(position.X - view.dirX * behind, y, position.Z - view.dirZ * behind))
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
		groundY = nil,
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
	check.reset()
	local function onServerMove()
		if ownView == view then
			path.breakPath()
			check.reset()
		end
	end
	child:GetAttributeChangedSignal(BallConfig.RecoveriesAttribute):Connect(onServerMove)
	child:GetAttributeChangedSignal(BallConfig.PlacementsAttribute):Connect(onServerMove)
	if studioTools then
		-- AC3 check: the replicated size of the own ball (TrackCheck counts its increases).
		local fractionName = BallConfig.SizeFractionAttribute
		check.size(child:GetAttribute(fractionName))
		child:GetAttributeChangedSignal(fractionName):Connect(function()
			if ownView == view then
				check.size(child:GetAttribute(fractionName))
			end
		end)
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

	-- Client-made, so it never replicates; the pieces in it are only this player's (Q1).
	local folder = Instance.new("Folder")
	folder.Name = TrailConfig.TrackFolderName
	folder.Parent = workspace
	pieces = TrackPieces.new(folder, TrailConfig, BallConfig.CollisionGroups.Balls)

	local ballsFolder = workspace:WaitForChild(BallConfig.FolderName)
	ground = GroundProbe.new(ballsFolder, folder, rules, MapConfig)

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
	RunService.RenderStepped:Connect(frame)

	print(
		`[BallTrailController] started ownBall={ownView ~= nil} maxPieces={TrailConfig.TrackMaxPieces} maxParticles={TrailConfig.DustMaxParticles} reduced={reduced} studioDiagnostics={studioTools}`
	)
end

return BallTrailController
