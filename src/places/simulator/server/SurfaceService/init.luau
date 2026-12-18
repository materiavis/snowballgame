--!strict
-- SurfaceService (Simulator only, concept 6.2, 7.4, ADR 0003 D3): what ground a part is, from
-- its CollectionService tags, and one logical track grid per player. Ground is never edited.
--
-- The village square floor (#246, ADR 0024) is look-only: the ground ray passes it and hits the
-- snow below. `surfaceAt` therefore asks the shared square floor rule first (the same rule the
-- client uses for track and dust), so on the plate the ball neither grows nor shrinks and marks
-- no track, without a kit, map-contract or physics change.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local BallConfig = require(Config:WaitForChild("Ball")) :: any
local MapConfig = require(Config:WaitForChild("Map")) :: any
local SquareFloor = require(Shared:WaitForChild("SquareFloor"))
-- Shared since #236: the client shows the own track with the same rule (ADR 0024).
local TrackGrid = require(Shared:WaitForChild("TrackGrid"))

local NO_SURFACE = "None"

local SurfaceService = {}

local started = false
local floors: SquareFloor.Index? = nil

-- Built on first use, so the order in which services start does not matter. Workspace.Map is
-- part of the place file; a place without it has no floor.
local function floorIndex(): SquareFloor.Index?
	if floors == nil then
		local map = workspace:FindFirstChild(MapConfig.FolderName)
		if map then
			floors = SquareFloor.index(map, MapConfig.SquareFloor)
		end
	end
	return floors
end

-- The surface tag of a ground part, or "None" for ground that is no surface at all.
function SurfaceService.classify(instance: Instance?): string
	if instance == nil then
		return NO_SURFACE
	end
	for _, tag in BallConfig.SurfacePriority do
		if CollectionService:HasTag(instance, tag) then
			return tag
		end
	end
	return NO_SURFACE
end

-- The surface under a ground ray hit: Config.Map.SquareFloor.Surface when the contact point lies
-- on a square floor (#246), otherwise the tag surface of the hit part.
function SurfaceService.surfaceAt(hit: RaycastResult): string
	local index = floorIndex()
	if index ~= nil and index.covers(hit.Position) then
		return MapConfig.SquareFloor.Surface
	end
	return SurfaceService.classify(hit.Instance)
end

function SurfaceService.newTrack(): TrackGrid.TrackGrid
	return TrackGrid.new(BallConfig)
end

function SurfaceService.Start()
	if started then
		return
	end
	started = true
	local counts: { string } = {}
	for _, tag in BallConfig.SurfacePriority do
		table.insert(counts, `{tag}={#CollectionService:GetTagged(tag)}`)
	end
	local index = floorIndex()
	table.insert(counts, `squareFloors={if index then index.count() else 0}`)
	print(`[SurfaceService] started {table.concat(counts, " ")}`)
end

return SurfaceService
