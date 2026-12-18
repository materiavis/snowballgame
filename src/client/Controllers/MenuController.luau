--!strict
-- Window stack, menu keys and the left-edge button registry (concept 10.2, ADR 0008). A Place
-- HUD registers its windows; this controller opens and closes them, binds each window's menu
-- keys and binds gamepad B to close the top window. Nothing is bound and nothing is shown until
-- a window or button is registered, so Places without them are unaffected. B is bound only
-- while a window is open.
-- Left-edge buttons (#90): a feature calls registerButton once its window or action exists
-- (owner decision 2026-11-16: hidden until then). The button's keys (Config.Ui.Keybinds[id])
-- are bound only while it is registered. The Place HUD draws the visible buttons.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent:WaitForChild("Ui")
local ButtonRegistry = require(UiFolder:WaitForChild("ButtonRegistry"))
local Components = require(UiFolder:WaitForChild("Components"))
local WindowStack = require(UiFolder:WaitForChild("WindowStack"))
local InputController = require(script.Parent:WaitForChild("InputController"))
local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Ui")) :: any

export type WindowSpec = {
	id: string,
	root: GuiObject,
	-- Opens or closes the window. Called by the stack only. While another window is on top this one
	-- stays open and only its root is hidden (ADR 0028). The open and close animation is added
	-- here (Components.Motion, ADR 0020): setOpen(false) comes when the window is gone.
	setOpen: (open: boolean) -> (),
	-- What gamepad selection jumps to when the window opens (e.g. its close button).
	selection: GuiObject?,
	-- Enum.KeyCode names (Config.Ui.Keybinds): toggle keys open or close, open keys only open.
	-- A window with a left-edge button leaves these out: registerButton binds its keys.
	toggleKeys: { string }?,
	openKeys: { string }?,
}

-- A left-edge button. `id` is one of Config.Ui.LeftButtons. Give either `window` (a registered
-- window id: the button and the toggle keys toggle it, the open keys open it) or `activate`
-- (an action such as a teleport: the button and every key of the button run it).
export type ButtonSpec = {
	id: string,
	window: string?,
	activate: (() -> ())?,
}

local MenuController = {}

local CLOSE_ACTION = "MenuCloseTop"

local specs: { [string]: WindowSpec } = {}
local closeBound = false
local buttons = ButtonRegistry.new(UiConfig.LeftButtons)
local buttonSpecs: { [string]: ButtonSpec } = {}
local buttonListeners: { [number]: () -> () } = {}
local nextButtonListener = 0
local badges: { [string]: number | boolean } = {}
local windowListeners: { [number]: (anyOpen: boolean) -> () } = {}
local nextWindowListener = 0

local function keyCodes(names: { string }?): { Enum.KeyCode }
	local codes = {}
	for _, name in names or {} do
		table.insert(codes, (Enum.KeyCode :: any)[name])
	end
	return codes
end

local function selectTop(top: string?)
	if InputController.getDevice() ~= "Gamepad" then
		return
	end
	local spec = top and specs[top]
	GuiService.SelectedObject = if spec then spec.selection else nil
end

-- Forward declared: the close action and the stack's onChange refer to each other.
local stack: WindowStack.WindowStack

local function onCloseAction(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	if stack.closeTop() then
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local function updateCloseBinding()
	local shouldBind = stack.count() > 0
	if shouldBind == closeBound then
		return
	end
	closeBound = shouldBind
	if shouldBind then
		ContextActionService:BindActionAtPriority(
			CLOSE_ACTION,
			onCloseAction,
			false,
			UiConfig.ActionPriority,
			table.unpack(keyCodes(UiConfig.Keybinds.CloseTop))
		)
	else
		ContextActionService:UnbindAction(CLOSE_ACTION)
	end
end

local function notifyButtons()
	for _, listener in table.clone(buttonListeners) do
		task.spawn(listener)
	end
end

-- The player opened the content, so its "new" mark goes.
local function clearBadge(id: string)
	if badges[id] ~= nil then
		badges[id] = nil
		notifyButtons()
	end
end

-- Only the window on top is drawn (ADR 0028). One below it stays open: its setOpen(false) does not
-- run, so it keeps its state and comes back as it was. Two windows are never drawn at once, not even
-- during an animation: the one that leaves goes at once where another one takes its place.
local drawn: string? = nil
local closing: GuiObject? = nil -- the last window, while its close animation may still run

local function dropSelection(root: GuiObject)
	local selected = GuiService.SelectedObject
	if selected and (selected == root or selected:IsDescendantOf(root)) then
		GuiService.SelectedObject = nil
	end
end

-- Returns whether another window is on the screen now. `back`: the window was only uncovered, so
-- it is simply there again, without the step of a window that opens.
local function drawTop(back: boolean?): boolean
	local top = stack.top()
	if top == drawn then
		return false
	end
	if closing then
		Components.Motion.settle(closing)
		closing = nil
	end
	local before = drawn and specs[drawn]
	if before and stack.isOpen(before.id) then
		Components.Motion.settle(before.root)
		before.root.Visible = false
		dropSelection(before.root)
	end
	drawn = top
	local spec = top and specs[top]
	if spec then
		spec.root.Visible = true
		if back then
			Components.Motion.settle(spec.root)
		else
			Components.Motion.openWindow(spec.root)
		end
	end
	return true
end

local function windowsChanged(moved: boolean)
	updateCloseBinding()
	-- A window that closes behind the visible one leaves the selection where it is.
	if moved then
		selectTop(stack.top())
	end
	for _, listener in table.clone(windowListeners) do
		task.spawn(listener, stack.count() > 0)
	end
end

-- The player sees the window of this button now.
local function clearWindowBadge(id: string)
	for buttonId, button in table.clone(buttonSpecs) do
		if button.window == id then
			clearBadge(buttonId)
		end
	end
end

stack = WindowStack.new(function(id: string, isOpen: boolean)
	local spec = specs[id]
	local moved = false
	if spec and isOpen then
		-- Ends a close animation still running first, so its setOpen(false) cannot come late.
		Components.Motion.settle(spec.root)
		spec.setOpen(true)
		moved = drawTop()
	elseif spec then
		dropSelection(spec.root)
		if id == drawn and stack.top() == nil then
			drawn, closing, moved = nil, spec.root, true
			Components.Motion.closeWindow(spec.root, function()
				spec.setOpen(false)
			end)
		else
			Components.Motion.settle(spec.root)
			spec.setOpen(false)
			moved = drawTop(true)
		end
	end
	if isOpen then
		clearWindowBadge(id)
	end
	windowsChanged(moved)
end, function(id: string)
	local moved = drawTop()
	clearWindowBadge(id)
	windowsChanged(moved)
end)

type KeyActions = {
	toggle: () -> (),
	open: () -> (),
	-- Open keys pass (do nothing) while this is false, e.g. while the window is already on top.
	canOpen: () -> boolean,
}

-- Toggle keys always sink. Open keys (D-pad) also move gamepad selection, so they pass while
-- any GUI object is selected or canOpen() is false. Action names are MenuToggle<id> and
-- MenuOpen<id>.
local function bindKeys(id: string, toggleNames: { string }?, openNames: { string }?, actions: KeyActions)
	local toggleCodes = keyCodes(toggleNames)
	if #toggleCodes > 0 then
		ContextActionService:BindActionAtPriority(`MenuToggle{id}`, function(_name, state)
			if state ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			actions.toggle()
			return Enum.ContextActionResult.Sink
		end, false, UiConfig.ActionPriority, table.unpack(toggleCodes))
	end

	local openCodes = keyCodes(openNames)
	if #openCodes > 0 then
		ContextActionService:BindActionAtPriority(`MenuOpen{id}`, function(_name, state)
			if state ~= Enum.UserInputState.Begin or GuiService.SelectedObject ~= nil or not actions.canOpen() then
				return Enum.ContextActionResult.Pass
			end
			actions.open()
			return Enum.ContextActionResult.Sink
		end, false, UiConfig.ActionPriority, table.unpack(openCodes))
	end
end

local function windowActions(window: string): KeyActions
	return {
		toggle = function()
			stack.toggle(window)
		end,
		open = function()
			stack.open(window)
		end,
		canOpen = function(): boolean
			return stack.top() ~= window
		end,
	}
end

function MenuController.open(id: string)
	assert(specs[id], `MenuController: unknown window {id}`)
	if not stack.open(id) then
		selectTop(stack.top())
	end
end

function MenuController.close(id: string)
	stack.close(id)
end

function MenuController.toggle(id: string)
	assert(specs[id], `MenuController: unknown window {id}`)
	stack.toggle(id)
end

function MenuController.closeTop(): string?
	return stack.closeTop()
end

-- Also true for a window behind another one.
function MenuController.isOpen(id: string): boolean
	return stack.isOpen(id)
end

function MenuController.top(): string?
	return stack.top()
end

-- The root of the window on top, or nil.
function MenuController.topRoot(): GuiObject?
	local id = stack.top()
	return if id then specs[id].root else nil
end

function MenuController.register(spec: WindowSpec)
	assert(specs[spec.id] == nil, `MenuController: window {spec.id} registered twice`)
	specs[spec.id] = spec
	spec.setOpen(false)
	bindKeys(spec.id, spec.toggleKeys, spec.openKeys, windowActions(spec.id))
end

-- Shows a left-edge button and binds its keys. Returns a function that hides it again and
-- unbinds the keys. Errors on an unknown id, a second registration, or a spec without exactly
-- one of window and activate.
function MenuController.registerButton(spec: ButtonSpec): () -> ()
	assert((spec.window == nil) ~= (spec.activate == nil), `MenuController: button {spec.id} needs window or activate`)
	local window = spec.window
	if window then
		assert(specs[window], `MenuController: button {spec.id} names unknown window {window}`)
	end
	buttons.register(spec.id)
	buttonSpecs[spec.id] = spec

	local keys = UiConfig.Keybinds[spec.id]
	local actions: KeyActions
	if window then
		actions = windowActions(window)
	else
		local run = spec.activate :: () -> ()
		local function activate()
			clearBadge(spec.id)
			run()
		end
		actions = {
			toggle = activate,
			open = activate,
			canOpen = function(): boolean
				return true
			end,
		}
	end
	bindKeys(spec.id, keys and keys.Toggle, keys and keys.Open, actions)
	notifyButtons()

	local done = false
	return function()
		if done then
			return
		end
		done = true
		ContextActionService:UnbindAction(`MenuToggle{spec.id}`)
		ContextActionService:UnbindAction(`MenuOpen{spec.id}`)
		buttons.unregister(spec.id)
		buttonSpecs[spec.id] = nil
		notifyButtons()
	end
end

-- What a click on the button does: toggles its window, or brings it to the top if it is open behind
-- another one, or runs its action.
function MenuController.activateButton(id: string)
	local spec = buttonSpecs[id]
	if spec == nil then
		return
	end
	if spec.window then
		stack.toggle(spec.window)
	elseif spec.activate then
		clearBadge(id)
		spec.activate()
	end
end

-- Registered button ids in Config.Ui.LeftButtons order.
function MenuController.visibleButtons(): { string }
	return buttons.visible()
end

-- Whether the window this button opens is open, also behind another one.
function MenuController.isButtonOpen(id: string): boolean
	local spec = buttonSpecs[id]
	return spec ~= nil and spec.window ~= nil and stack.isOpen(spec.window)
end

-- Whether that window is the one the player sees.
function MenuController.isButtonOnTop(id: string): boolean
	local spec = buttonSpecs[id]
	return spec ~= nil and spec.window ~= nil and stack.top() == spec.window
end

-- The mark for new content on a left-edge button: true for a dot, a number, nil for none. Goes by
-- itself once the player opens the window or uses the button. Not saved.
function MenuController.setBadge(id: string, value: (number | boolean)?)
	assert(buttons.isKnown(id), `MenuController: unknown button {tostring(id)}`)
	if badges[id] ~= value then
		badges[id] = value :: any
		notifyButtons()
	end
end

function MenuController.badge(id: string): (number | boolean)?
	return badges[id]
end

-- Calls fn() after a button was registered or unregistered, or its badge changed. Returns a
-- disconnect function.
function MenuController.onButtonsChanged(fn: () -> ()): () -> ()
	nextButtonListener += 1
	local id = nextButtonListener
	buttonListeners[id] = fn
	return function()
		buttonListeners[id] = nil
	end
end

-- Calls fn(anyOpen) after a window opened, closed or came to the top. Returns a disconnect function.
function MenuController.onWindowsChanged(fn: (anyOpen: boolean) -> ()): () -> ()
	nextWindowListener += 1
	local id = nextWindowListener
	windowListeners[id] = fn
	return function()
		windowListeners[id] = nil
	end
end

function MenuController.Start()
	-- A player who picks up a gamepad while a window is open lands on that window.
	InputController.onChanged(function(device)
		if device == "Gamepad" and stack.top() then
			selectTop(stack.top())
		end
	end)
end

return MenuController
