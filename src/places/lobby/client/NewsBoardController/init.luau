--!strict
-- The Lobby news board (concept 7.1; ADR 0009, ADR 0015, ADR 0027). Puts a SurfaceGui on the Front
-- face of every `NewsBoard` part that streams in: the latest update (Config.Lobby.News.LastUpdate)
-- and a countdown to the next (Workspace attribute LobbyNewsNextUpdateAt, written by the server).
-- The text changes once a second while a date lies ahead, and not at all otherwise. Display only.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local LobbyConfig = require(Config:WaitForChild("Lobby")) :: any
local MapConfig = require(Config:WaitForChild("Map")) :: any
local LobbyAttributes = require(Shared:WaitForChild("LobbyAttributes"))

local Client = script.Parent.Parent
local Theme = require(Client:WaitForChild("Ui"):WaitForChild("Theme"))
local NewsBoardView = require(script:WaitForChild("NewsBoardView"))
local NewsText = require(script:WaitForChild("NewsText"))

local config = LobbyConfig.Display.NewsBoard

local GUI_NAME = "NewsBoardGui"

local NewsBoardController = {}

function NewsBoardController.Start()
	local boards: { [Instance]: { gui: SurfaceGui, view: NewsBoardView.NewsBoardView } } = {}
	local token = 0

	local function refresh()
		token += 1 -- ends the timer of the refresh before
		if next(boards) == nil then
			return
		end
		local lines = NewsText.lines(
			LobbyConfig.News.LastUpdate,
			Workspace:GetAttribute(LobbyAttributes.NEWS_NEXT_UPDATE_AT),
			-- Server time, so a wrong device clock does not shift the countdown.
			Workspace:GetServerTimeNow(),
			config.Text.ComingSoon,
			Theme.Config.Text.Missing
		)
		for _, board in boards do
			board.view.set(lines)
		end
		if lines.changesIn then
			local mine = token
			task.delay(lines.changesIn, function()
				if mine == token then
					refresh()
				end
			end)
		end
	end

	local function bind(instance: Instance)
		if not instance:IsA("BasePart") or boards[instance] then
			return
		end
		local part = instance :: BasePart
		local gui = Instance.new("SurfaceGui")
		gui.Name = GUI_NAME
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = config.CanvasHeight / part.Size.Y
		gui.LightInfluence = 0
		gui.Active = false
		gui.ResetOnSpawn = false
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		local view = NewsBoardView.new(part.Size.X * config.CanvasHeight / part.Size.Y)
		view.root.Parent = gui
		boards[instance] = { gui = gui, view = view }
		refresh()
		gui.Parent = part
	end

	CollectionService:GetInstanceAddedSignal(MapConfig.Tags.NewsBoard):Connect(bind)
	CollectionService:GetInstanceRemovedSignal(MapConfig.Tags.NewsBoard):Connect(function(instance: Instance)
		local board = boards[instance]
		if board then
			boards[instance] = nil
			board.gui:Destroy()
		end
	end)
	for _, instance in CollectionService:GetTagged(MapConfig.Tags.NewsBoard) do
		bind(instance)
	end
	Workspace:GetAttributeChangedSignal(LobbyAttributes.NEWS_NEXT_UPDATE_AT):Connect(refresh)
end

return NewsBoardController
