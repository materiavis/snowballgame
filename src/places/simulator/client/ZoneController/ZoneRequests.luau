--!strict
-- The only zone requests a client sends (#39, ADR 0014): a zone number on ZoneUnlock or
-- ZoneTeleport. Never a price, a size or a position; ZoneService decides everything again.
-- It also reads how the server answered (#198): a pop-up for a refusal, and for a teleport the own
-- ball that the server puts down at the zone start.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BallConfig = require(Shared:WaitForChild("Config"):WaitForChild("Ball")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any

local UNLOCK_REMOTE = "ZoneUnlock"
local TELEPORT_REMOTE = "ZoneTeleport"
local POPUP_REMOTE = "Popup"

local ZoneRequests = {}

function ZoneRequests.unlock(zone: number)
	local remote = Net.waitForRemote(UNLOCK_REMOTE) :: RemoteEvent
	remote:FireServer(zone)
end

function ZoneRequests.teleport(zone: number)
	local remote = Net.waitForRemote(TELEPORT_REMOTE) :: RemoteEvent
	remote:FireServer(zone)
end

-- Calls fn(key, number) for every pop-up of the server. PopupController shows it; the windows only
-- learn that their request was answered.
function ZoneRequests.onPopup(fn: (key: string, value: number?) -> ())
	task.spawn(function()
		local remote = Net.waitForRemote(POPUP_REMOTE) :: RemoteEvent
		remote.OnClientEvent:Connect(function(key: any, value: any)
			if type(key) == "string" then
				fn(key, if type(value) == "number" then value else nil)
			end
		end)
	end)
end

-- Calls fn() once the server has moved this player to a zone start: it then puts the own ball down
-- in front of the character and counts that on the ball. BallZone alone says less: it changes
-- before the move, which can still fail, and not at all for the zone the player is in. Returns a
-- function that stops watching.
function ZoneRequests.onMoved(fn: () -> ()): () -> ()
	local folder = Workspace:FindFirstChild(BallConfig.FolderName)
	for _, child in if folder then folder:GetChildren() else {} do
		if child:GetAttribute(BallConfig.OwnerAttribute) == Players.LocalPlayer.UserId then
			local connection = child:GetAttributeChangedSignal(BallConfig.PlacementsAttribute):Connect(fn)
			return function()
				connection:Disconnect()
			end
		end
	end
	return function() end
end

return table.freeze(ZoneRequests)
