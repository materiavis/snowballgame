--!strict
-- Joins the sets of one kit into its kit file. A set is a folder tools/kit/<kit>/<set>/ with a
-- parts.json (the generator's templates, mesh sizes and boxes) and an upload-list.json (asset IDs
-- a human uploaded). Every zone and the stations are a set of their own, so two people can build
-- two zones at the same time without touching the same file (#182): a new set is a new folder,
-- and it is found here by reading the kit folder, not by a list someone has to extend.
--
-- Nothing here is typed in by hand and nothing names a kit, a part or a tag: the kit name and
-- the world rules come in as arguments (buildkit.luau, tests/kit/KitSets.spec.luau).
--
-- Order of the templates in the kit file, fixed so the same sets always give the same bytes:
--   1. sets named zone<NN>, by zone number;
--   2. every other set, by name (byte order);
--   3. inside a set, the order of its parts.json.
--
-- A set may have a factor.json (#265): a factor per template that scales the template's mesh and
-- every box and attachment together at build time, so an uploaded mesh gets a new size without a
-- new upload. Without the file, or for a template not in it, nothing changes.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local KitContract = require("../KitContract")

local Enum = (roblox :: any).Enum
local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local KitSets = {}

local PARTS_FILE = "parts.json"
local UPLOAD_FILE = "upload-list.json"
local FACTOR_FILE = "factor.json"
local ZONE_SET_PATTERN = "^zone(%d+)$"
-- Scaled values are rounded to the 4 decimals of parts.json, so 0.4 x 2.2 is written as 0.88 and
-- not as 0.8800000000000001.
local FACTOR_DECIMALS = 1e4

export type Result = {
	-- False when a problem was found; then `contents` is nil and nothing may be written.
	ok: boolean,
	problems: { string },
	-- The kit file, exactly as it belongs in world/kits/<kit>.rbxmx.
	contents: string?,
	-- Set names in the order they were joined.
	sets: { string },
	-- Template names in the kit file, in file order.
	built: { string },
	-- Templates with a mesh but no upload entry yet: left out of the kit file.
	waiting: { string },
}

-- `factor` is nil for a template that is not scaled at build time.
type Template = { set: string, entry: any, upload: any, factor: number? }

-- The set folders of a kit folder, in the order they are joined. A folder without a parts.json
-- is no set (shared code, caches).
function KitSets.setNames(kitDir: string): { string }
	local names: { string } = {}
	if not fs.isDir(kitDir) then
		return names
	end
	for _, entry in fs.readDir(kitDir) do
		if fs.isDir(`{kitDir}/{entry}`) and fs.isFile(`{kitDir}/{entry}/{PARTS_FILE}`) then
			table.insert(names, entry)
		end
	end
	local function zoneOf(name: string): number?
		local digits = string.match(name, ZONE_SET_PATTERN)
		return if digits then tonumber(digits) else nil
	end
	table.sort(names, function(a: string, b: string): boolean
		local zoneA, zoneB = zoneOf(a), zoneOf(b)
		if zoneA and zoneB and zoneA ~= zoneB then
			return zoneA < zoneB
		elseif (zoneA ~= nil) ~= (zoneB ~= nil) then
			return zoneA ~= nil
		end
		return a < b
	end)
	return names
end

local function decodeJson(path: string): (any, string?)
	local ok, value = pcall(serde.decode, "json" :: any, fs.readFile(path))
	if not ok then
		return nil, `{path}: not valid JSON ({value})`
	end
	return value, nil
end

-- A set's factor.json: { "<template>": { "factor": <positive number>, "source": "<why>" } }.
-- `source` is optional text for people (the decision behind the factor) and not built.
local function readFactors(path: string, problems: { string }): { [string]: number }?
	local list, listError = decodeJson(path)
	if listError then
		table.insert(problems, listError)
		return nil
	end
	if type(list) ~= "table" then
		table.insert(problems, `{path}: must be an object of templates`)
		return nil
	end
	local factors: { [string]: number } = {}
	local ok = true
	for name, spec in list do
		local factor = if type(spec) == "table" then spec.factor else nil
		if
			type(name) ~= "string"
			or type(factor) ~= "number"
			or factor ~= factor
			or factor <= 0
			or factor == math.huge
		then
			table.insert(problems, `{path}: {tostring(name)} needs "factor": a positive number`)
			ok = false
			continue
		end
		for key in spec do
			if key ~= "factor" and key ~= "source" then
				table.insert(problems, `{path}: {name} has an unknown field "{tostring(key)}"`)
				ok = false
			end
		end
		factors[name] = factor
	end
	return if ok then factors else nil
end

-- Reads every set and joins the templates. Returns the templates in kit order, the set names,
-- the upload entries of all sets by template name, and every problem found.
local function join(kitDir: string): ({ Template }, { string }, { [string]: any }, { string })
	local problems: { string } = {}
	local templates: { Template } = {}
	local uploadsByName: { [string]: any } = {}
	local setOf: { [string]: string } = {}
	local sets = KitSets.setNames(kitDir)
	if #sets == 0 then
		table.insert(problems, `{kitDir}: no set folder with a {PARTS_FILE}`)
	end

	for _, set in sets do
		local partsPath = `{kitDir}/{set}/{PARTS_FILE}`
		local uploadPath = `{kitDir}/{set}/{UPLOAD_FILE}`
		local parts, partsError = decodeJson(partsPath)
		if partsError then
			table.insert(problems, partsError)
			continue
		end
		if type(parts) ~= "table" or type(parts.templates) ~= "table" then
			table.insert(problems, `{partsPath}: needs a "templates" list`)
			continue
		end

		-- A set without an upload list is waiting for its first upload (asset round 1).
		local uploadList: { [string]: any } = {}
		if fs.isFile(uploadPath) then
			local list, listError = decodeJson(uploadPath)
			if listError then
				table.insert(problems, listError)
				continue
			end
			local _, uploadError = KitContract.uploadsFrom(list)
			if uploadError then
				table.insert(problems, `{uploadPath}: {uploadError}`)
				continue
			end
			uploadList = list
		end

		-- Most sets scale nothing at build time and have no factor.json.
		local factorPath = `{kitDir}/{set}/{FACTOR_FILE}`
		local factors: { [string]: number } = {}
		if fs.isFile(factorPath) then
			local read = readFactors(factorPath, problems)
			if read == nil then
				continue
			end
			factors = read
		end

		local hasMesh: { [string]: boolean } = {}
		for index, entry in parts.templates do
			local name = if type(entry) == "table" then entry.template else nil
			if type(name) ~= "string" or name == "" then
				table.insert(problems, `{partsPath}: templates[{index}] has no "template" name`)
				continue
			end
			if setOf[name] then
				-- The kit folder is flat: two sets with the same template name would give two
				-- Models with one name, and a zone plan could not say which one it means.
				table.insert(
					problems,
					if setOf[name] == set
						then `{partsPath}: template {name} is listed twice`
						else `template {name} is in two sets: {setOf[name]} and {set}`
				)
				continue
			end
			setOf[name] = set
			hasMesh[name] = entry.mesh ~= nil
			table.insert(templates, { set = set, entry = entry, upload = uploadList[name], factor = factors[name] })
		end

		-- A factor for a template of another set (or a typo) would silently scale nothing.
		local factorNames: { string } = {}
		for name in factors do
			table.insert(factorNames, name)
		end
		table.sort(factorNames)
		for _, name in factorNames do
			if hasMesh[name] == nil then
				table.insert(problems, `{factorPath}: {name} is not a template in {partsPath}`)
			end
		end

		-- Sorted, so the problems come in the same order on every run.
		local uploadNames: { string } = {}
		for name in uploadList do
			table.insert(uploadNames, name)
		end
		table.sort(uploadNames)
		for _, name in uploadNames do
			if hasMesh[name] == nil then
				table.insert(problems, `{uploadPath}: {name} is not a template in {partsPath}`)
			elseif not hasMesh[name] then
				table.insert(problems, `{uploadPath}: {name} has no mesh, so it needs no upload entry`)
			else
				uploadsByName[name] = uploadList[name]
			end
		end
	end
	return templates, sets, uploadsByName, problems
end

-- Asset IDs are whole numbers up to 2^53; %d keeps all digits (tostring may not).
local function assetUri(id: number): string
	return string.format("rbxassetid://%d", id)
end

-- Builds the kit root from the joined templates. A template with a mesh but without an upload
-- entry stays out and is listed as waiting.
local function scaledNumber(value: any, factor: number): any
	if type(value) ~= "number" then
		return value -- left for the checks in build to report
	end
	return math.round(value * factor * FACTOR_DECIMALS) / FACTOR_DECIMALS
end

local function scaledVector(value: any, factor: number): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for index, n in value do
		out[index] = scaledNumber(n, factor)
	end
	return out
end

-- A copy of a parts.json entry scaled about the template's origin (bottom centre, the foot's
-- underside stays on the ground): mesh size and centre, every box's size and position, every
-- attachment's position (relative to its box), and every size-dependent attribute of a box (the
-- world rules' PositiveAttributes for the box's tags, e.g. a knock-over size that is the part's
-- real height). Everything else (names, tags, ScaleMin/ScaleMax, the upload) stays as it is.
local function scaledEntry(entry: any, factor: number, sizeAttributes: { [string]: { [string]: boolean } }): any
	local out = table.clone(entry)
	out.meshSize = scaledVector(entry.meshSize, factor)
	out.meshCentre = scaledVector(entry.meshCentre, factor)
	if type(entry.boxes) == "table" then
		out.boxes = {}
		for index, spec in entry.boxes do
			local boxOut = table.clone(spec)
			boxOut.size = scaledVector(spec.size, factor)
			boxOut.position = scaledVector(spec.position, factor)
			if type(spec.attributes) == "table" then
				local sized: { [string]: boolean } = {}
				for _, tag in spec.tags or {} do
					for attribute in sizeAttributes[tag] or {} do
						sized[attribute] = true
					end
				end
				boxOut.attributes = {}
				for attribute, value in spec.attributes do
					boxOut.attributes[attribute] = if sized[attribute] then scaledNumber(value, factor) else value
				end
			end
			out.boxes[index] = boxOut
		end
	end
	if type(entry.attachments) == "table" then
		out.attachments = {}
		for index, spec in entry.attachments do
			local attachmentOut = table.clone(spec)
			attachmentOut.position = scaledVector(spec.position, factor)
			out.attachments[index] = attachmentOut
		end
	end
	return out
