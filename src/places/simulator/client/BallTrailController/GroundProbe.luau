--!strict
-- What lies under a ball, for the track and the dust (#236, ADR 0024). The server's view: one
-- ray straight down from the ball's centre with the length of BallStep.groundHit, every ball and
-- every character excluded (ADR 0003), and the surface is the first tag in SurfacePriority on the
-- hit part (SurfaceService.classify). Plus whether the contact point lies on the square floor
-- (shared/SquareFloor), where neither track nor dust is shown. Reads only.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SquareFloor = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SquareFloor"))

export type GroundProbe = {
	-- Surface tag (or "None", or "Air" without ground), the ray hit, and on the square floor.
	probe: (part: BasePart) -> (string, RaycastResult?, boolean),
	floorCount: () -> number,
}

local AIR = "Air"

local GroundProbeModule = {}

function GroundProbeModule.new(ballsFolder: Instance, rules: any, mapConfig: any): GroundProbe
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local floors: SquareFloor.Index? = nil

	local function refresh()
		local excluded: { Instance } = { ballsFolder }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(excluded, player.Character)
			end
		end
		params.FilterDescendantsInstances = excluded
	end

	local function deferRefresh()
		task.defer(refresh)
	end

	local function watch(player: Player)
		player.CharacterAdded:Connect(refresh)
		player.CharacterRemoving:Connect(deferRefresh)
	end

	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(deferRefresh)
	refresh()

	-- Workspace.Map is a Folder, so it replicates at join; its parts may stream in later, and
	-- the index follows them.
	task.spawn(function()
		local map = workspace:WaitForChild(mapConfig.FolderName)
		floors = SquareFloor.index(map, mapConfig.SquareFloor)
	end)

	local function probe(part: BasePart): (string, RaycastResult?, boolean)
		local length = rules.groundRayLength(part.Size.X)
		local hit = workspace:Raycast(part.Position, Vector3.new(0, -length, 0), params)
		if hit == nil then
			return AIR, nil, false
		end
		local instance = hit.Instance
		local surface = rules.classify(function(tag: string): boolean
			return CollectionService:HasTag(instance, tag)
		end)
		local index = floors
		return surface, hit, index ~= nil and index.covers(hit.Position)
	end

	return table.freeze({
		probe = probe,
		floorCount = function(): number
			local index = floors
			return if index then index.count() else 0
		end,
	})
end

return table.freeze(GroundProbeModule)
