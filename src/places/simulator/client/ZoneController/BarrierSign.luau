--!strict
-- The sign above a barrier (#198, ADR 0022, concept 7.6): which zone it opens and for how much.
-- A lock while the coins are missing, an open lock and a green edge once they are enough, and a
-- lock with "Coming soon" at a barrier that cannot open yet. So the state never hangs on colour.
--
-- Everything is sized in studs, so it reads like a sign in the world. Between the distance limits
-- of Config.ZoneUi it scales with the world; beyond them it keeps its size on the screen.
--
-- Playtest handle: BillboardGui BarrierLabel (attribute State: Locked, Affordable, ComingSoon) with
-- Zone, Price and Soon.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local ZoneUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("ZoneUi")) :: any
local ZoneView = require(script.Parent:WaitForChild("ZoneView"))

export type BarrierSign = {
	gui: BillboardGui,
	-- nil hides the sign.
	set: (state: ZoneView.SignState?, zone: number, priceText: string) -> (),
	-- From this distance on it keeps its size on the screen (ZoneLayout.signLimit).
	setLimit: (distance: number) -> (),
}

local config = ZoneUi.Label
local Style = Components.Style
local LABEL_NAME = "BarrierLabel"

local BarrierSign = {}

-- `offset` is the middle of the sign from its parent, in studs.
function BarrierSign.new(offset: Vector3): BarrierSign
	local gui = Instance.new("BillboardGui")
	gui.Name = LABEL_NAME
	gui.Size = UDim2.fromScale(config.WidthStuds, config.HeightStuds)
	gui.StudsOffset = offset
	gui.MaxDistance = config.MaxDistance
	gui.DistanceLowerLimit = config.DistanceLowerLimit
	gui.LightInfluence = 0
	gui.Active = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- The middle of the sign is level with the top of the half transparent barrier. Without this the
	-- price would stand behind the ice.
	gui.AlwaysOnTop = true

	-- Three plates instead of strokes: a stroke has a fixed width in pixels.
	local function plate(name: string, colour: Color3, zIndex: number): Frame
		local frame = Style.frame(name, colour, zIndex)
		Style.corner(frame, UDim.new(config.Corner / config.HeightStuds, 0))
		frame.Parent = gui
		return frame
	end
	local outline = plate("Outline", Theme.Colours.Outline, 1)
	local border = plate("Border", Theme.Colours.Snow, 2)
	local face = plate("Face", Theme.Surface, 3)
	Style.gradient(face, Style.Sequence.Panel)

	local lockSlot = Style.frame("LockSlot", nil, 4)
	lockSlot.Parent = gui
	local lock = Components.Icon.new("Lock", 4)
	lock.root.Parent = lockSlot

	local function text(name: string, colour: Color3, autoLocalize: boolean): TextLabel
		local label = Style.label(name, "", 1, 4, { display = true, autoLocalize = autoLocalize })
		-- The box sets the size here, in studs, not a text size in pixels.
		local maximum = label:FindFirstChildOfClass("UITextSizeConstraint")
		if maximum then
			maximum:Destroy()
		end
		label.TextWrapped = false
		label.TextColor3 = colour
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = gui
		return label
	end
	local zoneLabel = text("Zone", Theme.Text, false)
	local priceLabel = text("Price", Theme.Colours.Coins, false)
	local soonLabel = text("Soon", Theme.TextMuted, true)
	soonLabel.Text = ZoneUi.Text.ComingSoon
	local coinSlot = Style.frame("CoinSlot", nil, 4)
	coinSlot.Parent = gui
	Components.Icon.new("Coins", 4).root.Parent = coinSlot

	local edge = config.Outline + config.Border
	local left = edge + config.PaddingX + config.Icon + config.Gap -- of the texts
	local coin = config.CoinIcon + config.CoinGap
	local room = config.WidthStuds - left - config.PaddingX - edge
	local soon = false
	local shownWidth = -1

	-- Studs in the billboard.
	local function put(item: GuiObject, x: number, y: number, width: number, height: number)
		item.Position = UDim2.fromScale(x / config.WidthStuds, y / config.HeightStuds)
		item.Size = UDim2.fromScale(width / config.WidthStuds, height / config.HeightStuds)
	end

	-- The text's width in studs. Its box is a fixed share of the sign, so this holds at any distance.
	local function studs(label: TextLabel, box: number): number
		local pixels = label.AbsoluteSize.X
		return if pixels > 0 then math.min(box, label.TextBounds.X / pixels * box) else 0
	end

	local function place()
		local second = if soon then studs(soonLabel, room) else coin + studs(priceLabel, room - coin)
		local width = left + math.max(studs(zoneLabel, room), second) + config.PaddingX + edge
		-- Text sizes move in whole pixels, so the share of the box steps a little with the distance.
		-- The plate only follows a clear change, else it would twitch while the player walks.
		if width <= shownWidth and width > shownWidth * (1 - config.ShrinkFrom) then
			return
		end
		shownWidth = width
		local x, height = (config.WidthStuds - width) / 2, config.HeightStuds
		put(outline, x, 0, width, height)
		put(border, x + config.Outline, config.Outline, width - 2 * config.Outline, height - 2 * config.Outline)
		put(face, x + edge, edge, width - 2 * edge, height - 2 * edge)
		put(lockSlot, x + edge + config.PaddingX, (height - config.Icon) / 2, config.Icon, config.Icon)

		local titleHeight = config.TitleSize * ZoneUi.DisplayLine
		local secondHeight = (if soon then config.SoonSize else config.PriceSize) * ZoneUi.DisplayLine
		local y = (height - titleHeight - secondHeight + config.LineOverlap) / 2
		local secondY = y + titleHeight - config.LineOverlap
		put(zoneLabel, x + left, y, room, titleHeight)
		put(soonLabel, x + left, secondY, room, secondHeight)
		put(coinSlot, x + left, secondY + (secondHeight - config.CoinIcon) / 2, config.CoinIcon, config.CoinIcon)
		put(priceLabel, x + left + coin, secondY, room - coin, secondHeight)
	end

	for _, label in { zoneLabel, priceLabel, soonLabel } do
		label:GetPropertyChangedSignal("TextBounds"):Connect(place)
	end
	place()

	return table.freeze({
		gui = gui,
		setLimit = function(distance: number)
			gui.DistanceUpperLimit = distance
		end,
		set = function(state: ZoneView.SignState?, zone: number, priceText: string)
			gui.Enabled = state ~= nil
			gui:SetAttribute("State", state)
			if state == nil then
				return
			end
			local affordable = state == "Affordable"
			lock.set(if affordable then "Unlock" else "Lock")
			border.BackgroundColor3 = if affordable then Theme.Colours.Success else Theme.Colours.Snow
			zoneLabel.Text = ZoneView.fill(ZoneUi.Text.Zone, { zone = zone })
			priceLabel.Text = priceText
			if soon ~= (state == "ComingSoon") then
				soon = not soon
				shownWidth = -1
			end
			soonLabel.Visible = soon
			priceLabel.Visible = not soon
			coinSlot.Visible = not soon
			place()
		end,
	})
end

return table.freeze(BarrierSign)
