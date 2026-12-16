--!strict
-- The scrolling grid of pets. It keeps cells only for the rows in view and one row above and
-- below, and reuses them while scrolling, so a full inventory costs no more than a small one.
-- A cell keeps its pet as long as it is in range; a refresh changes cells in place. Only opening
-- the window sets the scroll position: once, so the chosen pet is in view.

local GuiService = game:GetService("GuiService")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PetUi = require(
	game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")
) :: any
local PetCell = require(script.Parent:WaitForChild("PetCell"))
local PetsView = require(script.Parent:WaitForChild("PetsView"))

local Style, Motion = Components.Style, Components.Motion
local View = PetUi.PetsWindow

export type PetGrid = {
	root: ScrollingFrame,
	show: (cells: { PetsView.Cell }, selected: string?, waiting: string?) -> (),
	showLoading: () -> (),
	hide: () -> (),
	open: () -> (), -- start at the top, then show the chosen pet as soon as there is one
	layout: (rect: PetsView.Rect, scale: number) -> (),
}

local PetGrid = {}

-- For the controller: `equip` is one step right of every row's last cell, so it never takes the way
-- down through the whole list. `fallback` gets the selection when no cell is left for it.
function PetGrid.new(zIndex: number, onChosen: (uid: string) -> (), equip: GuiObject, fallback: GuiObject): PetGrid
	local z = zIndex
	local root = Components.ScrollArea.new("Grid", z)
	root.Visible = false

	-- One frame and one spinner for the whole grid: only one pet is chosen or waiting at a time.
	local ring = Style.frame("Chosen", nil, z + 10)
	ring.Visible = false
	Style.corner(ring, UDim.new(0, Theme.Tokens.Radius.Normal + Theme.Tokens.Stroke.Strong))
	Style.stroke(ring, Theme.Colours.Select, Theme.Tokens.Stroke.Strong)
	ring.Parent = root
	local spinner = Style.frame("Spinner", nil, z + 11)
	spinner.Visible = false
	spinner.Parent = root
	local spinnerIcon = Components.Icon.new("Waiting", z + 11)
	spinnerIcon.root.Parent = spinner
	local stopSpin: (() -> ())? = nil

	local cells: { PetsView.Cell } = {}
	local selected: string?, waiting: string? = nil, nil
	local loading = false
	local box: PetsView.Rect = { x = 0, y = 0, width = 0, height = 0 }
	local scale = 1
	local grid: PetsView.Grid? = nil
	local first, last = 0, -1
	local revealChosen = false

	local bound: { [string]: PetCell.PetCell } = {}
	local spare: { PetCell.PetCell } = {}

	local function take(): PetCell.PetCell
		local view = table.remove(spare)
		if view == nil then
			view = PetCell.new(z + 1, onChosen)
			view.root.Parent = root
		end
		view.root.Visible = true
		return view
	end

	local function release(key: string)
		local view = bound[key]
		bound[key] = nil
		view.root.Visible = false
		view.root.Name = "Spare"
		table.insert(spare, view)
	end

	local function placeMarks(current: PetsView.Grid)
		local chosenIndex, waitingIndex = nil, nil
		for index, cell in cells do
			if cell.uid == selected then
				chosenIndex = index
			end
			if cell.uid == waiting then
				waitingIndex = index
			end
		end
		ring.Visible = chosenIndex ~= nil
		if chosenIndex then
			local r = PetsView.cellRect(current, chosenIndex)
			-- Outside the cell's own frame, so "equipped" stays visible under "chosen".
			local equipped = cells[chosenIndex].equipped
			local out = if equipped then Theme.Tokens.Stroke.Strong else Theme.Tokens.Stroke.Normal
			Style.place(ring, { x = r.x - out, y = r.y - out, width = r.width + 2 * out, height = r.height + 2 * out })
		end
		spinner.Visible = waitingIndex ~= nil
		if waitingIndex then
			local r = PetsView.cellRect(current, waitingIndex)
			local p = PetsView.picture(r.width, r.height, scale, current.wide, View)
			Style.place(spinner, { x = r.x + p.x, y = r.y + p.y, width = p.width, height = p.height })
			stopSpin = stopSpin or Motion.spin(spinnerIcon.root)
		elseif stopSpin then
			stopSpin()
			stopSpin = nil
		end
	end

	local function showRange(current: PetsView.Grid)
		local wanted: { [string]: number } = {}
		for index = first, last do
			wanted[if loading then `Blank{index}` else cells[index].uid] = index
		end
		local focused = GuiService.SelectedObject
		local lostFocus = false
		for key in table.clone(bound) do
			if wanted[key] == nil then
				-- The controller's selection must not jump to another pet, so its cell stays.
				local index = if loading or focused ~= bound[key].root
					then nil
					else table.find(cells, PetsView.find(cells, key) :: any)
				if index then
					wanted[key] = index
				else
					lostFocus = lostFocus or focused == bound[key].root
					release(key)
				end
			end
		end
		for key, index in wanted do
			local view = bound[key] or take()
			bound[key] = view
			if loading then
				view.setBlank()
			else
				view.set(cells[index])
			end
			view.setWaiting(not loading and key == waiting)
			view.place(PetsView.cellRect(current, index), scale, current.wide)
		end
		if not loading then
			for key, index in wanted do
				local beside = if index % current.columns ~= 0 and cells[index + 1]
					then bound[cells[index + 1].uid]
					else nil
				bound[key].root.NextSelectionRight = if beside then beside.root else equip
			end
		end
		local back = if selected then bound[selected] else nil
		back = back or (if cells[first] then bound[cells[first].uid] else nil)
		if back then
			equip.NextSelectionLeft = back.root
		end
		if lostFocus then
			-- The controller's pet is gone. Its cell may come back as another pet, so move on.
			GuiService.SelectedObject = if back then back.root else fallback
		end
	end

	local function render()
		if box.width <= 0 or box.height <= 0 then
			return -- no layout yet
		end
		local count = #cells
		if loading then
			-- As many empty shapes as the box shows.
			local shape = PetsView.grid(box.width, box.height, 1, scale, Components.ScrollArea.BAR, View)
			local rows = math.ceil(box.height / (shape.cellHeight + shape.gap))
			count = rows * shape.columns
		end
		local current = PetsView.grid(box.width, box.height, count, scale, Components.ScrollArea.BAR, View)
		grid = current
		root.CanvasSize = UDim2.fromOffset(0, if loading then 0 else current.canvas)
		if revealChosen and not loading then
			for index, cell in cells do
				if cell.uid == selected then
					revealChosen = false
					root.CanvasPosition = Vector2.new(0, PetsView.scrollTo(current, index, box.height))
					break
				end
			end
		end
		first, last = PetsView.visible(current, root.CanvasPosition.Y, box.height, count, View.Grid.BufferRows)
		showRange(current)
		placeMarks(current)
	end

	root:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		local current = grid
		if current == nil or loading or not root.Visible then
			return
		end
		local nextFirst, nextLast =
			PetsView.visible(current, root.CanvasPosition.Y, box.height, #cells, View.Grid.BufferRows)
		if nextFirst ~= first or nextLast ~= last then
			first, last = nextFirst, nextLast
			showRange(current)
		end
	end)

	return table.freeze({
		root = root,
		show = function(nextCells: { PetsView.Cell }, nextSelected: string?, nextWaiting: string?)
			cells, selected, waiting, loading = nextCells, nextSelected, nextWaiting, false
			root.Visible = true
			render()
		end,
		showLoading = function()
			cells, selected, waiting, loading = {}, nil, nil, true
			root.Visible = true
			render()
		end,
		hide = function()
			cells, selected, waiting, loading = {}, nil, nil, false
			root.Visible = false
			render()
		end,
		open = function()
			root.CanvasPosition = Vector2.zero
			revealChosen = true
		end,
		layout = function(rect: PetsView.Rect, nextScale: number)
			box, scale = rect, nextScale
			Style.place(root, rect)
			render()
		end,
	})
end

return table.freeze(PetGrid)
