--!strict
-- Content of the pets window (concept 7.9, ADR 0008 `PetsWindow.Content`, ADR 0013): the values
-- in the title band, a grid of pets and a bar for the chosen one. This module reads the server's
-- player attributes, keeps what is chosen and sends the one request; PetsView decides texts,
-- order and layout.
--
-- Display only. The Equip button sends `PetEquip(uid, equipped)` for the chosen pet, and only
-- when its state says so; with full slots it sends nothing. The server decides, and the pet
-- changes here when its attribute does.
--
-- Playtest handles: PetsWindow.Line.Chips and PetsWindow.Multiplier (narrow windows),
-- PetsWindow.Content.Grid.<uid> (attributes State = Equipped, Equip or SlotsFull, and Kind; only
-- rows near the view exist), PetsWindow.Content.Detail.{PetName, Rarity, SlotsFullHint, Message,
-- Equip} (attribute Uid), PetsWindow.Content.State (attribute Kind = Empty or Error).
-- PetsWindow.Content carries the attribute Mode (Loading, Error, Empty, Pets).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any
local PetUi = require(Shared:WaitForChild("Config"):WaitForChild("PetUi")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any
local PetCatalogue = require(Shared:WaitForChild("PetCatalogue")) :: any
local PetCodec = require(Shared:WaitForChild("PetCodec"))
local Rarity = require(Shared:WaitForChild("Rarity")) :: any
local PetDetail = require(script.Parent:WaitForChild("PetDetail"))
local PetGrid = require(script.Parent:WaitForChild("PetGrid"))
local PetsHeader = require(script.Parent:WaitForChild("PetsHeader"))
local PetsView = require(script.Parent:WaitForChild("PetsView"))

local Ui = Theme.Config
local View = PetUi.PetsWindow

local REMOTE = "PetEquip"
local STATUS_ATTRIBUTE = "DataLoadStatus"

export type Panel = {
	setOpen: (open: boolean) -> (),
	layout: (width: number, height: number, button: number, scale: number) -> (),
}

local PetsPanel = {}

local deps: PetsView.Deps = {
	catalogue = PetCatalogue,
	rarity = Rarity,
	number = NumberFormat.number,
	text = Ui.Text,
	config = View,
}

function PetsPanel.build(window: Components.Window): Panel
	local player = Players.LocalPlayer
	local names = PetsConfig.Attributes
	local z = Ui.ZIndex.Window + 4
	local content = window.content

	local remote: RemoteEvent? = nil
	task.spawn(function()
		remote = Net.waitForRemote(REMOTE) :: RemoteEvent
	end)

	local isOpen = false
	local cells: { PetsView.Cell } = {}
	local order: { string }? = nil -- uids as shown; nil sorts anew
	local selected: string? = nil
	-- What was asked for. Kept after a timeout, so a late answer still takes the message away.
	local pending: { uid: string, equipped: boolean }? = nil
	local message: PetDetail.Message? = nil

	local render: () -> ()

	local header = PetsHeader.new(window)
	local detail: PetDetail.PetDetail
	detail = PetDetail.new(z, function()
		local current = PetsView.find(cells, selected)
		if current == nil or current.state == "SlotsFull" then
			return
		end
		pending = { uid = current.uid, equipped = not current.equipped }
		detail.request.start(function()
			-- Only the uid and the wanted state are sent. Without the remote the request times out.
			if remote then
				remote:FireServer(current.uid, not current.equipped)
			end
		end)
	end, function(nextMessage: PetDetail.Message?)
		message = nextMessage
		render()
	end)
	detail.root.Parent = content

	local grid = PetGrid.new(z, function(uid: string)
		selected = uid
		render()
	end, detail.equip, window.close)
	grid.root.Parent = content

	local state = Components.StatePanel.new("State", z)
	state.root.Parent = content

	render = function()
		if not isOpen then
			return -- everything is drawn when the window opens
		end
		local status = player:GetAttribute(STATUS_ATTRIBUTE)
		local inventory = player:GetAttribute(names.Inventory)
		local slots = player:GetAttribute(names.Slots)
		local size = player:GetAttribute(names.InventorySize)
		local entries = PetCodec.decodeInventory(inventory)
		local mode = PetsView.mode(status, inventory, slots, size, #entries)
		content:SetAttribute("Mode", mode)
		header.set(
			PetsView.header(
				entries,
				slots,
				player:GetAttribute(PetsConfig.MultiplierAttribute),
				size,
				mode == "Pets" or mode == "Empty",
				deps
			)
		)

		if mode == "Pets" then
			cells = PetsView.cells(entries, slots, deps, order)
			local uids = {}
			for _, cell in cells do
				table.insert(uids, cell.uid)
			end
			order = uids
			local chosen = PetsView.find(cells, selected) or PetsView.firstChoice(cells)
			selected = if chosen then chosen.uid else nil
			local waiting = if pending and detail.request.phase() == "Waiting" then pending.uid else nil
			state.hide()
			grid.show(cells, selected, waiting)
			if chosen then
				-- A message about another pet would be misleading here.
				local isAbout = pending ~= nil and pending.uid == chosen.uid
				detail.show(chosen, if isAbout then message else nil)
			else
				detail.hide()
			end
			return
		end
		cells = {}
		if mode == "Loading" then
			state.hide()
			grid.showLoading()
			detail.showLoading()
		else
			grid.hide()
			detail.hide()
			if mode == "Empty" then
				state.show("Empty", Ui.Text.PetsEmpty, View.CountIcon)
			else
				state.show("Error", Ui.Text.LoadFailed)
			end
		end
	end

	-- The server's answer is the changed inventory. A pet that is gone needs no answer any more.
	local function checkAnswer()
		local asked = pending
		if asked == nil or player:GetAttribute(STATUS_ATTRIBUTE) ~= "Loaded" then
			return
		end
		for _, entry in PetCodec.decodeInventory(player:GetAttribute(names.Inventory)) do
			if entry.uid == asked.uid and entry.equipped ~= asked.equipped then
				return
			end
		end
		pending = nil
		detail.request.confirm()
	end

	for _, name in
		{ STATUS_ATTRIBUTE, names.Inventory, names.Slots, names.InventorySize, PetsConfig.MultiplierAttribute }
	do
		player:GetAttributeChangedSignal(name):Connect(function()
			checkAnswer()
			render()
		end)
	end

	return {
		setOpen = function(open: boolean)
			isOpen = open
			if open then
				order, selected = nil, nil
				grid.open()
				render()
			end
		end,
		layout = function(width: number, height: number, button: number, scale: number)
			local gap = Layout.px(Ui.Gap, scale)
			-- The content box cuts off what lies outside it, so the button's frame needs room.
			local frame = Theme.Tokens.Stroke.Normal
			local top = height - button - frame
			local wide = PetsView.isWide(width, scale, View)
			header.layout(scale)
			grid.layout({ x = 0, y = 0, width = width, height = math.max(0, top - gap) }, scale)
			detail.layout({ x = 0, y = top, width = width - frame, height = button }, scale, wide)
			state.layout(0, 0, width, height, scale)
			render()
		end,
	}
end

return table.freeze(PetsPanel)
