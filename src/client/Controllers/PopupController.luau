--!strict
-- Short centre pop-ups (concept 10.2, #90, ADR 0008, look and layout in ADR 0020 "Pop-ups").
-- Display only, nothing is sent to the server. Three ways in:
--   show(key, numbers)  a text key of Config.Ui.PopupTexts with up to two numbers. The server's
--                       Popup remote (PopupService) ends here too, so the server sends no free text.
--   banner(rarity)      a Legendary or Secret moment.
--   message(spec)       a client text that stays until its owner replaces or closes it, e.g. a
--                       teleport that is being tried again.
-- Timed pop-ups wait for each other (PopupQueue); a message shows whenever none of them does.
-- A Place HUD attaches its ScreenGui and reports its layout with place(). Until a HUD attaches
-- (Arena: #91) timed pop-ups are dropped; a message then gets its own ScreenGui.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UiFolder = script.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local PopupLook = require(UiFolder:WaitForChild("PopupLook"))
local PopupQueue = require(UiFolder:WaitForChild("PopupQueue"))
local PopupShape = require(UiFolder:WaitForChild("PopupShape"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local MenuController = require(script.Parent:WaitForChild("MenuController"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedConfig = Shared:WaitForChild("Config")
local FindsConfig = require(SharedConfig:WaitForChild("Finds")) :: any
local NetConfig = require(SharedConfig:WaitForChild("Net")) :: any
local PopupUi = require(SharedConfig:WaitForChild("PopupUi")) :: any
local Net = require(Shared:WaitForChild("Net")) :: any
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any
local PopupText = require(Shared:WaitForChild("PopupText"))
local Rarity = require(Shared:WaitForChild("Rarity")) :: any

local Ui = Theme.Config

local REMOTE = "Popup"
local POPUP_NAME = "Popup"

type Entry = PopupLook.Entry

-- `kind` is a key of Config.PopupUi.Kinds: "Waiting" (turning icon), "Cooldown" (clock), "Failed",
-- "Warning", "Success", "Info" or "Gain". `autoLocalize` is false for a text with a value.
export type MessageSpec = {
	kind: string,
	text: string,
	seconds: number?, -- nil: stays until set() or close()
	icon: string?,
	autoLocalize: boolean?,
}
export type Message = {
	-- Shows something else in its place, e.g. "Failed" after "Waiting". Returns false, and does
	-- nothing, once another message replaced it.
	set: (spec: MessageSpec) -> boolean,
	close: () -> (),
}
export type BannerOptions = { text: string?, autoLocalize: boolean?, seconds: number? }

local PopupController = {}

local queue = PopupQueue.new(Ui.Popup.DurationSeconds, Ui.Popup.MaxQueued) :: PopupQueue.PopupQueue<Entry>
local popup: Components.Popup? = nil
local shown: Entry? = nil
local hasHud = false
local fallbackGui: ScreenGui? = nil
local timerToken = 0
local messageToken = 0
local messageEntry: Entry? = nil
local messageKnown = false -- what the listeners heard last
local messageListeners: { (hasMessage: boolean) -> () } = {}
local started = false
local mutedUntil: { [string]: number } = {}
local heldBack: { [string]: boolean } = {} -- muted keys of which a pop-up was kept away

-- The layout the HUD reported last, extra parts by name, and whether a window is open.
local screen: Layout.Screen? = nil
local hudParts: { Layout.Rect } = {}
local gainParts: { Layout.Rect } = {}
local extraParts: { [string]: Layout.Rect } = {}
local windowOpen = false
local area: Layout.PopupLayout? = nil

local function position(width: number)
	local current, space = popup, area
	if current and space then
		local x = PopupShape.left(space.rect, space.centre, width)
		current.root.Position = UDim2.fromOffset(x, space.rect.y)
	end
end

-- The pop-up's space, for `entry`: a rarity with a text under it and two currencies need two lines.
local function layout(entry: Entry?)
	local current, size = popup, screen
	if current == nil or size == nil then
		return
	end
	local avoid = table.clone(hudParts)
	for _, part in extraParts do
		table.insert(avoid, part)
	end
	if entry and entry.kind == "Gain" then
		table.move(gainParts, 1, #gainParts, #avoid + 1, avoid)
	end
	local twoLines = entry and entry.text and (entry.rarity or entry.secondColour)
	local needed = if twoLines
		then PopupUi.Shape.RarityHeight
		elseif entry and entry.rarity then PopupUi.Shape.BannerMinHeight
		else nil
	local space = Layout.popup(size, Ui, avoid, windowOpen, needed)
	area = space
	current.limit(space.rect.width, space.rect.height, Layout.scale(size, Ui))
	position(current.root.Size.X.Offset)
end

local function render()
	local entry = queue.current(os.clock())
	local current = popup
	if current and entry ~= shown then
		shown = entry
		if entry then
			layout(entry)
			current.show(entry)
		else
			current.hide()
		end
	end
	local endsAt = queue.endsAt()
	timerToken += 1
	if endsAt then
		local token = timerToken
		task.delay(math.max(0, endsAt - os.clock()), function()
			if token == timerToken then
				render()
			end
		end)
	end
	-- Last and in threads of their own: an error in a listener stops neither the timer above nor
	-- the listeners after it.
	local hasMessage = messageEntry ~= nil and queue.has(messageEntry)
	if hasMessage ~= messageKnown then
		messageKnown = hasMessage
		for _, listener in table.clone(messageListeners) do
			task.spawn(listener, hasMessage)
		end
	end
end

local function build(gui: ScreenGui)
	if popup then
		popup.root:Destroy()
	end
	local created = Components.Popup.new(POPUP_NAME, Ui.ZIndex.Popup, position)
	created.root.Parent = gui
	popup = created
	shown = nil
	layout(shown)
	render()
end

-- A ScreenGui for messages in a Place without a HUD.
local function ensureGui()
	if popup then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = PopupUi.FallbackGuiName
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = Ui.DisplayOrder.Hud
	local function measure()
		local size = gui.AbsoluteSize
		if not hasHud and size.X > 0 and size.Y > 0 then
			screen = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
			layout(shown)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	fallbackGui = gui
	build(gui)
	measure()
end

-- Shows Config.Ui.Text[key] with {1}, {2} replaced by `numbers` (NumberFormat.number), in the look
-- of Config.PopupUi.Keys, for `seconds` (default Config.Ui.Popup.DurationSeconds, banners
-- BannerSeconds). Returns false, and shows nothing, for a key outside Config.Ui.PopupTexts, wrong
-- numbers, a muted key, or while no HUD is attached.
function PopupController.show(key: string, numbers: { number }?, seconds: number?): boolean
	if not hasHud then
		return false
	end
	local mutedTo = mutedUntil[key]
	if mutedTo and os.clock() < mutedTo then
		heldBack[key] = true
		return false
	end
	local list = numbers or {}
	local text = PopupText.format(key, list, Ui, NetConfig.Popup, NumberFormat.number)
	if text == nil then
		warn(`[PopupController] refused pop-up {tostring(key)}`)
		return false
	end
	local entry = PopupLook.entry(key, text, PopupText.hasNumbers(key, Ui), PopupUi, FindsConfig, Rarity.get)
	local banner = PopupLook.isBanner(entry, PopupUi)
	queue.push(entry, os.clock(), {
		seconds = seconds or if banner then PopupUi.BannerSeconds else nil,
		keep = banner,
	})
	render()
	return true
end

-- A banner with the rarity's stars or crown and name, and `text` under it if given. Waits its turn
-- like show(). For "Legendary" and "Secret" (Config.PopupUi.Banners); any other rarity is an error.
function PopupController.banner(rarityId: string, options: BannerOptions?): boolean
	assert(PopupUi.Banners[rarityId], `PopupController: no banner for rarity {tostring(rarityId)}`)
	if not hasHud then
		return false
	end
	local given: BannerOptions = options or {}
	local entry: Entry = {
		kind = "Success",
		rarity = rarityId,
		text = given.text,
		autoLocalize = given.autoLocalize,
	}
	queue.push(entry, os.clock(), { seconds = given.seconds or PopupUi.BannerSeconds, keep = true })
	render()
	return true
end

local function checkKind(spec: MessageSpec)
	assert(PopupUi.Kinds[spec.kind], `PopupController: unknown kind {tostring(spec.kind)}`)
end

-- Shows a message that stays, or a timed one with `seconds`. There is one message at a time: a new
-- one replaces the old. Client texts only; a server sends a key and the client picks the text.
function PopupController.message(spec: MessageSpec): Message
	checkKind(spec)
	messageToken += 1
	local mine = messageToken

	local function clear()
		queue.setMessage(nil)
		if messageEntry then
			queue.remove(messageEntry, os.clock())
			messageEntry = nil
		end
	end

	local function set(nextSpec: MessageSpec): boolean
		if mine ~= messageToken then
			return false
		end
		checkKind(nextSpec)
		ensureGui()
		clear()
		local entry: Entry = {
			kind = nextSpec.kind,
			text = nextSpec.text,
			icon = nextSpec.icon,
			autoLocalize = nextSpec.autoLocalize,
		}
		messageEntry = entry
		if nextSpec.seconds then
			queue.push(entry, os.clock(), { seconds = nextSpec.seconds, keep = true, first = true })
		else
			queue.setMessage(entry)
		end
		render()
		return true
	end
	set(spec)

	return table.freeze({
		set = set,
		close = function()
			if mine == messageToken then
				clear()
				render()
			end
		end,
	})
end

-- Runs `callback` with true when a message comes, also while a timed pop-up shows in front of it, and
-- with false when none is left. For a HUD text that must not say something else meanwhile.
function PopupController.onMessageChanged(callback: (hasMessage: boolean) -> ())
	table.insert(messageListeners, callback)
	callback(messageKnown)
end

-- Keeps the pop-ups of one text key away for `seconds`, and takes away those that show or wait, for
-- a feature that shows the same thing itself. It ends by itself.
function PopupController.mute(key: string, seconds: number)
	local now = os.clock()
	mutedUntil[key] = math.max(mutedUntil[key] or 0, now + seconds)
	queue.removeWhere(function(entry: Entry)
		local isMuted = entry.key == key
		heldBack[key] = heldBack[key] or isMuted
		return isMuted
	end, now)
	render()
end

-- Ends that at once. Returns whether a pop-up was kept away since the last unmute, so the feature can
-- show it after all.
function PopupController.unmute(key: string): boolean
	local held = heldBack[key] == true
	mutedUntil[key] = nil
	heldBack[key] = nil
	return held
end

-- Builds the pop-up in a Place HUD's ScreenGui. One HUD per Place; a second attach moves the
-- pop-up to the new gui.
function PopupController.attach(gui: ScreenGui)
	hasHud = true
	build(gui)
	if fallbackGui then
		fallbackGui:Destroy()
		fallbackGui = nil
	end
end

-- Called by the HUD's relayout with the screen and every HUD part on it. The pop-up stays clear of
-- them, of the touch zones and of an open window (Layout.popup). `gains` are the places of the "+X":
-- only a pop-up of kind Gain keeps clear of them, because it comes together with one. Every other
-- pop-up may use the place, and none moves while it shows because a "+X" comes or goes.
function PopupController.place(size: Layout.Screen, parts: { Layout.Rect }, gains: { Layout.Rect }?)
	screen = size
	hudParts = parts
	gainParts = gains or {}
	layout(shown)
end

-- One more part to stay clear of, e.g. a card that shows only now and then; nil takes it away.
function PopupController.avoid(name: string, part: Layout.Rect?)
	extraParts[name] = part
	layout(shown)
end

function PopupController.Start()
	if started then
		return
	end
	started = true
	local remote = Net.waitForRemote(REMOTE) :: RemoteEvent
	remote.OnClientEvent:Connect(function(key: any, ...: any)
		local numbers = PopupText.collect(...)
		if type(key) ~= "string" or numbers == nil then
			return
		end
		PopupController.show(key, numbers :: { number })
	end)
end

MenuController.onWindowsChanged(function(anyOpen: boolean)
	windowOpen = anyOpen
	layout(shown)
end)

return PopupController
