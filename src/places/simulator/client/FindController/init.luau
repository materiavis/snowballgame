--!strict
-- FindController (Simulator only, concept 7.7, 8.5, ADR 0016): shows this player's own finds.
-- Display only: the server spawns, rolls and picks up, and tells this client on FindUpdate.
-- Nothing here is sent back.
--
-- * Spawned finds: a marker at the point (FindMarker: a token in the rarity colour under a badge
--   with its stars or crown, never colour alone), one BillboardGui on an Attachment in Terrain.
--   No part is created, so nothing local can collide with a character or a ball.
-- * Finds in the own ball: the same marker on Attachments inside the ball part, spread over its
--   surface and resized with the ball, until the server says the ball was sold.
-- * Secret find ball effect: Sparkles (built in, no asset) on every ball whose owner has the
--   server-written Config.Finds.BallEffectAttribute.
-- Other players' finds stuck in their balls are not drawn (ADR 0003 R2).
-- Work happens on server messages, ball sizes and screen sizes only, never per frame.
-- Read-only playtest handles on the LocalPlayer: FindClientVisible, FindClientInBall.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local BallConfig = require(Config:WaitForChild("Ball")) :: any
local FindsConfig = require(Config:WaitForChild("Finds")) :: any
local NetConfig = require(Config:WaitForChild("Net")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any

local FindMarker = require(script:WaitForChild("FindMarker"))
local FindView = require(script:WaitForChild("FindView"))
local UiFolder = script.Parent.Parent:WaitForChild("Ui")
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))

local REMOTE = "FindUpdate"
local SECRET = "Secret"

local Visual = FindsConfig.Visual
local names = FindsConfig.DiagnosticAttributes

local FindController = {}

local started = false
local player = Players.LocalPlayer

type Shown = { attachment: Attachment, marker: FindMarker.WorldMarker }
type InBall = { attachment: Attachment, marker: FindMarker.BallMarker }
local spawned: { [number]: Shown } = {}
local ballFinds: { string } = {}
local inBall: { InBall } = {}
local scale = 1 -- of the badges, as for the rest of the UI
local ownBall: BasePart? = nil
local ballSizeConnection: RBXScriptConnection? = nil

local function publish()
	local count = 0
	for _ in spawned do
		count += 1
	end
	player:SetAttribute(names.ClientVisible, count)
	player:SetAttribute(names.ClientInBall, #inBall)
end

local function removeSpawned(slot: number)
	local shown = spawned[slot]
	if shown then
		spawned[slot] = nil
		shown.attachment:Destroy()
	end
end

local function showSpawned(slot: number, findId: string, position: Vector3)
	removeSpawned(slot)
	local attachment = Instance.new("Attachment")
	attachment.Name = `Find_{slot}`
	attachment.Parent = Workspace.Terrain
	attachment.WorldPosition = position + Vector3.new(0, Visual.HeightAboveGround, 0)
	attachment:SetAttribute("FindId", findId)
	attachment:SetAttribute("Point", position)
	local marker = FindMarker.world(findId, slot, scale)
	marker.gui.Parent = attachment
	spawned[slot] = { attachment = attachment, marker = marker }
end

local function placeInBall()
	local ball = ownBall
	if ball == nil then
		return
	end
	local diameter = ball.Size.X
	local size = FindView.inBallSize(Visual, diameter)
	for index, shown in inBall do
		local direction = FindView.inBallDirection(index, Visual.MaxInBall)
		shown.attachment.Position = Vector3.new(direction.x, direction.y, direction.z) * (diameter / 2)
		shown.marker.resize(size)
	end
end

-- Draws the finds that are in the ball but not drawn yet. A pickup adds one marker and leaves the
-- others alone; past MaxInBall it adds none.
local function fillBall()
	local ball = ownBall
	if ball and ball.Parent then
		for index = #inBall + 1, FindView.shownInBall(Visual, #ballFinds) do
			local attachment = Instance.new("Attachment")
			attachment.Name = `FindInBall_{index}`
			attachment:SetAttribute("FindId", ballFinds[index])
			local marker = FindMarker.inBall(ballFinds[index])
			marker.gui.Parent = attachment
			attachment.Parent = ball
			inBall[index] = { attachment = attachment, marker = marker }
		end
		placeInBall()
	end
end

local function emptyBall()
	for _, shown in inBall do
		shown.attachment:Destroy()
	end
	inBall = {}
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
	emptyBall()
	fillBall()
	publish()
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
			fillBall()
		end
	elseif action == "ClearBall" then
		ballFinds = {}
		emptyBall()
	elseif action == "Reset" then
		for shownSlot in spawned do
			removeSpawned(shownSlot)
		end
	end
	publish()
end

-- The badges follow the UI scale. An empty ScreenGui gives the same screen size as every other
-- screen uses.
local function watchScreen()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FindMarkerScale"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	local function measure()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local screen = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
		local nextScale = Layout.scale(screen, Theme.Config)
		if nextScale ~= scale then
			scale = nextScale
			for _, shown in spawned do
				shown.marker.rescale(scale)
			end
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	gui.Parent = player:WaitForChild("PlayerGui")
	measure()
end

function FindController.Start()
	if started then
		return
	end
	started = true
	publish()
	watchScreen()
	local remote = Net.waitForRemote(REMOTE) :: any
	remote.OnClientEvent:Connect(onUpdate)
	task.spawn(watchBalls)
end

return FindController
