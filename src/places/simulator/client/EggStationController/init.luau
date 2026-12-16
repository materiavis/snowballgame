--!strict
-- Egg stations on the client (concept 7.9, 8.5, 6.5, ADR 0023): price and chances at every station
-- the server bound, the card at the prompt, the hatch request and the reveal. Display only: the
-- server decides price, coins, room and the roll.
--
-- Binds prompts with Config.Map.EggStation.PromptTag (the server creates them only on stations it
-- accepted; they stream in with the station). A press sends `EggHatch()` without arguments, and only
-- while the full chances of that egg stand on the screen. While they do not (a window is open, the
-- reveal runs) or a request is under way, the prompt is off on this client (EggStationView.shown).
-- The purchase is confirmed by the server's `EggLastHatch`, which also starts the reveal.
--
-- Files: EggStationView (texts, rules) and EggLayout (places) are pure; EggLabel hangs at the station,
-- EggDock stands on the screen, both show an EggCard; EggReveal runs the hatch with EggRevealParts.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local MenuController = require(Client:WaitForChild("Controllers"):WaitForChild("MenuController"))
local PopupController = require(Client:WaitForChild("Controllers"):WaitForChild("PopupController"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local MapConfig = require(Config:WaitForChild("Map")) :: any
local PetUi = require(Config:WaitForChild("PetUi")) :: any
local PetsConfig = require(Config:WaitForChild("Pets")) :: any
local RarityConfig = require(Config:WaitForChild("Rarity")) :: any
local Formulas = require(Shared:WaitForChild("Formulas")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any
local PetCatalogue = require(Shared:WaitForChild("PetCatalogue")) :: any
local PetCodec = require(Shared:WaitForChild("PetCodec"))
local Rarity = require(Shared:WaitForChild("Rarity")) :: any
local Rng = require(Shared:WaitForChild("Rng")) :: any

local EggDock = require(script:WaitForChild("EggDock"))
local EggLabel = require(script:WaitForChild("EggLabel"))
local EggReveal = require(script:WaitForChild("EggReveal"))
local EggStationView = require(script:WaitForChild("EggStationView"))

local Ui = Theme.Config
local StationUi = PetUi.EggStation

local REMOTE = "EggHatch"
local COINS_ATTRIBUTE = "Coins"
local STATUS_ATTRIBUTE = "DataLoadStatus"
local LAST_HATCH = "EggLastHatch"

type Station = {
	prompt: ProximityPrompt,
	label: EggLabel.Label,
	egg: number?,
	open: boolean,
	title: string,
	price: number,
	rows: { EggStationView.OddsRow },
	connections: { RBXScriptConnection },
}

local EggStationController = {}

local viewDeps = {
	catalogue = PetCatalogue,
	rarity = Rarity,
	text = Ui.Text,
	multiplierDecimals = PetUi.PetsWindow.MultiplierDecimals,
	star = RarityConfig.StarSymbol,
}

local function stationOf(prompt: Instance): Instance?
	local node = prompt.Parent
	while node ~= nil and node ~= workspace do
		if CollectionService:HasTag(node, MapConfig.Tags.EggStation) then
			return node
		end
		node = node.Parent
	end
	return nil
end

function EggStationController.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local stationConfig = MapConfig.EggStation
	local stations: { [Instance]: Station } = {}

	local remote: RemoteEvent? = nil
	task.spawn(function()
		remote = Net.waitForRemote(REMOTE) :: RemoteEvent
	end)

	-- The prompt the player stands at, and the one a request is about. The second outlives the first:
	-- turning a prompt off also ends its "shown".
	local near: Instance? = nil
	local asked: Instance? = nil
	local lastUsed: Instance? = nil -- where the reveal plays, also after a late answer
	local pinToken = 0
	-- From the opening of a window until it has faded out.
	local covered = MenuController.top() ~= nil
	local coverToken = 0
	local requestMessage: EggStationView.Message? = nil
	local dock: EggDock.Dock
	local reveal: EggReveal.EggReveal
	local request: any

	local function factsOf(station: Station): EggStationView.Facts
		local inventory = player:GetAttribute(PetsConfig.Attributes.Inventory)
		return {
			loaded = player:GetAttribute(STATUS_ATTRIBUTE) == "Loaded",
			price = station.price,
			coins = player:GetAttribute(COINS_ATTRIBUTE),
			pets = if type(inventory) == "string" then #PetCodec.decodeInventory(inventory) else nil,
			room = player:GetAttribute(PetsConfig.Attributes.InventorySize),
		}
	end

	local function update()
		local revealing = reveal.isRunning()
		local isBusy = request.phase() ~= "Idle"
		local docked: Station? = nil
		for prompt, station in stations do
			local facts = factsOf(station)
			local obstacle = EggStationView.obstacle(facts)
			local shown = EggStationView.shown({
				open = station.open,
				promptShown = near == prompt,
				-- One request at a time, so no station sells during a request.
				requesting = isBusy,
				pinned = asked == prompt,
				windowOpen = covered,
				revealing = revealing,
			})
			station.prompt.Enabled = shown.prompt
			station.label.setVisible(shown.world)
			station.label.setPrice(NumberFormat.price(station.price), obstacle == nil)
			if shown.card and station.egg and (docked == nil or asked == prompt) then
				docked = station
				dock.show({
					egg = station.egg,
					title = station.title,
					price = NumberFormat.price(station.price),
					canBuy = obstacle == nil and not isBusy,
					rows = station.rows,
					message = requestMessage or EggStationView.obstacleMessage(
						obstacle,
						facts,
						NumberFormat.price,
						Ui.Text,
						Theme.Tokens.Text.Loading
					),
				})
			end
		end
		if docked == nil then
			dock.hide()
		end
	end

	dock = EggDock.new(playerGui, function(screen: Layout.Screen)
		for _, station in stations do
			station.label.layout(Layout.scale(screen, Ui), not screen.touch)
		end
	end)
	reveal = EggReveal.new(playerGui, update)

	-- The request writes on the card through update(). Its own timeout text asks to try again, which
	-- would invite a second purchase while the first answer may still come.
	request = Components.Request.new({
		waitingText = Ui.Text.EggHatching,
		line = table.freeze({
			root = dock.gui :: any,
			layout = function() end,
			show = function(kind: any, text: string)
				if kind == "Waiting" then
					requestMessage = { kind = "Waiting", text = text, autoLocalize = true }
				else
					requestMessage = { kind = "Warning", text = StationUi.Text.TimedOut, autoLocalize = true }
				end
				update()
			end,
			hide = function()
				requestMessage = nil
				-- The prompt comes back now. Keep the card until it reports again, or close it.
				pinToken += 1
				local token = pinToken
				task.delay(StationUi.PinSeconds, function()
					if token == pinToken and request.phase() == "Idle" then
						asked = nil
						update()
					end
				end)
				update()
			end,
		}),
	})

	local function refresh(prompt: Instance)
		local station = stations[prompt]
		if station == nil then
			return
		end
		local egg = prompt:GetAttribute(stationConfig.EggAttribute)
		if type(egg) ~= "number" or egg % 1 ~= 0 or egg < 1 or egg > Formulas.Pets.eggCount then
			station.egg, station.open = nil, false
			update()
			return
		end
		station.egg = egg
		station.open = prompt:GetAttribute(stationConfig.OpenAttribute) == true and PetCatalogue.isAvailable(egg)
		station.title = PetCatalogue.eggName(egg) or Ui.Text.EggStationObject
		station.price = Formulas.Pets.eggPrice(egg)
		station.rows = if station.open then EggStationView.oddsRows(egg, Rng.eggOdds(egg, false), viewDeps) else {}
		station.label.setRows({
			title = station.title,
			price = NumberFormat.price(station.price),
			canBuy = false,
			rows = station.rows,
			open = station.open,
		})
		update()
	end

	local function bind(prompt: Instance)
		if stations[prompt] or not prompt:IsA("ProximityPrompt") then
			return
		end
		local model = stationOf(prompt)
		local primary = prompt.Parent
		if model == nil or primary == nil then
			return
		end
		local anchor = model:FindFirstChild(MapConfig.LabelAnchorName, true)
		local adornee: Instance = primary
		local offset = StationUi.OffsetStuds
		local studs = Vector3.new(offset[1], offset[2], offset[3])
		if anchor and anchor:IsA("Attachment") then
			adornee = anchor
			studs = Vector3.zero
		end
		local egg = prompt:GetAttribute(stationConfig.EggAttribute)
		local label = EggLabel.new(playerGui, adornee, if type(egg) == "number" then egg else 0, studs)
		local screen = dock.screen()
		label.layout(Layout.scale(screen, Ui), not screen.touch)
		local connections = {}
		stations[prompt] = {
			prompt = prompt,
			label = label,
			egg = nil,
			open = false,
			title = "",
			price = 0,
			rows = {},
			connections = connections,
		}
		-- The server writes the egg and the open flag right after creating the prompt.
		for _, name in { stationConfig.EggAttribute, stationConfig.OpenAttribute } do
			table.insert(
				connections,
				prompt:GetAttributeChangedSignal(name):Connect(function()
					refresh(prompt)
				end)
			)
		end
		refresh(prompt)
	end

	local function unbind(prompt: Instance)
		local station = stations[prompt]
		if station then
			stations[prompt] = nil
			for _, connection in station.connections do
				connection:Disconnect()
			end
			reveal.leaveStation(station.label.adornee)
			station.label.destroy()
			if near == prompt then
				near = nil
			end
			if asked == prompt then
				asked = nil
			end
			update()
		end
	end

	local tag = stationConfig.PromptTag
	CollectionService:GetInstanceAddedSignal(tag):Connect(bind)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(unbind)
	for _, prompt in CollectionService:GetTagged(tag) do
		bind(prompt)
	end

	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
		if stations[prompt] then
			near = prompt
			update()
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
		if near == prompt then
			near = nil
			update()
		end
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		local station = stations[prompt]
		if station == nil or not station.open then
			return
		end
		if near == nil then
			-- Shown before this client had bound it. This press brings up the chances, the next one buys.
			near = prompt
			update()
			return
		end
		update()
		-- The last word on "never buy without seeing the chances", whatever the prompt did.
		if dock.shownEgg() ~= station.egg or covered or reveal.isRunning() then
			return
		end
		-- A hint from the server's attributes; the server checks again.
		if EggStationView.obstacle(factsOf(station)) ~= nil then
			dock.nudge()
			return
		end
		if request.phase() ~= "Idle" then
			return
		end
		pinToken += 1
		asked, lastUsed = prompt, prompt
		request.start(function()
			-- Without the remote nothing is sent, and the request times out.
			if remote then
				remote:FireServer()
			end
		end)
		update()
	end)

	MenuController.onWindowsChanged(function(anyOpen: boolean)
		coverToken += 1
		local token = coverToken
		if anyOpen then
			covered = true
			reveal.interrupt()
			update()
		else
			task.delay(Theme.Tokens.Motion.WindowClose, function()
				if token == coverToken then
					covered = false
					update()
				end
			end)
		end
	end)
	for _, name in
		{ COINS_ATTRIBUTE, STATUS_ATTRIBUTE, PetsConfig.Attributes.Inventory, PetsConfig.Attributes.InventorySize }
	do
		player:GetAttributeChangedSignal(name):Connect(update)
	end

	player:GetAttributeChangedSignal(LAST_HATCH):Connect(function()
		local _, kind = EggStationView.parseHatch(player:GetAttribute(LAST_HATCH))
		local view = if kind then EggStationView.reveal(kind, viewDeps) else nil
		request.confirm()
		asked = nil
		if view and covered then
			-- The window would hide the reveal. The server's pop-up shows beside the window.
			if PetUi.EggReveal.Effects[view.rarity].Big then
				PopupController.banner(view.rarity)
			end
		elseif view then
			-- The station the player used. Without one (a Studio purchase, or it streamed out) the
			-- reveal stands on the screen, because it is the only message about the new pet.
			local used = lastUsed or near
			local station = if used then stations[used] else nil
			reveal.play(
				view,
				if station then station.label else nil,
				dock.screen(),
				PetUi.EggReveal.FewerEffects or GuiService.ReducedMotionEnabled == true
			)
		end
		update()
	end)
end

return EggStationController
