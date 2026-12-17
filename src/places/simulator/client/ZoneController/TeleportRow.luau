--!strict
-- One zone in the teleport window (#198, ADR 0022): number badge, name, a line under it ("You are
-- here", or a message about the last request), and a pin or the spinner. The whole row is the
-- button. Display only; TeleportWindow decides what it shows.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local ButtonState = require(UiFolder:WaitForChild("ButtonState"))
local Components = require(UiFolder:WaitForChild("Components"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local ZoneUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("ZoneUi")) :: any
local ZoneBadge = require(script.Parent:WaitForChild("ZoneBadge"))
local ZoneLayout = require(script.Parent:WaitForChild("ZoneLayout"))

local Ui = Theme.Config
local Tokens = Theme.Tokens
local Style = Components.Style

type MessageKind = "Waiting" | "Warning" | "Success"
export type Look = {
	name: string,
	here: boolean, -- the player is in this zone
	waiting: boolean, -- this row's request is on its way
	off: boolean, -- another row waits, or no teleport is possible yet
}
export type TeleportRow = {
	root: TextButton,
	set: (look: Look) -> (),
	-- Takes the place of the line under the name; nil takes it away.
	say: (kind: MessageKind?, text: string?, autoLocalize: boolean?) -> (),
	layout: (place: ZoneLayout.Rect, scale: number) -> (),
}

local TeleportRow = {}

function TeleportRow.new(zone: number, zIndex: number): TeleportRow
	local root = Instance.new("TextButton")
	root.Name = `Zone{zone}`
	root.Text = ""
	root.Font = Theme.FontDisplay
	root.ZIndex = zIndex
	root:SetAttribute("Zone", zone)
	local face = Components.Button.dress(root, UDim.new(0, Tokens.Radius.Normal))

	local badge = ZoneBadge.new(Ui.TextSize.Body, zIndex + 1)
	badge.set(zone)
	badge.root.Parent = root

	local name = Style.label("ZoneName", "", Ui.TextSize.Body, zIndex + 1, { bold = true })
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Parent = root

	local here = Style.frame("Here", nil, zIndex + 1)
	here.Parent = root
	local hereSlot = Style.frame("IconSlot", nil, zIndex + 1)
	hereSlot.Parent = here
	Components.Icon.new("Check", zIndex + 1).root.Parent = hereSlot
	local hereText = Style.label("Text", ZoneUi.Text.YouAreHere, Ui.TextSize.Caption, zIndex + 1, { bold = true })
	hereText.TextColor3 = Theme.Colours.Select
	hereText.TextXAlignment = Enum.TextXAlignment.Left
	hereText.Parent = here

	local line = Components.MessageLine.new("MessageLine", zIndex + 1)
	-- A plate, because orange on the row's face is too weak once the mouse brightens it.
	line.root.BackgroundColor3 = Theme.Surface
	line.root.BackgroundTransparency = 0
	Style.corner(line.root, UDim.new(0, Tokens.Radius.Small))
	line.root.Parent = root

	local pin = Style.frame("Pin", nil, zIndex + 1)
	pin.Parent = root
	local pinIcon = Components.Icon.new("ZoneTeleport", zIndex + 1)
	pinIcon.root.Parent = pin

	local look: Look = { name = "", here = false, waiting = false, off = false }
	local talking = false
	local spots: ZoneLayout.Row? = nil
	local stopSpin: (() -> ())? = nil

	local function render()
		local state: ButtonState.State = if look.waiting
			then "Waiting"
			elseif look.off then "Disabled"
			elseif look.here then "Selected"
			else "Normal"
		face.apply("Secondary", state)
		root:SetAttribute("State", state) -- readable for playtests
		name.Text = look.name
		name.TextColor3 = root.TextColor3
		here.Visible = look.here and not talking
		line.root.Visible = talking
		-- The message may use the pin's place; the spinner never shows together with a message.
		local noPin = spots ~= nil and spots.pinOnBadge
		pin.Visible = look.waiting or not (look.here or talking or noPin)
		pinIcon.set(if look.waiting then "Waiting" else "ZoneTeleport")
		pinIcon.setTransparency(if look.off then Tokens.IconButton.DisabledIconTransparency else 0)
		if look.waiting and stopSpin == nil then
			stopSpin = Components.Motion.spin(pinIcon.root)
		elseif not look.waiting and stopSpin then
			stopSpin()
			stopSpin = nil
		end
		if spots then
			Style.place(name, if talking then spots.nameAbove elseif look.here then spots.name else spots.nameAlone)
			badge.root.Visible = not (talking and spots.messageAlone) and not (look.waiting and noPin)
		end
	end

	return table.freeze({
		root = root,
		set = function(nextLook: Look)
			look = nextLook
			render()
		end,
		say = function(kind: MessageKind?, text: string?, autoLocalize: boolean?)
			talking = kind ~= nil
			if kind and text then
				line.show(kind, text, nil, autoLocalize)
			else
				line.hide()
			end
			render()
		end,
		layout = function(place: ZoneLayout.Rect, scale: number)
			Style.place(root, place)
			local lip = math.ceil(place.height * Tokens.Gradient.LipFraction)
			local row = ZoneLayout.row(place.width, place.height, lip, scale, ZoneUi, Ui.TextSize)
			spots = row
			Style.place(badge.root, row.badge)
			Style.place(pin, row.pin)
			Style.place(here, row.below)
			local icon = math.min(row.below.height, math.floor(ZoneUi.TeleportWindow.HereIcon * scale + 0.5))
			local textX = icon + math.floor(ZoneUi.TeleportWindow.HereGap * scale + 0.5)
			Style.place(hereSlot, { x = 0, y = (row.below.height - icon) / 2, width = icon, height = icon })
			Style.place(hereText, { x = textX, y = 0, width = row.below.width - textX, height = row.below.height })
			Style.scaleText(root, scale)
			local message = row.message
			line.layout(message.x, message.y, message.width, message.height, scale)
			render()
		end,
	})
end

return table.freeze(TeleportRow)