end

local function build(
	kitName: string,
	templates: { Template },
	problems: { string },
	sizeAttributes: { [string]: { [string]: boolean } }
): (any, { string }, { string })
	local root = Instance.new("Folder")
	root.Name = kitName
	local built: { string } = {}
	local waiting: { string } = {}

	local function vec3(value: any, what: string): any
		local ok = type(value) == "table" and #value == 3
		if ok then
			for _, n in value do
				if type(n) ~= "number" or n ~= n then
					ok = false
				end
			end
		end
		if not ok then
			table.insert(problems, `{what} must be [x, y, z] with three numbers`)
			return Vector3.new(0, 0, 0)
		end
		return Vector3.new(value[1], value[2], value[3])
	end

	-- Collision and contact part: invisible, anchored box. It keeps the Part defaults CanCollide,
	-- CanQuery and CanTouch on, because the game finds contact parts by an overlap query and
	-- fixed obstacles must block. A box may turn them off (canCollide/canQuery/canTouch false):
	-- a volume something enters, or a foot that is only a marker.
	local function box(spec: any, template: string, parent: any): any
		local part = Instance.new("Part")
		part.Name = spec.name
		part.Anchored = true
		part.Transparency = 1
		part.CastShadow = false
		part.Size = vec3(spec.size, `{template}.{spec.name}.size`)
		part.CFrame = CFrame.new(vec3(spec.position, `{template}.{spec.name}.position`))
		if spec.canCollide == false then
			part.CanCollide = false
		end
		if spec.canQuery == false then
			part.CanQuery = false
		end
		if spec.canTouch == false then
			part.CanTouch = false
		end
		for _, tag in spec.tags or {} do
			part:AddTag(tag)
		end
		-- Sorted, so the attribute order in the file never depends on table order.
		local names = {}
		for name in spec.attributes or {} do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			part:SetAttribute(name, spec.attributes[name])
		end
		part.Parent = parent
		return part
	end

	for _, template in templates do
		local upload = template.upload
		local entry = if template.factor ~= nil
			then scaledEntry(template.entry, template.factor, sizeAttributes)
			else template.entry
		local name: string = entry.template
		local hasMesh = entry.mesh ~= nil
		if hasMesh and upload == nil then
			table.insert(waiting, name)
			continue
		end

		local model = Instance.new("Model")
		model.Name = name
		if entry.scaleMin ~= nil or entry.scaleMax ~= nil then
			model:SetAttribute("ScaleMin", entry.scaleMin)
			model:SetAttribute("ScaleMax", entry.scaleMax)
		end
		-- A tag on the Model itself (a group that streams in as one piece).
		for _, tag in entry.modelTags or {} do
			model:AddTag(tag)
		end
		if entry.streamingMode ~= nil then
			model.ModelStreamingMode = Enum.ModelStreamingMode[entry.streamingMode]
		end

		if hasMesh then
			-- The mesh is only the look. Roblox centres a mesh's bounding box on the MeshPart, so the
			-- part sits at the generator's bounding centre (origin bottom centre: the underside is y 0).
			local meshSize = vec3(entry.meshSize, `{name}.meshSize`)
			local mesh = Instance.new("MeshPart")
			mesh.Name = "Mesh"
			mesh.MeshId = assetUri(upload.meshId)
			if upload.textureId ~= nil then
				mesh.TextureID = assetUri(upload.textureId)
			end
			mesh.InitialSize = meshSize
			mesh.Size = meshSize
			-- Generators build front +Z, but Roblox's mesh importer turns a glTF 180° about Y (its
			-- front becomes −Z). Turning the MeshPart back by 180° about its own centre makes mesh
			-- and boxes agree without a new upload. The matrix is written out so the file holds an
			-- exact −1/0/1 rotation, not the 1e-16 noise of CFrame.Angles(0, math.pi, 0).
			local centre = vec3(entry.meshCentre, `{name}.meshCentre`)
			mesh.CFrame = CFrame.new(centre.X, centre.Y, centre.Z, -1, 0, 0, 0, 1, 0, 0, 0, -1)
			mesh.Anchored = true
			mesh.CanCollide = false
			mesh.CanQuery = false
			mesh.CanTouch = false
			-- A mesh may be see-through; a glow is in its texture.
			if entry.meshTransparency ~= nil then
				mesh.Transparency = entry.meshTransparency
			end
			mesh.Parent = model
		end

		local foot = nil
		local byName: { [string]: any } = {}
		for _, spec in entry.boxes or {} do
			local part = box(spec, name, model)
			byName[spec.name] = part
			if spec.primaryPart then
				if foot ~= nil then
					table.insert(problems, `{name} has two boxes marked primaryPart`)
				end
				foot = part
			end
		end
		if foot == nil then
			table.insert(problems, `{name} has no box marked primaryPart (the foot)`)
		else
			model.PrimaryPart = foot
		end

		-- Points the game reads by tag and points code finds by name.
		for _, spec in entry.attachments or {} do
			local parent = byName[spec.box]
			if parent == nil then
				table.insert(problems, `{name}.{spec.name} sits in {spec.box}, which is not a box of the template`)
				continue
			end
			local attachment = Instance.new("Attachment")
			attachment.Name = spec.name
			attachment.Position = vec3(spec.position, `{name}.{spec.name}.position`)
			for _, tag in spec.tags or {} do
				attachment:AddTag(tag)
			end
			attachment.Parent = parent
		end
		model.Parent = root
		table.insert(built, name)
	end
	return root, built, waiting
