--!strict
-- TravelController (all Places, ADR 0011 and 0025): says in the shared pop-up what a travel does, and
-- gives the Simulator "Lobby" button (#90) one call, TravelController.RequestLobby(). It only shows
-- and requests; the server decides everything.
--   travelling    while the profile is handed over (DataLoadStatus "Teleported")
--   trying again  the server's notice; stays until the next one or until the travel is over
--   failed        the server's notice, for MessageSeconds
-- There is one message at a time (PopupController.message), so a travel never stands on top of
-- another message, and nothing stays when it is over.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedConfig = Shared:WaitForChild("Config")
local TravelConfig = require(SharedConfig:WaitForChild("Travel")) :: any
local UiConfig = require(SharedConfig:WaitForChild("Ui")) :: any
local LobbyAttributes = require(Shared:WaitForChild("LobbyAttributes")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local PopupController = require(script.Parent:WaitForChild("PopupController"))

local STATUS_ATTRIBUTE = "DataLoadStatus"
local STATE_ATTRIBUTE = "TravelState" -- Studio only (ADR 0011)

local TravelController = {}

local started = false
-- The message of a travel that still runs.
local standing: PopupController.Message? = nil
local standingKey: string? = nil -- of Config.Travel.Messages, nil for "Teleporting…"
-- A notice that just came: a "Loaded" until then belongs to the failed attempt before it.
local noticeUntil = 0
local lastStatus: any = nil

local function endStanding()
	if standing then
		standing.close() -- does nothing once another message took its place
		standing = nil
	end
end

-- Unless another message takes over first.
local function endStandingSoon()
	local ended = standing
	task.delay(TravelConfig.MessageGraceSeconds, function()
		if standing == ended then
			endStanding()
		end
	end)
end

local function show(kind: string, text: string, stays: boolean, key: string?)
	standing = nil
	standingKey = key
	local message = PopupController.message({
		kind = kind,
		text = text,
		seconds = if stays then nil else TravelConfig.MessageSeconds,
	})
	if stays then
		standing = message
		task.delay(TravelConfig.MessageMaxSeconds, function()
			if standing == message then
				endStanding()
			end
		end)
	end
end

local function onNotice(key: any)
	-- Only known keys are shown, so the server never sends free text to the screen.
	local text = if type(key) == "string" then TravelConfig.Messages[key] else nil
	if type(text) ~= "string" then
		return
	end
	local look = TravelConfig.MessageLooks[key]
	noticeUntil = os.clock() + TravelConfig.MessageGraceSeconds
	show(look.Kind, text, look.Stays, key)
end

local function onStatus(player: Player)
	local status, before = player:GetAttribute(STATUS_ATTRIBUTE), lastStatus
	lastStatus = status
	if status == before then
		return
	end
	if status == "Teleported" then
		-- The second save worked. A retried teleport keeps its message, and the portals of the Lobby
		-- have their own.
		local saved = standing ~= nil and standingKey == "SaveRetry"
		local inPortal = player:GetAttribute(LobbyAttributes.PORTAL_STATE) == "Travelling"
		if saved or (standing == nil and not inPortal) then
			show("Waiting", UiConfig.Text.PortalTravelling, true)
		end
	elseif status == "Loaded" and standing then
		-- The player is still here and has the profile. Right after a notice this is only the profile
		-- coming back from the attempt that failed, and the travel goes on.
		if before ~= "Teleported" or os.clock() >= noticeUntil then
			endStandingSoon()
		end
	end
end

function TravelController.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	lastStatus = player:GetAttribute(STATUS_ATTRIBUTE)
	player:GetAttributeChangedSignal(STATUS_ATTRIBUTE):Connect(function()
		onStatus(player)
	end)
	-- In Studio the player stays after a travel that worked, and the profile is given away and
	-- taken back in one step, which the client cannot see.
	player:GetAttributeChangedSignal(STATE_ATTRIBUTE):Connect(function()
		if player:GetAttribute(STATE_ATTRIBUTE) == "Done" and standing then
			endStandingSoon()
		end
	end)
	local remote = Net.waitForRemote("TravelNotice") :: RemoteEvent
	remote.OnClientEvent:Connect(onNotice)
end

-- For the Simulator "Lobby" button (#90). The server refuses it elsewhere and while a travel is
-- already running, so pressing twice is harmless.
function TravelController.RequestLobby()
	local remote = Net.waitForRemote("TravelRequestLobby") :: RemoteEvent
	remote:FireServer()
end

return TravelController
