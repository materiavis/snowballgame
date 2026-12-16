--!strict
-- Kit models of finds (#232, ADR 0016): a Clone of the find's template Model from the finds kit
-- (world/kits/finds.rbxmx, mounted by World 1 under ReplicatedStorage). The template is cloned
-- as a unit, so every part keeps its place and turn against the template's PrimaryPart (Foot).
-- A find whose template is missing, has no part, has no extent or has a part with collision on
-- gets nil here and the caller draws the placeholder; nothing errors.
--
-- Client-only parts: anchored, massless, no touch, no queries and no shadow, so they never
-- change a ball's mass or a raycast. Collision is never written (the Simulator never sets it,
-- CollisionAssign.spec): a template part with collision on is refused instead.
--
-- Origin of a find model: the centre of the bottom of its bounding box, axes of the template's
-- PrimaryPart. A model stands on that origin at a point and sticks in the ball with it.

local FindView = require(script.Parent:WaitForChild("FindView"))

export type Shown = {
	model: Model,
	parts: { BasePart },
	baseOffsets: { CFrame }, -- each part against the origin at scale 1
	baseSizes: { Vector3 },
	offsets: { CFrame }, -- each part against the origin at the current size
	largest: number, -- largest dimension at scale 1
	height: number, -- bounding box height at scale 1
	size: number, -- current largest dimension in studs
}

local FindModels = {}

local warned: { [string]: boolean } = {}

local function warnOnce(name: string, problem: string)
	if warned[name] then
		return
	end
	warned[name] = true
	warn(`[FindController] find template {name}: {problem}, drawn as placeholder`)
end

-- The template Model of a find, or nil (then it is drawn as the placeholder).
function FindModels.template(visual: any, folder: Instance?, findId: string): Model?
	local name = FindView.templateName(visual, findId)
	if name == nil or folder == nil then
		return nil
	end
	local template = folder:FindFirstChild(name)
	if template == nil or not template:IsA("Model") then
		warnOnce(name, "missing in the finds kit")
		return nil
	end
	return template
end

-- A new model of `template` with its largest dimension `size` studs, or nil.
function FindModels.create(template: Model, name: string, size: number): Shown?
	local reference = if template.PrimaryPart then template.PrimaryPart.CFrame else template:GetPivot()
	local boxFrame, boxSize = template:GetBoundingBox()
	local centre = reference:ToObjectSpace(boxFrame).Position
	local origin = Vector3.new(centre.X, centre.Y - boxSize.Y / 2, centre.Z)
	local largest = math.max(boxSize.X, boxSize.Y, boxSize.Z)
	if FindView.modelScale(largest, size) == nil then
		warnOnce(template.Name, "has no extent")
		return nil
	end

	local model = template:Clone()
	model.Name = name
	local shown: Shown = {
		model = model,
		parts = {},
		baseOffsets = {},
		baseSizes = {},
		offsets = {},
		largest = largest,
		height = boxSize.Y,
		size = 0,
	}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			if descendant.CanCollide then
				warnOnce(template.Name, "has a part with collision on")
				model:Destroy()
				return nil
			end
			descendant.Anchored = true
			descendant.Massless = true
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.CastShadow = false
			local offset = reference:ToObjectSpace(descendant.CFrame)
			table.insert(shown.parts, descendant)
			table.insert(shown.baseOffsets, offset - origin)
			table.insert(shown.baseSizes, descendant.Size)
		end
	end
	if #shown.parts == 0 then
		warnOnce(template.Name, "has no part")
		model:Destroy()
		return nil
	end
	FindModels.setSize(shown, size)
	return shown
end

-- Scales the model to a largest dimension of `size` studs (no-op when unchanged).
function FindModels.setSize(shown: Shown, size: number)
	if shown.size == size then
		return
	end
	shown.size = size
	local scale = FindView.modelScale(shown.largest, size) or 1
	for index, part in shown.parts do
		local base = shown.baseOffsets[index]
		part.Size = shown.baseSizes[index] * scale
		shown.offsets[index] = base.Rotation + base.Position * scale
	end
end

-- Height of the model at its current size.
function FindModels.height(shown: Shown): number
	return shown.height * (FindView.modelScale(shown.largest, shown.size) or 1)
end

-- Appends every part and its world CFrame for a model whose origin is at `origin`.
function FindModels.collect(shown: Shown, origin: CFrame, parts: { BasePart }, cframes: { CFrame })
	for index, part in shown.parts do
		table.insert(parts, part)
		table.insert(cframes, origin * shown.offsets[index])
	end
end

-- Puts a model that does not move (at a point) with its origin at `origin`.
function FindModels.place(shown: Shown, origin: CFrame)
	for index, part in shown.parts do
		part.CFrame = origin * shown.offsets[index]
	end
end

-- Origin of a model stuck in a ball, in the ball's space: the model's up axis points out of the
-- ball along `direction` and its bottom lies InBallSinkShare of its height under the surface.
function FindModels.inBallOrigin(visual: any, shown: Shown, direction: Vector3, diameter: number): CFrame
	local hint = if math.abs(direction.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local right = hint:Cross(direction).Unit
	local base = FindView.inBallBase(visual, diameter, FindModels.height(shown))
	return CFrame.fromMatrix(direction * base, right, direction)
end

return FindModels