end

-- Joins every set of tools/kit/<kitName> under `baseDir` (the repository root; tests use a
-- temporary folder) and returns the kit file's contents. The kit check runs on the result, so
-- `contents` is only set for a kit the world-builder can use. Writes nothing.
function KitSets.make(baseDir: string, kitName: string, rules: KitContract.Rules): Result
	local kitDir = `{baseDir}/tools/kit/{kitName}`
	local templates, sets, uploadsByName, problems = join(kitDir)
	local result: Result = { ok = false, problems = problems, contents = nil, sets = sets, built = {}, waiting = {} }
	if #problems > 0 then
		return result
	end

	local sizeAttributes: { [string]: { [string]: boolean } } = {}
	for _, sized in rules.PositiveAttributes do
		sizeAttributes[sized.Tag] = sizeAttributes[sized.Tag] or {}
		sizeAttributes[sized.Tag][sized.Attribute] = true
	end
	local root, built, waiting = build(kitName, templates, problems, sizeAttributes)
	result.built, result.waiting = built, waiting
	if #problems > 0 then
		return result
	end
	if #built == 0 then
		table.insert(problems, "no template has an upload entry yet; nothing to write")
		return result
	end

	local uploads = KitContract.uploadsFrom(uploadsByName)
	for _, text in KitContract.check(root, rules, uploads :: KitContract.Uploads) do
		table.insert(problems, `kit check: {text}`)
	end
	if #problems > 0 then
		return result
	end

	result.ok = true
	result.contents = roblox.serializeModel({ root }, true)
	return result
end

return table.freeze(KitSets)
