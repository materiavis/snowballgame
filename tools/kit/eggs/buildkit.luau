--!strict
-- Writes world/kits/eggs.rbxmx (asset round 2 of #174). Run from the repository root:
--   lune run tools/kit/eggs/buildkit
-- Everything comes from two files: parts.json (the generator's templates, mesh sizes and the
-- foot) and upload-list.json (asset IDs a human uploaded). Nothing here is typed in by hand, so
-- the kit always matches the meshes and the upload. A template without an upload entry stays out
-- of the kit and is listed as waiting for upload. The kit check runs before the file is written.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local KitContract = require("../KitContract")
local Rules = require("../../../src/shared/Config/WorldRules")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local KIT = "eggs"
local PARTS_FILE = `tools/kit/{KIT}/parts.json`
local UPLOAD_FILE = `tools/kit/{KIT}/upload-list.json`
local OUT_DIR = "world/kits"
local OUT_FILE = `{OUT_DIR}/{KIT}.rbxmx`

local function fail(text: string): never
	print(`buildkit: {text}`)
	process.exit(1)
	error(text)
end

local function vec3(value: any, what: string): any
	if type(value) ~= "table" or #value ~= 3 then
		fail(`{what} must be [x, y, z]`)
	end
	for _, n in value do
		if type(n) ~= "number" or n ~= n then
			fail(`{what} must hold numbers`)
		end
	end
	return Vector3.new(value[1], value[2], value[3])
end

-- Asset IDs are whole numbers up to 2^53; %d keeps all digits (tostring may not).
local function assetUri(id: number): string
	return string.format("rbxassetid://%d", id)
end

local parts = serde.decode("json", fs.readFile(PARTS_FILE))
if parts.kit ~= KIT then
	fail(`{PARTS_FILE}: is the part list of kit {tostring(parts.kit)}, not {KIT}`)
end
local uploadList = serde.decode("json", fs.readFile(UPLOAD_FILE))
local uploads, uploadError = KitContract.uploadsFrom(uploadList)
if not uploads then
	fail(`{UPLOAD_FILE}: {uploadError}`)
end

-- The upload list and the part list must name the same templates: an entry for a template the
-- generator does not make is a typo or a leftover, and would otherwise pass unnoticed.
local known: { [string]: boolean } = {}
for _, entry in parts.templates do
	if known[entry.template] then
		fail(`{PARTS_FILE}: {entry.template} is listed twice`)
	end
	known[entry.template] = true
end
for name in uploadList do
	if not known[name] then
		fail(`{UPLOAD_FILE}: {name} is not a template in {PARTS_FILE}`)
	end
end

local root = Instance.new("Folder")
root.Name = KIT

local waiting: { string } = {}
local built: { string } = {}

-- Invisible, anchored box. A box with "collide": false is only a foot: it blocks nothing, is
-- not found by queries and fires no touches. Any other box keeps the Part defaults (all on).
local function box(spec: any, template: string, parent: any): any
	local part = Instance.new("Part")
	part.Name = spec.name
	part.Anchored = true
	part.Transparency = 1
	part.CastShadow = false
	if spec.collide == false then
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end
	part.Size = vec3(spec.size, `{template}.{spec.name}.size`)
	part.CFrame = CFrame.new(vec3(spec.position, `{template}.{spec.name}.position`))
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

for _, entry in parts.templates do
	local name: string = entry.template
	local upload = uploadList[name]
	if upload == nil then
		table.insert(waiting, name)
		continue
	end

	local model = Instance.new("Model")
	model.Name = name
	if entry.scaleMin ~= nil or entry.scaleMax ~= nil then
		model:SetAttribute("ScaleMin", entry.scaleMin)
		model:SetAttribute("ScaleMax", entry.scaleMax)
	end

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
	-- and foot agree without a new upload (D4 in docs/kits/welt1-plan.md, #203). The matrix is
	-- written out so the file holds an exact −1/0/1 rotation, not the 1e-16 noise of
	-- CFrame.Angles(0, math.pi, 0).
	local centre = vec3(entry.meshCentre, `{name}.meshCentre`)
	mesh.CFrame = CFrame.new(centre.X, centre.Y, centre.Z, -1, 0, 0, 0, 1, 0, 0, 0, -1)
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	mesh.Parent = model

	local foot = nil
	for _, spec in entry.boxes or {} do
		local part = box(spec, name, model)
		if spec.primaryPart then
			if foot ~= nil then
				fail(`{name} has two boxes marked primaryPart`)
			end
			foot = part
		end
	end
	if foot == nil then
		fail(`{name} has no box marked primaryPart (the foot)`)
	end
	model.PrimaryPart = foot
	model.Parent = root
	table.insert(built, name)
end

if #built == 0 then
	fail("no template has an upload entry yet; nothing to write")
end

local problems = KitContract.check(root, Rules :: any, uploads :: KitContract.Uploads)
if #problems > 0 then
	fail(`kit check failed, nothing written:\n{table.concat(problems, "\n")}`)
end

if not fs.isDir(OUT_DIR) then
	fs.writeDir(OUT_DIR)
end
fs.writeFile(OUT_FILE, roblox.serializeModel({ root }, true))

print(`buildkit: kit check passed, 0 problems`)
print(`buildkit: wrote {OUT_FILE} with {#built} templates: {table.concat(built, ", ")}`)
for _, name in waiting do
	print(`buildkit: waiting for upload: {name}`)
end
