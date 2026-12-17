--!strict
-- FindController (Simulator only, concept 7.7, 8.5, ADR 0016): shows this player's own finds.
-- Display only: the server spawns, rolls and picks up, and tells this client on FindUpdate.
-- Nothing here is sent back.
--
-- * Spawned finds: the find's kit model (FindModels, #232) standing on the point; a find without a
--   model shows the placeholder token. Over both the plate with the stars or the crown, never
--   colour alone (8.5; FindMarker, ADR 0026), a BillboardGui on an Attachment in Terrain. Models
--   beyond MaxDistance are hidden, like their plates.
-- * Finds in the own ball: the same model (or a token) on its place on the ball's surface, sized
--   with the ball, until the server says the ball was sold, with a plate that shrinks with it.
--   Models are anchored and moved with the ball every frame, so they never touch the ball's mass
--   or collision.
-- * Secret find ball effect: Sparkles (built in, no asset) on every ball whose owner has the
--   server-written Config.Finds.BallEffectAttribute.
-- Other players' finds stuck in their balls are not drawn (ADR 0003 R2).
-- Read-only playtest handles on the LocalPlayer: FindClientVisible, FindClientInBall; on each
-- drawn find's Attachment: FindVisual ("Model" / "Placeholder").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local BallConfig = require(Config:WaitForChild("Ball")) :: any
local FindsConfig = require(Config:WaitForChild("Finds")) :: any
local NetConfig = require(Config:WaitForChild("Net")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local PetUi = require(Config:WaitForChild("PetUi")) :: any

local FindView = require(script:WaitForChild("FindView"))
local Theme = require(script.Parent.Parent:WaitForChild("Ui"):WaitForChild("Theme"))
local FindMarker = require(script:WaitForChild("FindMarker"))
local FindModels = require(script:WaitForChild("FindModels"))
local MarkerScale = require(script:WaitForChild("MarkerScale"))

local REMOTE = "FindUpdate"
local SECRET = "Secret"
local MODEL = "Model"
local PLACEHOLDER = "Placeholder"

local Visual = FindsConfig.Visual
local InBallLook = PetUi.FindMarker.InBall
local names = FindsConfig.DiagnosticAttributes

local FindController = {}

local started = false
local player = Players.LocalPlayer

type Drawn = {
	attachment: Attachment,
	findId: string,
	model: FindModels.Shown?,
	point: Vector3, -- spawned finds: the server position
	origin: CFrame, -- finds in the ball: the model's origin in the ball's space
	marker: FindMarker.WorldMarker?, -- spawned finds
	ballMarker: FindMarker.BallMarker?, -- finds in the ball
}
local spawned: { [number]: Drawn } = {}
local ballFinds: { string } = {}
local inBall: { Drawn } = {}
local markerScale = 1 -- of the plates, the scale of the rest of the UI
local ownBall: BasePart? = nil
local ballSizeConnection: RBXScriptConnection? = nil
local followConnection: RBXScriptConnection? = nil
local modelFolder: Folder? = nil
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function publish()
	local count = 0
	for _ in spawned do
		count += 1
	end
	player:SetAttribute(names.ClientVisible, count)
	player:SetAttribute(names.ClientInBall, #inBall)
end

local function folderForModels(): Folder
	local folder = modelFolder
	if folder == nil or folder.Parent == nil then
		local created = Instance.new("Folder")
		created.Name = Visual.ModelFolderName
		created.Parent = Workspace
		folder = created
		modelFolder = created
	end
	return folder :: Folder
end

-- The find's kit model with its largest dimension `size`, or nil for the placeholder.
local function newModel(findId: string, name: string, size: number): FindModels.Shown?
	local template = FindModels.template(Visual, ReplicatedStorage:FindFirstChild(Visual.ModelsName), findId)
	local shown = if template then FindModels.create(template, name, size) else nil
	if shown then
		shown.model:SetAttribute("FindId", findId)
	end
	return shown
end

local function destroyDrawn(drawn: Drawn)
	drawn.attachment:Destroy()
	if drawn.model then
		drawn.model.model:Destroy()
	end
end

-- Mobile (ADR 0003 R2): a model at a point further than MaxDistance from the camera is taken
-- out of the Workspace, like its billboard.
local function cull(drawn: Drawn, from: Vector3)
	local model = drawn.model
	if model == nil then
		return
	end
	local parent: Instance? = if (drawn.point - from).Magnitude <= Visual.MaxDistance then folderForModels() else nil
	if model.model.Parent ~= parent then
		model.model.Parent = parent
	end
end

local function cameraPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
end

local function removeSpawned(slot: number)
	local drawn = spawned[slot]
	if drawn then
		spawned[slot] = nil
		destroyDrawn(drawn)
	end
end

local function showSpawned(slot: number, findId: string, position: Vector3)
	removeSpawned(slot)
	local name = `Find_{slot}`
	local model = newModel(findId, name, Visual.SizeStuds)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Parent = Workspace.Terrain
	if model then
		FindModels.place(model, CFrame.new(position))
		attachment.WorldPosition = position + Vector3.new(0, FindModels.height(model) + Visual.MarkerGap, 0)
	else
		-- The lower edge of the token, whose centre is HeightAboveGround over the point.
		attachment.WorldPosition = position + Vector3.new(0, Visual.HeightAboveGround - Visual.SizeStuds / 2, 0)
	end
	attachment:SetAttribute("FindId", findId)
	attachment:SetAttribute("Point", position)
	attachment:SetAttribute(names.ClientVisual, if model then MODEL else PLACEHOLDER)
	local marker = FindMarker.world(findId, slot, model ~= nil, markerScale)
	marker.gui.Parent = attachment
	local drawn: Drawn = {
		attachment = attachment,
		findId = findId,
		model = model,
		point = position,
		origin = CFrame.identity,
		marker = marker,
	}
	spawned[slot] = drawn
	local from = cameraPosition()
	if from then
		cull(drawn, from)
	end
end

local function cullLoop()
	while true do
		task.wait(Visual.CullInterval)
		local from = cameraPosition()
		if from then
			for _, drawn in spawned do
				cull(drawn, from)
			end
		end
	end
end

-- Moves the models in the own ball with it (anchored, one engine call per frame).
local function followBall()
	local ball = ownBall
	if ball == nil then
		return
	end
	local ballFrame = ball.CFrame
	table.clear(moveParts)
	table.clear(moveFrames)
	for _, drawn in inBall do
		if drawn.model then
			FindModels.collect(drawn.model, ballFrame * drawn.origin, moveParts, moveFrames)
		end
	end
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function updateFollow()
	local needed = false
	for _, drawn in inBall do
		if drawn.model then
			needed = true
			break
		end
	end
	if needed and followConnection == nil then
		followConnection = RunService.Heartbeat:Connect(followBall)
	elseif not needed and followConnection then
		followConnection:Disconnect()
		followConnection = nil
	end
end

local function placeInBall()
	local ball = ownBall
	if ball == nil then
		return
	end
	local diameter = ball.Size.X
	local size = FindView.inBallSize(Visual, diameter)
	for index, drawn in inBall do
		local d = FindView.inBallDirection(index, Visual.MaxInBall)
		local direction = Vector3.new(d.x, d.y, d.z)
		local model, marker = drawn.model, drawn.ballMarker
		if model then
			FindModels.setSize(model, size)
			drawn.origin = FindModels.inBallOrigin(Visual, model, direction, diameter)
			local height = FindModels.height(model)
			local top = FindView.inBallBase(Visual, diameter, height) + height
			drawn.attachment.Position = direction * (top + Visual.MarkerGap + size * InBallLook.Plate / 2)
			if marker then
				marker.resize(size)
			end
		elseif marker then
			local place = FindView.inBallToken(InBallLook, size, diameter)
			drawn.attachment.Position = direction * place.distance
			marker.resize(place.size)
		end
	end
	followBall()
end

local function rebuildBall()
	for _, drawn in inBall do
		destroyDrawn(drawn)
	end
	inBall = {}
	local ball = ownBall
	if ball and ball.Parent then
		local size = FindView.inBallSize(Visual, ball.Size.X)
		for index = 1, FindView.shownInBall(Visual, #ballFinds) do
			local findId = ballFinds[index]
			local name = `FindInBall_{index}`
			local model = newModel(findId, name, size)
			local attachment = Instance.new("Attachment")
			attachment.Name = name
			attachment:SetAttribute("FindId", findId)
			attachment:SetAttribute(names.ClientVisual, if model then MODEL else PLACEHOLDER)
			local marker = FindMarker.inBall(findId, model ~= nil)
			marker.gui.Parent = attachment
			attachment.Parent = ball
			if model then
				model.model.Parent = folderForModels()
			end
			local drawn: Drawn = {
				attachment = attachment,
				findId = findId,
				model = model,
				point = Vector3.zero,
				origin = CFrame.identity,
				ballMarker = marker,
			}
			table.insert(inBall, drawn)
		end
		placeInBall()
	end
	updateFollow()
	publish()
end

local function setOwnBall(part: BasePart?)
	if ownBall == part then
		return
	end
	if ballSizeConnection then
		ballSizeConnection:Disconnect()
		ballSizeConnection = nil
	end
	ownBall = part
	if part then
		ballSizeConnection = part:GetPropertyChangedSignal("Size"):Connect(placeInBall)
	end
	rebuildBall()
end

local function ownerOf(part: Instance): Player?
	local userId = part:GetAttribute(BallConfig.OwnerAttribute)
	return if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
end

local function applyEffect(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local owner = ownerOf(part)
	local effect = owner and owner:GetAttribute(FindsConfig.BallEffectAttribute)
	local existing = part:FindFirstChild(Visual.EffectName)
	if type(effect) == "string" and effect ~= "" then
		if existing == nil then
			local sparkles = Instance.new("Sparkles")
			sparkles.Name = Visual.EffectName
			sparkles.SparkleColor = Theme.RarityFill[SECRET]
			sparkles.Parent = part
		end
	elseif existing then
		existing:Destroy()
	end
end

local function watchBalls()
	local folder = Workspace:WaitForChild(BallConfig.FolderName)
	local function check(child: Instance)
		applyEffect(child)
		if child:IsA("BasePart") and child:GetAttribute(BallConfig.OwnerAttribute) == player.UserId then
			setOwnBall(child)
		end
	end
	folder.ChildAdded:Connect(check)
	folder.ChildRemoved:Connect(function(child: Instance)
		if child == ownBall then
			setOwnBall(nil)
		end
	end)
	for _, child in folder:GetChildren() do
		check(child)
	end
	local function refreshEffects()
		for _, child in folder:GetChildren() do
			applyEffect(child)
		end
	end
	local function watchPlayer(other: Player)
		other:GetAttributeChangedSignal(FindsConfig.BallEffectAttribute):Connect(refreshEffects)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end
end

local function onUpdate(action: any, slot: any, findId: any, position: any)
	local isSlot = FindView.isSlot(NetConfig.Finds, slot)
	if action == "Spawn" then
		if isSlot and FindView.isFind(FindsConfig, findId) and typeof(position) == "Vector3" then
			showSpawned(slot, findId, position)
		end
	elseif action == "Remove" then
		if isSlot then
			removeSpawned(slot)
		end
	elseif action == "Collect" then
		if isSlot then
			removeSpawned(slot)
		end
		if FindView.isFind(FindsConfig, findId) then
			table.insert(ballFinds, findId)
			rebuildBall()
		end
	elseif action == "ClearBall" then
		ballFinds = {}
		rebuildBall()
	elseif action == "Reset" then
		for shownSlot in spawned do
			removeSpawned(shownSlot)
		end
	end
	publish()
end

function FindController.Start()
	if started then
		return
	end
	started = true
	publish()
	MarkerScale.watch(player:WaitForChild("PlayerGui"), function(scale)
		markerScale = scale
		for _, drawn in spawned do
			if drawn.marker then
				drawn.marker.rescale(scale)
			end
		end
	end)
	local remote = Net.waitForRemote(REMOTE) :: any
	remote.OnClientEvent:Connect(onUpdate)
	task.spawn(watchBalls)
	task.spawn(cullLoop)
end

return FindController
