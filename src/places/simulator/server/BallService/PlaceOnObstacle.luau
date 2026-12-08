--!strict
-- Studio switch BallPlaceOnObstacle (ADR 0002 "Playtest hooks", issue #166). Puts the target's
-- ball, resting on the ground, on the spot of a knocked-over obstacle, so the playtest can
-- reach "a ball stands where it would return" (AC2) without input: the return then waits and
-- retries every KnockOverRetryInterval for as long as the ball stays.
--
-- Value: "<name>", the name of a unit that is out of the world now (a template Model, or a
-- loose tagged Part). Only knocked-over units: the lookup uses Obstacles.knockedOut, because the
-- tag lookup does not see instances out of the world. The ball's centre goes above the middle
-- of the unit's boxes; the character stands at its hold distance on the +Z side, facing -Z,
-- and stops any running MoveTo, so both stay put past the return time. BallService binds this
-- only in Studio at PlaceId 0.
--
-- Not a recovery: the ball is moved like BallPlaceBehindObstacle (Placements +1, so the client
-- hold turns to it). The ball stays in growth range, so the stuck rule does not move it.

local PlaceOnObstacle = {}

local MAX_NAME_LENGTH = 100

export type Deps = {
	config: any,
	obstacleRules: any,
	recoveryRules: any,
	holdDistance: (diameter: number) -> number,
	groundParams: RaycastParams,
	-- Obstacles.knockedOut
	knockedOut: () -> { { unit: Instance, name: string, boxes: { BasePart } } },
	moveTo: (state: any, position: Vector3) -> (),
}

-- Parses the switch value; nil and a reason for nonsense.
function PlaceOnObstacle.parse(value: any): (string?, string?)
	if type(value) ~= "string" then
		return nil, `expected "<name>", got {typeof(value)}`
	end
	local name = string.gsub(value, "^%s*(.-)%s*$", "%1")
	if name == "" or string.find(name, ",", 1, true) ~= nil or #name > MAX_NAME_LENGTH then
		return nil, `expected "<name>" of a knocked-over obstacle, got "{value}"`
	end
	return name, nil
end

-- The knocked-over entry named `name` and how many carry that name.
function PlaceOnObstacle.pick(name: string, entries: { any }): (any, number)
	local found: any = nil
	local count = 0
	for _, entry in entries do
		if entry.name == name then
			count += 1
			if found == nil then
				found = entry
			end
		end
	end
	return found, count
end

-- Middle of the boxes on the ground plane and the highest top, as numbers.
function PlaceOnObstacle.spot(boxes: { { x: number, z: number, top: number } }): (number, number, number)
	local x, z, top = 0, 0, -math.huge
	for _, box in boxes do
		x += box.x
		z += box.z
		top = math.max(top, box.top)
	end
	return x / #boxes, z / #boxes, top
end

local function show(position: Vector3): string
	return string.format("(%.1f, %.1f, %.1f)", position.X, position.Y, position.Z)
end

function PlaceOnObstacle.new(deps: Deps): (state: any, value: any) -> ()
	local config = deps.config

	local function groundAt(x: number, z: number, fromY: number): RaycastResult?
		local height = config.SpawnGroundSearchHeight
		return workspace:Raycast(
			Vector3.new(x, fromY + height, z),
			Vector3.new(0, -height * config.SpawnGroundSearchDepthFactor, 0),
			deps.groundParams
		)
	end

	local function boxDistance(part: BasePart, point: Vector3): number
		local localPoint = part.CFrame:PointToObjectSpace(point)
		local half = part.Size / 2
		return deps.obstacleRules.boxDistance(localPoint.X, localPoint.Y, localPoint.Z, half.X, half.Y, half.Z)
	end

	return function(state: any, value: any)
		local prefix = `[BallService] {state.player.Name} BallPlaceOnObstacle`
		local name, problem = PlaceOnObstacle.parse(value)
		if name == nil then
			warn(`{prefix}: {problem}`)
			return
		end
		local root: BasePart? = state.root
		local humanoid: Humanoid? = state.humanoid
		local part: BasePart? = state.part
		if not root or not root.Parent or not humanoid or humanoid.Health <= 0 or not part or not part.Parent then
			warn(`{prefix}: needs a living character and a ball`)
			return
		end
		if state.parkedUntil ~= nil then
			warn(`{prefix}: the ball is parked by the recovery bound, try again after the release`)
			return
		end
		local entry, matches = PlaceOnObstacle.pick(name, deps.knockedOut())
		if entry == nil then
			warn(`{prefix}: no knocked-over obstacle named "{name}" (knock it over first)`)
			return
		end
		if matches > 1 then
			warn(`{prefix}: {matches} knocked-over obstacles are named "{name}"`)
			return
		end
		local spots = {}
		for _, box in entry.boxes do
			table.insert(spots, { x = box.Position.X, z = box.Position.Z, top = box.Position.Y + box.Size.Y / 2 })
		end
		local x, z, top = PlaceOnObstacle.spot(spots)
		local diameter = part.Size.X
		local radius = diameter / 2
		local hit = groundAt(x, z, top)
		local y = if hit then deps.recoveryRules.restingHeight(hit.Position.Y, hit.Normal.Y, radius) else nil
		if hit == nil or y == nil then
			warn(`{prefix}: no ground at {name}`)
			return
		end
		local ball = Vector3.new(x, y, z)
		local facing = Vector3.new(0, 0, -1)
		local standAt = ball - facing * deps.holdDistance(diameter)
		local ground = groundAt(standAt.X, standAt.Z, ball.Y)
		if ground == nil then
			warn(`{prefix}: no ground for the character behind {name}`)
			return
		end
		local rootPosition = Vector3.new(standAt.X, ground.Position.Y + humanoid.HipHeight + root.Size.Y / 2, standAt.Z)
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.lookAt(rootPosition, rootPosition + facing)
		-- Ends a MoveTo still running from BallRunAtObstacle: the character stays here.
		humanoid:MoveTo(rootPosition)
		deps.moveTo(state, ball)
		local touching = 0
		for _, box in entry.boxes do
			if deps.obstacleRules.isTouching(boxDistance(box, ball), radius) then
				touching += 1
			end
		end
		print(
			`{prefix} -> obstacle={name} ball={show(ball)} character={show(rootPosition)} diameter={string.format(
				"%.2f",
				diameter
			)} touchesBoxes={touching}/{#entry.boxes}`
		)
	end
end

return table.freeze(PlaceOnObstacle)
