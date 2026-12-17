--!strict
-- One card of the Upgrades window (#198, ADR 0010): the Instances of a row and where its texts
-- stand. What it says comes from UpgradesView.row; what a press does is UpgradesPanel's job.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Placement = require(UiFolder:WaitForChild("Placement"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local UpgradeUi =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UpgradeUi")) :: any
local UpgradesView = require(script.Parent:WaitForChild("UpgradesView"))

local Ui = Theme.Config
local Tokens = Theme.Tokens
local Style = Components.Style

type Button = typeof(Components.Button.new({ name = "", text = "", zIndex = 0 }))
type Request = typeof(Components.Request.new({}))

export type UpgradeRow = {
	frame: Frame,
	buy: Button,
	-- The wait for the server, shown on the button; its message takes the effect's place.
	request: Request,
	set: (row: UpgradesView.Row) -> (),
	layout: (layout: UpgradesView.ListLayout, index: number, scale: number) -> (),
	-- A message of the row itself, gone after `seconds`. nil takes it away.
	say: (text: string?, autoLocalize: boolean?, kind: ("Warning" | "Waiting")?) -> (),
	-- What is missing has changed: new text for that message, if it still shows; its time goes on.
	-- Takes the place of the request's message.
	update: (text: string, autoLocalize: boolean?) -> (),
}

local UpgradeRow = {}

-- "MAX" or "Coming soon" where other rows have their button: an icon beside a text, no button.
local function tag(name: string, iconName: string, text: string, textSize: number, colour: Color3, zIndex: number)
	local root = Style.frame(name, nil, zIndex)
	local display = textSize == Ui.TextSize.KeyValue
	local look = if display then UpgradeUi.Tag else UpgradeUi.LockTag
	local label = Style.label("Text", text, textSize, zIndex + 1, { display = display, bold = true })
	label.TextColor3 = colour
	label.Parent = root
	local slot = Style.frame("IconSlot", nil, zIndex + 1)
	slot.Parent = root
	Components.Icon.new(iconName, zIndex + 1).root.Parent = slot
	local function place()
		local width, height = root.Size.X.Offset, root.Size.Y.Offset
		local spot = Placement.plain(width, height, true, label.TextBounds.X, look)
		Style.place(label, spot.label)
		Style.place(slot, spot.icon)
	end
	label:GetPropertyChangedSignal("TextBounds"):Connect(place)
	return {
		root = root,
		layout = function(r: UpgradesView.Rect)
			Style.place(root, r)
			place()
		end,
	}
end

function UpgradeRow.new(id: string, zIndex: number): UpgradeRow
	local radius = UDim.new(0, Tokens.Radius.Normal)
	local frame = Style.frame(id, Theme.SurfaceRaised, zIndex)
	Style.corner(frame, radius)
	Style.stroke(frame, Theme.Colours.Edge, Tokens.Stroke.Normal)
	Style.gradient(frame, Style.Sequence.Panel)
	-- A row without a button takes the gamepad selection itself, see set().
	Style.selection(frame, radius)

	local z = zIndex + 1
	local function text(
		name: string,
		size: number,
		options: { bold: boolean?, muted: boolean?, autoLocalize: boolean? }
	): TextLabel
		local label = Style.label(name, "", size, z, options)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = frame
		return label
	end
	local pictureSlot = Style.frame("PictureSlot", nil, z)
	pictureSlot.Parent = frame
	local picture = Components.Icon.new(UpgradeUi.UpgradeRows[id].Icon, z)
	picture.root.Parent = pictureSlot
	local name = text("Name", Ui.TextSize.Body, { bold = true })
	local level = text("Level", Ui.TextSize.Caption, { muted = true, autoLocalize = false })
	local effect = text("Effect", Ui.TextSize.Hint, { bold = true, muted = true, autoLocalize = false })
	local nextEffect = text("EffectNext", Ui.TextSize.Hint, { bold = true, autoLocalize = false })
	nextEffect.TextColor3 = Theme.Colours.Success
	local unit = text("Unit", Ui.TextSize.Caption, { muted = true })
	local dot = Style.frame("Dot", Theme.TextMuted, z)
	Style.corner(dot, Style.Round)
	dot.Parent = frame

	local buy = Components.Button.new({
		name = "Buy",
		text = Ui.Text.UpgradeBuy,
		zIndex = z,
		variant = "Primary",
		price = { icon = "Coins", text = Ui.Text.Missing },
	})
	buy.root.Parent = frame
	local max = tag("Max", "Check", Ui.Text.UpgradeMax, Ui.TextSize.KeyValue, Theme.Colours.Success, z)
	max.root.Parent = frame
	local soon = tag("ComingSoon", "Lock", Ui.Text.UpgradeComingSoon, Ui.TextSize.Body, Theme.TextMuted, z)
	soon.root.Parent = frame
	local line = Components.MessageLine.new("MessageLine", z)
	line.root.Parent = frame

	local row: UpgradesView.Row? = nil
	local place: UpgradesView.ListLayout? = nil

	-- The texts that follow another text: their place depends on how wide that one is drawn.
	local function flow()
		local r = place
		if r == nil then
			return
		end
		local message = line.root.Visible
		local wide, narrow = r.mode == "Wide", r.mode == "Narrow"
		-- MAX needs less room than the button, so the longest level fits beside its unit.
		local extra = if row and row.state == "Max" then r.max.x - r.buy.x else 0

		-- Below the wide mode the sentence gets the whole width. Its sign stands on the corner of the
		-- picture, or in its place where the picture is as small as the sign.
		local sign = line.root:FindFirstChild("IconSlot") :: Frame
		local sentence = line.root:FindFirstChild("Message") :: TextLabel
		sentence.TextYAlignment = if wide then Enum.TextYAlignment.Center else Enum.TextYAlignment.Top
		if wide then
			sign.Position = UDim2.fromScale(0, 0.5)
		else
			local size = sign.Size.X.Offset
			sign.Position = UDim2.fromOffset(
				r.picture.x + r.picture.width - size - r.message.x,
				r.picture.y + math.floor((if narrow then r.picture.height else size) / 2) - r.message.y
			)
			sentence.Position = UDim2.new()
			sentence.Size = UDim2.fromScale(1, 1)
		end
		pictureSlot.Visible = not (narrow and message)
		Style.place(name, r.name)

		local hasNext = row ~= nil and row.nextText ~= nil
		Style.place(effect, r.effect)
		local nextX = r.effect.x + effect.TextBounds.X + r.gap
		local effectRight = r.effect.x + r.effect.width
		Style.place(nextEffect, {
			x = nextX,
			y = r.effect.y,
			width = math.max(0, effectRight - nextX),
			height = r.effect.height,
		})

		local unitX = r.unit.x
		if wide then
			unitX = if hasNext then nextX + nextEffect.TextBounds.X + r.gap else nextX
		elseif narrow and not r.stacked then
			local dotX = r.level.x + level.TextBounds.X + r.dot
			Style.place(dot, {
				x = dotX,
				y = r.level.y + math.floor((r.level.height - r.dot) / 2),
				width = r.dot,
				height = r.dot,
			})
			unitX = dotX + 2 * r.dot
		end
		local unitRight = r.unit.x + r.unit.width + extra
		Style.place(unit, { x = unitX, y = r.unit.y, width = math.max(0, unitRight - unitX), height = r.unit.height })

		effect.Visible = not message
		nextEffect.Visible = not message and hasNext
		unit.Visible = not message
		dot.Visible = narrow and not r.stacked and not message
		level.Visible = not (narrow and message)
	end
	for _, label in { name, effect, nextEffect, level } do
		label:GetPropertyChangedSignal("TextBounds"):Connect(flow)
	end

	-- The line carries two kinds of message: the request's and the row's own ("Need … more"). Each
	-- one only takes its own away, so an old timer never ends a newer message.
	local owner: "Request" | "Row" | nil = nil
	local token = 0
	local function show(
		nextOwner: "Request" | "Row",
		message: string,
		autoLocalize: boolean?,
		kind: ("Warning" | "Waiting")?
	)
		token += 1
		owner = nextOwner
		line.show(kind or "Warning", message, nil, autoLocalize)
		flow()
	end
	local function hide(from: "Request" | "Row")
		if owner == from then
			token += 1
			owner = nil
			line.hide()
			flow()
		end
	end
	local function say(message: string?, autoLocalize: boolean?, kind: ("Warning" | "Waiting")?)
		if message == nil then
			hide("Row")
			return
		end
		show("Row", message, autoLocalize, kind)
		local mine = token
		task.delay(UpgradeUi.UpgradesWindow.MissingMessageSeconds, function()
			if token == mine then
				hide("Row")
			end
		end)
	end
	local requestLine = {
		root = line.root,
		show = function(_kind: string, message: string, _seconds: number?, autoLocalize: boolean?)
			-- The coins went elsewhere meanwhile: that is the reason, and trying again would not help.
			if row and row.missingText then
				say(row.missingText, false)
			else
				show("Request", message, autoLocalize)
			end
		end,
		hide = function()
			hide("Request")
		end,
		layout = line.layout,
	}

	return table.freeze({
		frame = frame,
		buy = buy,
		request = Components.Request.new({ button = buy, line = requestLine :: any }),
		set = function(nextRow: UpgradesView.Row)
			row = nextRow
			local locked, atMax = nextRow.state == "Locked", nextRow.state == "Max"
			name.Text = nextRow.name
			name.TextColor3 = if locked then Theme.TextMuted else Theme.Text
			picture.setTransparency(if locked then UpgradeUi.UpgradesWindow.LockedPictureTransparency else 0)
			level.Text = nextRow.levelText
			effect.Text = nextRow.effectText
			nextEffect.Text = nextRow.nextText or ""
			unit.Text = nextRow.unitText
			local button = not locked and not atMax
			if button then
				buy.setPrice(nextRow.priceText)
				buy.setState(if nextRow.canBuy then "Normal" else "Disabled")
			end
			max.root.Visible = atMax
			soon.root.Visible = locked
			-- A gamepad reaches every row, also one without a button, and keeps its place in the list
			-- when the last level is bought.
			frame.Selectable = not button
			if not button and GuiService.SelectedObject == buy.root then
				GuiService.SelectedObject = frame
			end
			buy.root.Visible = button
			frame:SetAttribute("State", nextRow.state) -- readable for playtests
			flow()
		end,
		layout = function(r: UpgradesView.ListLayout, index: number, scale: number)
			place = r
			Style.place(frame, { x = r.x, y = r.y + (index - 1) * r.step, width = r.width, height = r.height })
			Style.place(pictureSlot, r.picture)
			Style.place(level, r.level)
			level.TextXAlignment = if r.mode == "Narrow" then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
			unit:SetAttribute("BaseTextSize", if r.mode == "Wide" then Ui.TextSize.Hint else r.captionSize / scale)
			for _, label in { effect, nextEffect } do
				label:SetAttribute("BaseTextSize", r.effectSize / scale)
			end
			level:SetAttribute("BaseTextSize", r.captionSize / scale)
			Style.scaleText(frame, scale)
			Style.place(buy.root, r.buy)
			soon.layout(r.buy)
			max.layout(r.max)
			line.layout(r.message.x, r.message.y, r.message.width, r.message.height, scale)
			flow()
		end,
		say = say,
		update = function(message: string, autoLocalize: boolean?)
			if owner == "Row" then
				line.show("Warning", message, nil, autoLocalize)
			elseif owner == "Request" then
				-- The coins dropped while "try again" showed: trying again would not help any more.
				say(message, autoLocalize)
			end
		end,
	})
end

return table.freeze(UpgradeRow)
