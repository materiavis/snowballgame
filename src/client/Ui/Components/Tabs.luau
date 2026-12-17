--!strict
-- A row of tabs. The caller passes only tabs that have content. next() and previous() are for the
-- gamepad's shoulder buttons, which the window's owner binds while it is open.

local UiFolder = script.Parent.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Button = require(script.Parent:WaitForChild("Button"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Tab = { id: string, text: string }
export type Tabs = {
	root: Frame,
	select: (id: string) -> (),
	selected: () -> string,
	next: () -> (),
	previous: () -> (),
	layout: (x: number, y: number, width: number, button: number, scale: number) -> (),
}

local Tabs = {}

-- `onSelected` runs on every change, not for the first tab, which starts selected.
function Tabs.new(name: string, tabs: { Tab }, zIndex: number, onSelected: (id: string) -> ()): Tabs
	assert(#tabs > 0, `Tabs {name}: needs at least one tab`)
	local root = Style.frame(name, nil, zIndex)
	local current = 1
	local faces: { Button.Face } = {}
	local buttons: { TextButton } = {}
	local markers: { Frame } = {}

	local function render()
		for index, face in faces do
			face.apply(if index == current then "TabSelected" else "Tab", "Normal")
			buttons[index]:SetAttribute("Selected", index == current)
			markers[index].Visible = index == current
		end
	end

	local function choose(index: number)
		if index ~= current then
			current = index
			render()
			onSelected(tabs[index].id)
		end
	end

	for index, tab in tabs do
		local button = Instance.new("TextButton")
		button.Name = tab.id
		button.Text = tab.text
		button.Font = Theme.FontBold
		button.ZIndex = zIndex + 1
		Style.fitText(button, Ui.TextSize.Hint)
		faces[index] = Button.dress(button, UDim.new(0, Tokens.Radius.Normal))
		buttons[index] = button
		-- A bar under the text marks the selected tab, so its colour is not the only cue.
		local marker = Style.frame("Marker", Theme.Brand, zIndex + 2)
		marker.AnchorPoint = Vector2.new(0.5, 1)
		marker.Position = UDim2.fromScale(0.5, Tokens.Tabs.MarkerBottom)
		marker.Size = UDim2.new(Tokens.Tabs.MarkerWidth, 0, 0, Tokens.Tabs.MarkerHeight)
		Style.corner(marker, Style.Round)
		marker.Parent = button
		markers[index] = marker
		button.Activated:Connect(function()
			choose(index)
		end)
		button.Parent = root
	end
	render()

	return table.freeze({
		root = root,
		select = function(id: string)
			for index, tab in tabs do
				if tab.id == id then
					choose(index)
					return
				end
			end
			error(`Tabs {name}: unknown tab '{id}'`, 2)
		end,
		selected = function(): string
			return tabs[current].id
		end,
		next = function()
			choose(current % #tabs + 1)
		end,
		previous = function()
			choose((current - 2) % #tabs + 1)
		end,
		layout = function(x: number, y: number, width: number, button: number, scale: number)
			local gap = Layout.px(Ui.Gap, scale)
			local each = math.floor((width - (#tabs - 1) * gap) / #tabs)
			Style.place(root, { x = x, y = y, width = width, height = button })
			for index, item in buttons do
				Style.place(item, { x = (index - 1) * (each + gap), y = 0, width = each, height = button })
			end
			Style.scaleText(root, scale)
		end,
	})
end

return table.freeze(Tabs)
