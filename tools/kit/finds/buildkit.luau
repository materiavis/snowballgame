--!strict
-- Writes world/kits/finds.rbxmx (asset round 2 of #179). Run from the repository root:
--   lune run tools/kit/finds/buildkit            writes the kit file
--   lune run tools/kit/finds/buildkit --check    writes nothing; fails if the kit file in the
--                                                repository is not what this script would write
-- Everything comes from two files: parts.json (the generator's templates and mesh sizes) and
-- upload-list.json (asset IDs a human uploaded). Nothing here is typed in by hand, so the kit
-- always matches the meshes and the upload. A template without an upload entry stays out of the
-- kit and is listed as waiting for upload. The kit check runs before the file is written.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local KitContract = require("../KitContract")
local Rules = require("../../../src/shared/Config/WorldRules")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local KIT = "finds"
local PARTS_FILE = `tools/kit/{KIT}/parts.json`
local UPLOAD_FILE = `tools/kit/{KIT}/upload-list.json`
local OUT_DIR = "world/kits"
local OUT_FILE = `{OUT_DIR}/{KIT}.rbxmx`

-- Height of the foot in studs. The foot only marks where the find touches the ground; it is
-- as wide and deep as the mesh and lies inside its lowest slice.
local FOOT_HEIGHT = 0.25

local checkOnly = false
for _, arg in process.args do
	if arg == "--check" then
		checkOnly = true
	else
		print(`buildkit: unknown argument {arg}`)
		process.exit(1)
	end
end

local function fail(text: string): never
	print(`buildkit: {text}`)
	process.exit(1)
	error(text)
end

local function numbers3(value: any, what: string): { number }
	if type(value) ~= "table" or #value ~= 3 then
		fail(`{what} must be [x, y, z]`)
	end
	for _, n in value do
		if type(n) ~= "number" or n ~= n then
			fail(`{what} must hold numbers`)
		end
	end
	return value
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

-- One mesh asset per find (issue #179): two templates must never share a MeshId.
local meshOwner: { [number]: string } = {}
for _, entry in parts.templates do
	local upload = uploadList[entry.template]
	if upload ~= nil then
		local other = meshOwner[upload.meshId]
		if other ~= nil then
			fail(`{UPLOAD_FILE}: {entry.template} and {other} share the meshId {assetUri(upload.meshId)}`)
		end
		meshOwner[upload.meshId] = entry.template
	end
end

local root = Instance.new("Folder")
root.Name = KIT

local waiting: { string } = {}
local built: { string } = {}

for _, entry in parts.templates do
	local name: string = entry.template
	local upload = uploadList[name]
	if upload == nil then
		table.insert(waiting, name)
		continue
	end

	-- The issue gives the finds no tag, no attribute, no scale range and no collision. A part
	-- list that says otherwise does not match the issue; this script would silently drop it.
	if entry.scaleMin ~= nil or entry.scaleMax ~= nil then
		fail(`{name}: finds have no scale range (the client sizes the model)`)
	end
	if next(entry.tags or {}) ~= nil or next(entry.attributes or {}) ~= nil then
		fail(`{name}: finds carry no tags and no attributes`)
	end
	if entry.boxes ~= nil then
		fail(`{name}: finds have no collision or contact boxes`)
	end

	local model = Instance.new("Model")
	model.Name = name

	-- The mesh is only the look. Roblox centres a mesh's bounding box on the MeshPart, so the
	-- part sits at the generator's bounding centre (origin bottom centre: the underside is y 0).
	local size = numbers3(entry.meshSize, `{name}.meshSize`)
	local centre = numbers3(entry.meshCentre, `{name}.meshCentre`)
	local meshSize = Vector3.new(size[1], size[2], size[3])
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
	mesh.CFrame = CFrame.new(centre[1], centre[2], centre[3], -1, 0, 0, 0, 1, 0, 0, 0, -1)
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	mesh.Parent = model

	-- The foot: invisible, unrotated, and the only non-mesh part. Its underside is the mesh's
	-- underside, so whoever places the template stands the find on the ground. It blocks
	-- nothing, is not found by queries and fires no touches (issue: collision none).
	local bottom = centre[2] - size[2] / 2
	local foot = Instance.new("Part")
	foot.Name = "Foot"
	foot.Anchored = true
	foot.Transparency = 1
	foot.CastShadow = false
	foot.CanCollide = false
	foot.CanQuery = false
	foot.CanTouch = false
	foot.Size = Vector3.new(size[1], FOOT_HEIGHT, size[3])
	foot.CFrame = CFrame.new(centre[1], bottom + FOOT_HEIGHT / 2, centre[3])
	foot.Parent = model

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
print(`buildkit: kit check passed, 0 problems`)

local content = roblox.serializeModel({ root }, true)
if checkOnly then
	if not fs.isFile(OUT_FILE) then
		fail(`{OUT_FILE} does not exist; run without --check`)
	end
	if fs.readFile(OUT_FILE) ~= content then
		fail(`{OUT_FILE} differs from what {PARTS_FILE} and {UPLOAD_FILE} give; run without --check`)
	end
	print(`buildkit: {OUT_FILE} is up to date with {#built} templates: {table.concat(built, ", ")}`)
else
	if not fs.isDir(OUT_DIR) then
		fs.writeDir(OUT_DIR)
	end
	fs.writeFile(OUT_FILE, content)
	print(`buildkit: wrote {OUT_FILE} with {#built} templates: {table.concat(built, ", ")}`)
end
for _, name in waiting do
	print(`buildkit: waiting for upload: {name}`)
end
