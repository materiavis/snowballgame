--!strict
-- How a button looks and whether it takes a press (ADR 0020). Pure: the component applies the
-- result. States: Normal, Selected (chosen, e.g. a filter), Behind (chosen, but not what shows now,
-- e.g. a window under another one: the thin ring without the thick one), Waiting (the server has
-- not answered), Disabled (cannot be used now; the component says why).

export type State = "Normal" | "Selected" | "Behind" | "Waiting" | "Disabled"
export type Look = {
	face: string, -- keys of Config.Ui.Colours
	text: string,
	stroke: string,
	strong: boolean, -- thicker stroke
	lip: boolean, -- raised edge at the bottom; gone while pressed or inactive
	shade: "Hover" | "Press" | nil, -- key of Config.UiTheme.Shade
}

local ButtonState = {}

-- Only these states run the button's action.
function ButtonState.accepts(state: State): boolean
	return state == "Normal" or state == "Selected" or state == "Behind"
end

function ButtonState.look(
	buttons: { [string]: { Face: string, Text: string, Stroke: string } },
	variant: string,
	state: State,
	hover: boolean,
	pressed: boolean
): Look
	local active = ButtonState.accepts(state)
	local colours = if active then buttons[variant] else buttons.Quiet
	if colours == nil then
		error(`ButtonState: unknown variant '{variant}' (add it to Config.UiTheme.Buttons)`, 2)
	end
	local selected = state == "Selected"
	return {
		face = colours.Face,
		text = colours.Text,
		stroke = if selected or state == "Behind" then "Select" else colours.Stroke,
		strong = selected,
		lip = active and not pressed,
		shade = if not active then nil elseif pressed then "Press" elseif hover then "Hover" else nil,
	}
end

return table.freeze(ButtonState)
