--!strict
-- Finds the obstacles a ball touches and knocks small ones over (concept 7.4, ADR 0002).
-- Roblox-facing; the rules are in ObstacleRules and KnockOverUnits.
--
-- The server measures the contact itself from the replicated ball position. Touched on a
-- client-owned part is reported by that client, and an exploiting owner could leave it out.

local CollectionService = game:GetService("CollectionService")

local KnockOverUnits = require(script.Parent:WaitForChild("KnockOverUnits"))
local ObstacleRules = require(script.Parent:WaitForChild("ObstacleRules"))

export type Obstacles = {
	start: (ballsFolder: Instance) -> (),
	contactsAt: (position: Vector3, radius: number) -> { ObstacleRules.Contact },
	-- Gap in studs between a ball's surface and the obstacle's box; nil once it is out of the
	-- world (knocked over, alone or with its template, or destroyed). For the same-hit memory (#97).
	gapTo: (obstacle: BasePart, position: Vector3, radius: number) -> number?,
	-- Takes the box's unit (its template Model, or the box alone) out of the world. False when
	-- that unit is already out, so the caller counts one knock-over per unit (#166).
	knockOver: (obstacle: BasePart) -> boolean,
	-- What a knock-over of this box takes out (KnockOverUnits.unitOf).
	unitOf: (obstacle: BasePart) -> Instance,
	-- Units out of the world now, with the boxes that must be clear for their return. For the
	-- Studio switch BallPlaceOnObstacle (#166), which needs them while GetTagged cannot see them.
	knockedOut: () -> { KnockedOut },
}

export type KnockedOut = {
	unit: Instance,
	name: string,
	boxes: { BasePart },
}

local ObstaclesModule = {}

function ObstaclesModule.new(config: any, rules: ObstacleRules.ObstacleRules, verbose: boolean): Obstacles
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include
	local tracked: { Instance } = {}
	local knockedOver = KnockOverUnits.newTracker()
	local knockedBox: { [Instance]: BasePart } = {} -- unit -> the box that was hit, while out
	local balls: Instance

	local tree: KnockOverUnits.Tree = {
		parentOf = function(node: any): any?
			return (node :: Instance).Parent
		end,
		isTemplate = function(node: any): boolean
			return node:IsA("Model") and not node:IsA("WorldRoot")
		end,
		-- HasTag, not GetTagged: a template that is out of the world is not in GetTagged.
		boxesIn = function(unit: any): { any }
			local boxes = {}
			for _, descendant in (unit :: Instance):GetDescendants() do
				if descendant:IsA("BasePart") and descendant:HasTag(config.ObstacleTag) then
					table.insert(boxes, descendant)
				end
			end
			return boxes
		end,
	}

	local function unitOf(obstacle: BasePart): Instance
		return KnockOverUnits.unitOf(tree, obstacle)
	end

	local function refreshFilter()
		tracked = CollectionService:GetTagged(config.ObstacleTag)
		overlapParams.FilterDescendantsInstances = tracked
	end

	local function boxDistance(obstacle: BasePart, position: Vector3): number
		local localPoint = obstacle.CFrame:PointToObjectSpace(position)
		local half = obstacle.Size / 2
		return rules.boxDistance(localPoint.X, localPoint.Y, localPoint.Z, half.X, half.Y, half.Z)
	end

	local function touches(obstacle: BasePart, position: Vector3, radius: number): boolean
		return rules.isTouching(boxDistance(obstacle, position), radius)
	end

	local function gapTo(obstacle: BasePart, position: Vector3, radius: number): number?
		if not obstacle:IsDescendantOf(workspace) then
			return nil
		end
		return boxDistance(obstacle, position) - radius
	end

	local function contactsAt(position: Vector3, radius: number): { ObstacleRules.Contact }
		local found: { ObstacleRules.Contact } = {}
		if #tracked == 0 then
			return found
		end
		local reach = radius + config.CollisionContactMargin
		for _, part in workspace:GetPartBoundsInRadius(position, reach, overlapParams) do
			if touches(part, position, radius) then
				table.insert(found, {
					obstacle = part,
					knockOverSize = part:GetAttribute(config.KnockOverSizeAttribute),
					unit = unitOf(part),
				})
			end
		end
		return found
	end

	-- A returning obstacle must not appear inside a ball: the solver would throw the ball out
	-- and the ball would count it as a fresh collision. Every box of a template counts.
	local function isBallAt(boxes: { any }): boolean
		for _, ball in balls:GetChildren() do
			if not ball:IsA("BasePart") then
				continue
			end
			for _, box in boxes do
				if touches(box, ball.Position, ball.Size.X / 2) then
					return true
				end
			end
		end
		return false
	end

	local function bringBack(unit: Instance, box: BasePart, parent: Instance, waiting: boolean?)
		if parent.Parent == nil then
			knockedOver.release(unit)
			knockedBox[unit] = nil
			return
		end
		if isBallAt(KnockOverUnits.boxesToClear(tree, unit, box)) then
			-- Logged once per wait, not every retry, so the playtest sees the retry path.
			if verbose and not waiting then
				print(`[BallService] obstacle {unit.Name} waits, a ball is where it returns`)
			end
			task.delay(config.KnockOverRetryInterval, bringBack, unit, box, parent, true)
			return
		end
		knockedOver.release(unit)
		knockedBox[unit] = nil
		unit.Parent = parent
		if verbose then
			print(`[BallService] obstacle {unit.Name} is back`)
		end
	end

	-- Taken out of the world for every player, with its template, and kept for its return.
	-- Tags, attributes and the template's PrimaryPart stay on the instances while they are out.
	local function knockOver(obstacle: BasePart): boolean
		local unit = unitOf(obstacle)
		local parent = unit.Parent
		if parent == nil or not knockedOver.take(unit) then
			return false
		end
		knockedBox[unit] = obstacle
		unit.Parent = nil
		task.delay(config.KnockOverRespawn, bringBack, unit, obstacle, parent)
		if verbose then
			local box = if unit == obstacle then "" else ` (box {obstacle.Name})`
			print(`[BallService] obstacle {unit.Name} knocked over{box}, back in {config.KnockOverRespawn} s`)
		end
		return true
	end

	local function knockedOut(): { KnockedOut }
		local list: { KnockedOut } = {}
		for unit, box in knockedBox do
			local boxes = {}
			for _, part in KnockOverUnits.boxesToClear(tree, unit, box) do
				table.insert(boxes, part :: BasePart)
			end
			table.insert(list, { unit = unit, name = unit.Name, boxes = boxes })
		end
		return list
	end

	local function start(ballsFolder: Instance)
		balls = ballsFolder
		CollectionService:GetInstanceAddedSignal(config.ObstacleTag):Connect(refreshFilter)
		CollectionService:GetInstanceRemovedSignal(config.ObstacleTag):Connect(refreshFilter)
		refreshFilter()
	end

	return table.freeze({
		start = start,
		contactsAt = contactsAt,
		gapTo = gapTo,
		knockOver = knockOver,
		unitOf = unitOf,
		knockedOut = knockedOut,
	})
end

return table.freeze(ObstaclesModule)
