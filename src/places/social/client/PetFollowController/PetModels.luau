--!strict
-- The look of a following pet (ADR 0013, #172). A pet starts as the placeholder (a ball in its
-- rarity colour) and switches to its uploaded mesh once PetMeshes has loaded it. A pet whose mesh
-- or texture is missing in Config, or does not load, keeps the placeholder. Client-only parts:
-- anchored, no collision, no touch, no queries and no shadow, so they never touch physics,
-- raycasts or the ball (ADR 0002) and stay cheap on phones.
--
-- Every part is placed relative to the pet's origin: on the ground, bottom centre of the body,
-- looking along -Z. Full and light mesh share that origin (petkit), so both stand at the same
-- height although their boxes differ (sparkles).
--
-- Own pets (detailed): the full mesh, or body and head, and a small name label with stars.
-- Foreign pets (simplified, ADR 0003 R2): the light mesh, or one part, no label.
-- Model attributes: Kind, Owner, Simplified; in Studio at PlaceId 0 also Visual, VisualReason,
-- MeshVersion, MeshId, MeshSize and MeshExpectedSize (playtest handles, ADR 0013).

export type Visual = {
	model: Model,
	parts: { BasePart }, -- moved together; parts[1] is the body
	offsets: { CFrame }, -- each part relative to the pet's origin
	label: BillboardGui?,
	alive: boolean, -- false once the pet is gone: a mesh that loads later is dropped
	diagnostics: boolean,
}

export type MeshSpec = {
	version: string,
	meshId: number,
	centre: { number },
	size: { number },
}

local PetModels = {}

local function ball(name: string, size: number, colour: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(size, size, size)
	part.Color = colour
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	return part
end

export type Options = {
	uid: string,
	kind: string,
	owner: number,
	simplified: boolean,
	colour: Color3,
	labelText: string?, -- own pets: "Snow Hare ★"
	follow: any, -- Config.Pets.Follow
	diagnostics: boolean, -- Studio at PlaceId 0
	reason: string, -- why the pet starts as the placeholder (PetVisuals.Reasons)
	mesh: MeshSpec?, -- the mesh this pet waits for, if any
}

local function describe(visual: Visual, look: string, reason: string, mesh: MeshSpec?, loaded: Vector3?)
	if not visual.diagnostics then
		return
	end
	local model = visual.model
	model:SetAttribute("Visual", look)
	model:SetAttribute("VisualReason", reason)
	model:SetAttribute("MeshVersion", if mesh then mesh.version else "")
	model:SetAttribute("MeshId", if mesh then mesh.meshId else 0)
	model:SetAttribute("MeshSize", loaded)
	model:SetAttribute("MeshExpectedSize", if mesh then Vector3.new(mesh.size[1], mesh.size[2], mesh.size[3]) else nil)
end

-- The placeholder. `PetModels.showMesh` replaces its parts later.
function PetModels.create(options: Options): Visual
	local follow = options.follow
	local model = Instance.new("Model")
	model.Name = options.uid
	model:SetAttribute("Kind", options.kind)
	model:SetAttribute("Owner", options.owner)
	model:SetAttribute("Simplified", options.simplified)

	local visual: Visual = {
		model = model,
		parts = {},
		offsets = {},
		label = nil,
		alive = true,
		diagnostics = options.diagnostics,
	}
	describe(visual, "Placeholder", options.reason, options.mesh, nil)

	if options.simplified then
		local body = ball("Body", follow.ForeignBodySize, options.colour)
		body.Parent = model
		model.PrimaryPart = body
		visual.parts = { body }
		visual.offsets = { CFrame.new(0, follow.ForeignBodySize / 2, 0) }
		return visual
	end

	local bodySize, headSize = follow.OwnBodySize, follow.OwnHeadSize
	local body = ball("Body", bodySize, options.colour)
	body.Parent = model
	local bodyOffset = CFrame.new(0, bodySize / 2, 0)
	local headOffset = bodyOffset * CFrame.new(0, (bodySize + headSize) * 0.4, -bodySize * 0.15)
	local head = ball("Head", headSize, options.colour:Lerp(Color3.new(1, 1, 1), 0.25))
	head.Parent = model
	model.PrimaryPart = body

	if options.labelText then
		local gui = Instance.new("BillboardGui")
		gui.Name = "NameLabel"
		gui.Adornee = head
		gui.Size = UDim2.fromOffset(120, 24)
		gui.StudsOffsetWorldSpace = Vector3.new(0, headSize, 0)
		gui.MaxDistance = follow.LabelMaxDistance
		gui.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = options.labelText
		label.TextScaled = true
		label.TextColor3 = options.colour
		label.TextStrokeTransparency = 0.3
		label.Font = Enum.Font.GothamBold
		label.Parent = gui
		gui.Parent = model
		visual.label = gui
	end

	visual.parts = { body, head }
	visual.offsets = { bodyOffset, headOffset }
	return visual
end

-- Replaces the placeholder parts with a Clone of the loaded mesh. `visual.parts` and
-- `visual.offsets` are swapped in one step, so the next BulkMoveTo list is complete either way.
-- `models` is Config.Pets.Models.
function PetModels.showMesh(visual: Visual, template: MeshPart, mesh: MeshSpec, models: any)
	if not visual.alive then
		return
	end
	local part = template:Clone()
	part.Name = "Body"
	-- A MeshPart sits at the centre of its box; the pet is placed by its origin. petkit's front is
	-- +Z and the pet looks along -Z, so the box centre is mirrored in X and Z (half a turn). The
	-- yaw then only turns the mesh on the spot: a wrong value shows a pet looking the wrong way,
	-- never a pet standing in the wrong place.
	local offset = CFrame.new(-mesh.centre[1], mesh.centre[2], -mesh.centre[3])
		* CFrame.Angles(0, math.rad(models.YawDegrees), 0)
	local oldBody, oldOffset = visual.parts[1], visual.offsets[1]
	if oldBody and oldOffset then
		-- Start where the placeholder stands: foreign pets are only moved 10 times a second.
		part.CFrame = oldBody.CFrame * oldOffset:Inverse() * offset
	end
	part.Parent = visual.model
	visual.model.PrimaryPart = part
	local label = visual.label
	if label then
		label.Adornee = part
		label.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + models.LabelGap, 0)
	end
	local old = visual.parts
	visual.parts = { part }
	visual.offsets = { offset }
	for _, placeholder in old do
		placeholder:Destroy()
	end
	describe(visual, "Mesh", "", mesh, part.Size)
end

-- The mesh did not load: the placeholder stays, the diagnostics say why.
function PetModels.keepPlaceholder(visual: Visual, reason: string, mesh: MeshSpec?)
	if visual.alive then
		describe(visual, "Placeholder", reason, mesh, nil)
	end
end

function PetModels.destroy(visual: Visual)
	visual.alive = false
	visual.model:Destroy()
end

return table.freeze(PetModels)
