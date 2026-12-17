--!strict
-- The village square floor (kit set deco01, template `SquareFloor_1`, #193; placed in zone 1 by
-- #243): a round, look-only plate. Its `Foot` and `Mesh` have CanCollide, CanQuery and CanTouch
-- off, so the ball rolls on the snow `Ground` below and every ground ray passes through the
-- plate (ADR 0002 "Surfaces", ADR 0009). Owner decision (Marco, 2026-12-16, #246 AC3): no track
-- and no snow dust on the plate. This module is the one rule that says "this point is on the
-- plate", so the display (#236) and the growth rule of #246 cannot disagree (ADR 0024).
--
-- Recognised by the kit template's name, because the plate carries no tag and no own attribute:
-- a Model below Workspace.Map whose name starts with Config.Map.SquareFloor.TemplatePrefix (the
-- template itself, or a copy the world builder named `<template>_<NN>`, tools/world/Builder.luau)
-- and its base box named FootName. The plate is round; its diameter is the Foot's width, which
-- scales with the placement (74 studs in zone 1). The point tested is the ball's contact point on
-- the ground (the hit of the ground ray), which lies at the underside of the plate.

export type Settings = {
	TemplatePrefix: string,
	FootName: string,
	HeightMargin: number,
}

export type Index = {
	covers: (point: Vector3) -> boolean,
	count: () -> number,
}

local SquareFloor = {}

-- Whether a Model name is the floor template or a placed copy of it.
function SquareFloor.isFloorName(name: string, prefix: string): boolean
	return #prefix > 0 and string.sub(name, 1, #prefix) == prefix
end

-- Whether a point given in the Foot's own frame lies on the round plate: within the circle of
-- the Foot's narrower width, and at most `margin` below the Foot's underside or above its top.
function SquareFloor.insideRound(
	localX: number,
	localY: number,
	localZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	margin: number
): boolean
	local radius = math.min(sizeX, sizeZ) / 2
	if not (localX * localX + localZ * localZ <= radius * radius) then
		return false
	end
	local half = sizeY / 2
	return localY >= -half - margin and localY <= half + margin
end

-- Whether `instance` is the Foot of a floor (the parent decides, so a streamed-in Foot whose
-- Model arrived first is found as well).
function SquareFloor.isFoot(instance: Instance, settings: Settings): boolean
	local parent = instance.Parent
	return instance:IsA("BasePart")
		and instance.Name == settings.FootName
		and parent ~= nil
		and parent:IsA("Model")
		and SquareFloor.isFloorName(parent.Name, settings.TemplatePrefix)
end

-- Keeps the floors below `map` (Workspace.Map) current, also while parts stream in and out.
-- Works on the server and on the client; reads only, changes nothing.
function SquareFloor.index(map: Instance, settings: Settings): Index
	local feet: { [BasePart]: boolean } = {}
	local total = 0

	local function add(instance: Instance)
		if feet[instance :: BasePart] == nil and SquareFloor.isFoot(instance, settings) then
			feet[instance :: BasePart] = true
			total += 1
		end
	end

	local function remove(instance: Instance)
		if feet[instance :: BasePart] then
			feet[instance :: BasePart] = nil
			total -= 1
		end
	end

	map.DescendantAdded:Connect(add)
	map.DescendantRemoving:Connect(remove)
	for _, descendant in map:GetDescendants() do
		add(descendant)
	end

	local function covers(point: Vector3): boolean
		for foot in feet do
			local offset = foot.CFrame:PointToObjectSpace(point)
			local size = foot.Size
			if SquareFloor.insideRound(offset.X, offset.Y, offset.Z, size.X, size.Y, size.Z, settings.HeightMargin) then
				return true
			end
		end
		return false
	end

	return table.freeze({
		covers = covers,
		count = function(): number
			return total
		end,
	})
end

return table.freeze(SquareFloor)
