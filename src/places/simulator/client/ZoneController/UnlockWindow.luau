--!strict
-- The barrier unlock window (#39, #198, ADR 0014, ADR 0022; concept 7.6): asks whether
-- to unlock the next zone for its price. Opens when this player walks into a barrier they can
-- afford, or uses its prompt. Yes sends only the zone number (ZoneRequests) and waits; the server checks and charges.
-- The window closes once the server's ZonesUnlocked attribute lists the zone.
--
-- If the coins drop while it is open, Yes turns grey with a warning sign. How much is missing is
-- said only by the pop-up, as at the barrier itself.
--
-- Playtest handles: PlayerGui.ZoneHud.ZoneUnlockWindow (attribute Zone) with Content.Question,
-- ZoneName, Price.Value, MessageLine, No and Yes (attribute State).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local LoadStatus = require(UiFolder:WaitForChild("LoadStatus"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedConfig = Shared:WaitForChild("Config")
local ZoneUi = require(SharedConfig:WaitForChild("ZoneUi")) :: any
local ZonesConfig = require(SharedConfig:WaitForChild("Zones")) :: any
local Formulas = require(Shared:WaitForChild("Formulas")) :: any
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any
local ZoneAttributes = require(Shared:WaitForChild("ZoneAttributes"))
local ZoneBadge = require(script.Parent:WaitForChild("ZoneBadge"))
local ZoneLayout = require(script.Parent:WaitForChild("ZoneLayout"))
local ZoneRequests = require(script.Parent:WaitForChild("ZoneRequests"))
local ZoneView = require(script.Parent:WaitForChild("ZoneView"))

export type UnlockWindow = {
	window: Components.Window,
	-- Fills the window for `zone` at `price` before it opens.
	prepare: (zone: number, price: number) -> (),
	-- Call when it shows, after a close animation of before has ended.
	open: () -> (),
	-- Call once it is gone: nothing moves in a closed window.
	closed: () -> (),
	layout: (screen: Layout.Screen) -> (),
	-- The server sent this pop-up (ZoneRequests.onPopup).
	answered: (key: string) -> (),
}
export type Callbacks = {
	close: () -> (),
	showMissing: (missing: number) -> (),
}

type Request = typeof(Components.Request.new({} :: any))

local Ui = Theme.Config
local Tokens = Theme.Tokens
local Style = Components.Style
local config = ZoneUi.UnlockWindow
local COINS_ATTRIBUTE = "Coins"
local STATUS_ATTRIBUTE = "DataLoadStatus"
local NEED_MORE_POPUP = "BarrierNeedMore"

local UnlockWindow = {}

function UnlockWindow.build(callbacks: Callbacks): UnlockWindow
	local player = Players.LocalPlayer
	local window = Components.window("ZoneUnlockWindow", Ui.Text.ZoneUnlockTitle)
	local content = window.content
	content.ClipsDescendants = false -- the buttons' outline stands a little outside this box
	local z = Ui.ZIndex.Window + 4

	local badge = ZoneBadge.new(Ui.TextSize.Title, z)
	badge.root.Parent = content
	local question = Style.label("Question", "", Ui.TextSize.KeyValue, z, { display = true, autoLocalize = false })
	question.TextXAlignment = Enum.TextXAlignment.Left
	question.Parent = content
	local name = Style.label("ZoneName", "", Ui.TextSize.Body, z, { muted = true })
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Parent = content
	local line = Components.MessageLine.new("MessageLine", z)
	line.root.Parent = content
	local messageLabel = line.root:WaitForChild("Message") :: TextLabel

	local pill = Style.frame("Price", Theme.Colours.ProgressTrack, z)
	Style.corner(pill, Style.Round)
	pill.Parent = content
	local coin = Style.frame("IconSlot", nil, z + 1)
	coin.Parent = pill
	Components.Icon.new("Coins", z + 1).root.Parent = coin
	local priceLabel = Style.label("Value", "", Ui.TextSize.KeyValue, z + 1, { display = true, autoLocalize = false })
	priceLabel.TextXAlignment = Enum.TextXAlignment.Left
	priceLabel.Parent = pill

	local no = Components.Button.new({ name = "No", text = Ui.Text.ZoneUnlockNo, zIndex = z })
	no.root.Parent = content
	-- A greyed Yes shows its own word as the reason, because only a reason carries the warning sign.
	local yes = Components.Button.new({
		name = "Yes",
		text = Ui.Text.ZoneUnlockYes,
		zIndex = z,
		variant = "Confirm",
		icon = "Check",
		reasonAlways = true,
	})
	yes.root.Parent = content

	local zone: number? = nil
	local price = 0
	local spots: ZoneLayout.Unlock? = nil
	local scale = 1
	local isOpen = false
	local unknown = false -- the line says that the values are not loaded

	-- "No answer" takes the place of the zone's name, or of the price where that is too narrow, so it
	-- is always clear which zone it is about. "Still loading" takes everything above the buttons.
	-- The buttons never move.
	local function arrange()
		if spots == nil then
			return
		end
		local talking = line.root.Visible
		local full = spots.mode == "Full"
		local onPrice = talking and not unknown and spots.messageOnPrice
		badge.root.Visible = full and not unknown
		name.Visible = full and not unknown and (onPrice or not talking)
		question.Visible = not unknown
		pill.Visible = not unknown and not onPrice

		-- Badge and texts as one group in the middle. The texts' boxes keep their width.
		local free = 0
		if spots.mode ~= "Split" then
			local widest = math.max(question.TextBounds.X, if full then name.TextBounds.X else 0)
			free = if widest > 0 then math.max(0, math.floor((spots.question.width - widest) / 2)) else 0
		end
		if not spots.messageOnPrice then
			-- Never so far that a message under the question has no room: nothing moves when it comes.
			free = math.min(free, math.max(0, spots.name.width - ZoneLayout.messageWidth(scale, ZoneUi, Ui.TextSize)))
		end
		local message = if unknown then spots.notice else spots.message
		local shift, boxWidth = free, message.width - free
		if unknown or onPrice then
			local sign = Layout.px(Tokens.Message.Icon, scale) + Layout.px(Tokens.Message.Gap, scale)
			local used = sign + messageLabel.TextBounds.X
			shift = math.max(0, math.floor((message.width - used) / 2))
			boxWidth = message.width -- not less by the shift: the text would wrap differently
		end
		line.layout(message.x + shift, message.y, boxWidth, message.height, scale)
		badge.root.Position = UDim2.fromOffset(spots.badge.x + free, spots.badge.y)
		question.Position = UDim2.fromOffset(spots.question.x + free, spots.question.y)
		name.Position = UDim2.fromOffset(spots.name.x + free, spots.name.y)

		local box = spots.price
		local padding, gap = Layout.px(config.PillPaddingX, scale), Layout.px(config.PriceGap, scale)
		local icon = math.min(box.height, Layout.px(config.PriceIcon, scale))
		local inset = math.floor(padding / 2) -- the round icon needs less room than the digits
		local textWidth = box.width - inset - icon - gap - padding
		local shown = if priceLabel.TextBounds.X > 0 then math.ceil(priceLabel.TextBounds.X) else textWidth
		local width = inset + icon + gap + math.min(shown, textWidth) + padding
		Style.place(pill, {
			x = box.x + math.floor((box.width - width) / (if spots.mode == "Split" then 1 else 2)),
			y = box.y,
			width = width,
			height = box.height,
		})
		Style.place(coin, { x = inset, y = math.floor((box.height - icon) / 2), width = icon, height = icon })
		Style.place(priceLabel, { x = inset + icon + gap, y = 0, width = textWidth, height = box.height })
	end

	local request: Request
	local poor = false
	local quiet = false -- the server's pop-up has said it
	local function renderRest()
		-- A purchase takes the coins a moment before it opens the zone. That is no shortage.
		local short = poor and request.phase() ~= "Waiting"
		priceLabel.TextColor3 = if short then Theme.Colours.Warning else Theme.Colours.Coins
		-- Not "cancel": the request is on its way. X still closes the window.
		if request.phase() == "Waiting" then
			no.setState("Disabled", Tokens.Text.Waiting)
		else
			no.setState("Normal")
		end
	end
	request = Components.Request.new({
		button = yes,
		line = table.freeze({
			root = line.root,
			layout = line.layout,
			show = function(kind: any, text: string, seconds: number?, autoLocalize: boolean?)
				if not (quiet or unknown) then
					line.show(kind, text, seconds, autoLocalize)
				end
				renderRest()
				arrange()
			end,
			hide = function()
				if not unknown then
					line.hide()
				end
				renderRest()
				arrange()
			end,
		}),
	})

	-- Ends the request without a message of its own, also after the timeout.
	local function refuse()
		quiet = true
		request.reject()
		quiet = false
		if not unknown then
			line.hide()
			arrange()
		end
	end

	local function stateNow(): (ZoneView.UnlockKind, number?)
		return ZoneView.unlockState(
			LoadStatus.isLoaded(player:GetAttribute(STATUS_ATTRIBUTE)),
			ZoneView.toSet(ZoneAttributes.decode(player:GetAttribute(ZoneAttributes.UNLOCKED), Formulas.Zones.isZone)),
			zone :: number,
			player:GetAttribute(COINS_ATTRIBUTE),
			price
		)
	end

	local function refresh()
		if zone == nil or not isOpen then
			return
		end
		local state = stateNow()
		if state == "Open" then
			-- The server did it, maybe later than the timeout. Its pop-up says so.
			zone = nil
			request.confirm()
			callbacks.close()
			return
		end
		local status = LoadStatus.hint(player:GetAttribute(STATUS_ATTRIBUTE), Ui)
		if state == "Unknown" then
			-- The one sentence for "still loading", or that loading failed.
			unknown = true
			line.show(if status then "Warning" else "Waiting", status or Ui.Text.StillLoading)
			arrange()
		elseif unknown then
			unknown = false
			line.hide()
			arrange()
		end
		poor = state == "Poor"
		if poor and request.phase() == "Message" then
			refuse() -- trying again would not help, so "Try again." goes
		end
		local ready = state == "Ready"
		yes.setState(if ready then "Normal" else "Disabled", if ready then nil else Ui.Text.ZoneUnlockYes)
		renderRest()
	end

	yes.onActivated(function()
		local target = zone
		if target then
			request.start(function()
				ZoneRequests.unlock(target)
			end)
		end
	end)
	yes.root.Activated:Connect(function()
		if zone and yes.state() == "Disabled" then
			local _, missing = stateNow()
			if missing then
				callbacks.showMissing(missing)
			end
		end
	end)
	no.onActivated(callbacks.close)
	window.close.Activated:Connect(callbacks.close)
	for _, label in { question, name, priceLabel, messageLabel } do
		label:GetPropertyChangedSignal("TextBounds"):Connect(arrange)
	end
	for _, attribute in { COINS_ATTRIBUTE, STATUS_ATTRIBUTE, ZoneAttributes.UNLOCKED } do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end

	return table.freeze({
		window = window,
		prepare = function(nextZone: number, nextPrice: number)
			if nextZone ~= zone then
				refuse() -- a request for another zone is not about this window any more
			end
			zone, price = nextZone, nextPrice
			window.root:SetAttribute("Zone", nextZone)
			badge.set(nextZone)
			question.Text = ZoneView.fill(ZoneUi.Text.Question, { zone = nextZone })
			name.Text = ZonesConfig.Names[nextZone] or Ui.Text.ZoneNamePlaceholder
			priceLabel.Text = NumberFormat.price(nextPrice)
			refresh() -- for another zone while it is open
			arrange()
		end,
		open = function()
			isOpen = true
			refresh()
			arrange()
		end,
		closed = function()
			isOpen = false
			if unknown then
				unknown = false
				line.hide()
			end
		end,
		layout = function(screen: Layout.Screen)
			scale = Layout.scale(screen, Ui)
			local frame = Layout.window(screen, Ui)
			local width = math.max(0, frame.rect.width - 2 * frame.padding)
			local available = math.max(0, frame.rect.height - frame.titleHeight - 2 * frame.padding)
			local placed = ZoneLayout.unlock(width, available, Layout.button(screen, Ui), scale, ZoneUi, Ui.TextSize)
			spots = placed
			Components.applyWindow(window, ZoneLayout.fit(frame, placed.height, not screen.touch), scale)
			Style.place(badge.root, placed.badge)
			Style.place(question, placed.question)
			Style.place(name, placed.name)
			Style.place(no.root, placed.no)
			Style.place(yes.root, placed.yes)
			arrange()
		end,
		answered = function(key: string)
			-- Refused for too few coins.
			if key == NEED_MORE_POPUP then
				refuse()
			end
		end,
	})
end

return table.freeze(UnlockWindow)
