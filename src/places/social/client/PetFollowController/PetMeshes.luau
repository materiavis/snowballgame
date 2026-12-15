--!strict
-- Loads the uploaded pet meshes at runtime (#172, ADR 0013). `MeshPart.MeshId` cannot be set from
-- a script, so each mesh is created once with AssetService:CreateMeshPartAsync and kept as a
-- template; every pet gets a Clone. The call yields and can fail (asset missing, no permission,
-- network), so it runs in its own thread under pcall and the caller keeps the placeholder until
-- the template is ready. The texture is fetched before the mesh is handed out: a pet must not
-- appear untextured.
--
-- Client-only parts as in ADR 0013: anchored, no collision, no touch, no queries, no shadow.

local AssetService = game:GetService("AssetService")
local ContentProvider = game:GetService("ContentProvider")

export type LoadConfig = {
	LoadAttempts: number,
	LoadRetrySeconds: number,
}

type Callback = (template: MeshPart?, problem: string?) -> ()
type Entry = {
	state: string, -- "Loading" | "Ready" | "Failed"
	template: MeshPart?,
	problem: string?,
	waiting: { Callback },
}

local PetMeshes = {}

local entries: { [string]: Entry } = {}

function PetMeshes.assetUri(assetId: number): string
	-- %d would overflow above 2^31; asset IDs are larger but still exact as doubles.
	return string.format("rbxassetid://%.0f", assetId)
end

local function createTemplate(meshId: number): MeshPart
	local part = AssetService:CreateMeshPartAsync(Content.fromAssetId(meshId), {
		-- A box is the cheapest collision shape; the part never collides anyway.
		CollisionFidelity = Enum.CollisionFidelity.Box,
		RenderFidelity = Enum.RenderFidelity.Automatic,
	})
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	return part
end

-- PreloadAsync reports a failed fetch only through its callback, never as an error.
local function textureProblem(textureUri: string): string?
	local problem: string? = nil
	local ok, message = pcall(function()
		ContentProvider:PreloadAsync({ textureUri }, function(_contentId: string, status: Enum.AssetFetchStatus)
			if status ~= Enum.AssetFetchStatus.Success then
				problem = `texture {textureUri}: {status.Name}`
			end
		end)
	end)
	if not ok then
		return `texture {textureUri}: {message}`
	end
	return problem
end

local function load(meshId: number, textureUri: string, config: LoadConfig): (MeshPart?, string?)
	local problem: string? = nil
	for attempt = 1, math.max(1, config.LoadAttempts) do
		if attempt > 1 then
			task.wait(config.LoadRetrySeconds)
		end
		local ok, result = pcall(createTemplate, meshId)
		if ok then
			problem = textureProblem(textureUri)
			if problem == nil then
				local template = result :: MeshPart
				template.TextureID = textureUri
				return template, nil
			end
			(result :: MeshPart):Destroy()
		else
			problem = `mesh {PetMeshes.assetUri(meshId)}: {result}`
		end
	end
	return nil, problem
end

-- Calls `callback` with the template of this mesh and texture, or with nil and the problem when
-- they did not load. At once when the result is known, otherwise after the load. The callback
-- must Clone the template and never change or parent it.
function PetMeshes.request(meshId: number, textureId: number, config: LoadConfig, callback: Callback)
	local textureUri = PetMeshes.assetUri(textureId)
	local key = `{PetMeshes.assetUri(meshId)}|{textureUri}`
	local entry = entries[key]
	if entry then
		if entry.state == "Loading" then
			table.insert(entry.waiting, callback)
		else
			callback(entry.template, entry.problem)
		end
		return
	end
	local created: Entry = { state = "Loading", template = nil, problem = nil, waiting = { callback } }
	entries[key] = created
	task.spawn(function()
		local template, problem = load(meshId, textureUri, config)
		created.template = template
		created.problem = problem
		created.state = if template then "Ready" else "Failed"
		if template == nil then
			-- Once per mesh: the pets keep their placeholder, the reason must be visible in the log.
			warn(`[PetFollowController] pet mesh not loaded, placeholder stays: {problem}`)
		end
		local waiting = created.waiting
		created.waiting = {}
		for _, waiter in waiting do
			task.spawn(waiter, template, problem)
		end
	end)
end

return table.freeze(PetMeshes)
