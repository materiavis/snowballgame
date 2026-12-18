--!strict
-- Content of the Upgrades window (concept 7.8, ADR 0008 `UpgradesWindow.Content`, ADR 0010):
-- one card per upgrade with picture, level x/MaxLevel, effect now -> after the next level, and the
-- buy button with its price. The cards scroll, so the window can stay small on phones.
--
-- Display only. Levels, coins and the load status are server-written player attributes; the
-- buy button sends only the upgrade id through the UpgradeBuy remote, and the server decides. It
-- waits until the server has raised the level (Components.Request), never longer than its timeout.
-- Locked rows show "Coming soon"; a greyed button shows the missing amount instead of sending.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local LoadStatus = require(UiFolder:WaitForChild("LoadStatus"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UpgradeUi = require(Shared:WaitForChild("Config"):WaitForChild("UpgradeUi")) :: any
local UpgradesConfig = require(Shared:WaitForChild("Config"):WaitForChild("Upgrades")) :: any
local Formulas = require(Shared:WaitForChild("Formulas")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any
local UpgradeAttributes = require(Shared:WaitForChild("UpgradeAttributes"))
local UpgradeRow = require(script.Parent:WaitForChild("UpgradeRow"))
local UpgradesView = require(script.Parent:WaitForChild("UpgradesView"))

local Ui = Theme.Config

local REMOTE = "UpgradeBuy"
local COINS_ATTRIBUTE = "Coins"
local STATUS_ATTRIBUTE = "DataLoadStatus"

export type Panel = {
	-- Positions the rows in the window's content box, which the caller has placed before.
	layout: (width: number, button: number, scale: number) -> (),
}
type Entry = {
	view: UpgradeRow.UpgradeRow,
	row: UpgradesView.Row?,
	level: any, -- the server's level attribute
	asked: number?, -- the level when the last request went out
}

local UpgradesPanel = {}

function UpgradesPanel.build(content: Frame): Panel
	local player = Players.LocalPlayer
	local z = Ui.ZIndex.Window + 4

	-- The rows are built once and only change their texts, so the list never loses its place.
	local scroll = Components.ScrollArea.new("Rows", z)
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.Parent = content
	local state = Components.StatePanel.new("LoadState", z)
	state.root.Parent = content

	local remote: RemoteEvent? = nil
	task.spawn(function()
		remote = Net.waitForRemote(REMOTE) :: RemoteEvent
	end)

	local entries: { [string]: Entry } = {}
	for index, id in UpgradesConfig.Order do
		local view = UpgradeRow.new(id, z)
		view.frame.LayoutOrder = index
		view.frame.Parent = scroll
		local entry: Entry = { view = view, row = nil, level = nil, asked = nil }
		entries[id] = entry

		view.buy.onActivated(function()
			local row = entry.row
			if row == nil or not row.canBuy then
				return
			end
			view.say(nil)
			view.request.start(function()
				entry.asked = entry.level
				-- Only the id is sent. Without the remote nothing can answer: the timeout says so.
				if remote then
					remote:FireServer(id)
				end
			end)
		end)
		-- A greyed button never sends; it says why.
		view.buy.root.Activated:Connect(function()
			local row = entry.row
			if row == nil or view.buy.state() ~= "Disabled" then
				return
			end
			if row.missingText then
				view.say(row.missingText, false)
			else
				view.say(Ui.Text.StillLoading, nil, "Waiting") -- orange means failure (ADR 0020)
			end
		end)
	end

	local function refresh()
		local status = player:GetAttribute(STATUS_ATTRIBUTE)
		local failed = LoadStatus.hint(status, Ui)
		scroll.Visible = failed == nil
		if failed then
			state.show("Error", failed)
		else
			state.hide()
		end
		local levels: { [string]: any } = {}
		for _, id in UpgradesConfig.Order do
			levels[id] = player:GetAttribute(UpgradeAttributes.level(id))
		end
		local rows = UpgradesView.rows({
			upgrades = UpgradesConfig,
			formulas = Formulas.Upgrades,
			formatPrice = NumberFormat.price,
			ui = { Text = Ui.Text, UpgradeRows = UpgradeUi.UpgradeRows },
			status = status,
			coins = player:GetAttribute(COINS_ATTRIBUTE),
			levels = levels,
		})
		for _, row in rows do
			local entry = entries[row.id]
			entry.row = row
			entry.level = levels[row.id]
			-- A level lowered during the wait: the purchase that follows counts from there.
			if type(entry.asked) == "number" and type(entry.level) == "number" then
				entry.asked = math.min(entry.asked, entry.level)
			end
			-- The server raised the level: the purchase went through, also after the timeout. The
			-- coins change first, so they say nothing about it.
			if type(entry.asked) == "number" and type(entry.level) == "number" and entry.level > entry.asked then
				entry.asked = nil
				entry.view.request.confirm()
				entry.view.say(nil)
			end
			entry.view.set(row)
			-- A shown message follows the balance, and goes once the row can be bought.
			if row.missingText then
				entry.view.update(row.missingText, false)
			elseif row.state ~= "Unavailable" then
				entry.view.say(nil)
			end
		end
	end

	local function layout(width: number, button: number, scale: number)
		local height = content.Size.Y.Offset
		local list = UpgradesView.layout({
			width = width,
			height = height,
			button = button,
			scale = scale,
			rows = #UpgradesConfig.Order,
			config = UpgradeUi.UpgradesWindow,
			textSize = Ui.TextSize,
			tag = UpgradeUi.Tag,
			bar = Components.ScrollArea.BAR,
		})
		for index, id in UpgradesConfig.Order do
			entries[id].view.layout(list, index, scale)
		end
		scroll.CanvasSize = UDim2.fromOffset(0, list.canvas)
		state.layout(0, 0, width, height, scale)
	end

	player:GetAttributeChangedSignal(COINS_ATTRIBUTE):Connect(refresh)
	player:GetAttributeChangedSignal(STATUS_ATTRIBUTE):Connect(refresh)
	for _, id in UpgradesConfig.Order do
		player:GetAttributeChangedSignal(UpgradeAttributes.level(id)):Connect(refresh)
	end
	refresh()

	return table.freeze({ layout = layout })
end

return table.freeze(UpgradesPanel)
