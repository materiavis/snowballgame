--!strict
-- One short line next to a button or under a title: an icon and a sentence, e.g. the spinner with
-- "Hatching…" or the warning sign with "No answer. Try again.". Takes no input.

local UiFolder = script.Parent.Parent
local Theme = require(UiFolder:WaitForChild("Theme"))
local Icon = require(script.Parent:WaitForChild("Icon"))
local Motion = require(script.Parent:WaitForChild("Motion"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Kind = "Waiting" | "Warning" | "Success"
export type MessageLine = {
	root: Frame,
	-- Without `seconds` it stays until the next show() or hide(). `autoLocalize` false for a text
	-- that carries a value.
	show: (kind: Kind, text: string, seconds: number?, autoLocalize: boolean?) -> (),
	hide: () -> (),
	layout: (x: number, y: number, width: number, height: number, scale: number) -> (),
}

local MessageLine = {}

local LOOK = {
	Waiting = { icon = "Waiting", colour = "TextMuted" },
	Warning = { icon = "Warning", colour = "Warning" },
	Success = { icon = "Check", colour = "Success" },
}

function MessageLine.new(name: string, zIndex: number): MessageLine
	local root = Style.frame(name, nil, zIndex)
	root.Visible = false
	local slot = Style.frame("IconSlot", nil, zIndex + 1)
	slot.AnchorPoint = Vector2.new(0, 0.5)
	slot.Position = UDim2.fromScale(0, 0.5)
	slot.Parent = root
	local icon = Icon.new("Waiting", zIndex + 1)
	icon.root.Parent = slot
	local label = Style.label("Message", "", Ui.TextSize.Hint, zIndex + 1, { bold = true })
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = root

	local stopSpin: (() -> ())? = nil
	local token = 0

	local function clear()
		token += 1
		if stopSpin then
			stopSpin()
			stopSpin = nil
		end
	end

	local function hide()
		clear()
		root.Visible = false
	end

	return table.freeze({
		root = root,
		show = function(kind: Kind, text: string, seconds: number?, autoLocalize: boolean?)
			clear()
			local look = LOOK[kind]
			icon.set(look.icon)
			if kind == "Waiting" then
				stopSpin = Motion.spin(icon.root)
			end
			label.Text = text
			label.TextColor3 = Theme.Colours[look.colour]
			label.AutoLocalize = autoLocalize ~= false
			root:SetAttribute("Kind", kind) -- readable for playtests
			root.Visible = true
			if seconds then
				local mine = token
				task.delay(seconds, function()
					if mine == token then
						hide()
					end
				end)
			end
		end,
		hide = hide,
		layout = function(x: number, y: number, width: number, height: number, scale: number)
			Style.place(root, { x = x, y = y, width = width, height = height })
			local size = math.min(height, math.floor(Tokens.Message.Icon * scale + 0.5))
			local gap = math.floor(Tokens.Message.Gap * scale + 0.5)
			slot.Size = UDim2.fromOffset(size, size)
			label.Position = UDim2.fromOffset(size + gap, 0)
			label.Size = UDim2.new(1, -size - gap, 1, 0)
			Style.scaleText(root, scale)
		end,
	})
end

return table.freeze(MessageLine)
