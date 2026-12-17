--!strict
-- Hover and press of one button, for mouse, touch and gamepad. Touch never hovers, and a press
-- ends with the finger or button itself, also when it was lifted outside the button.

export type Change = (hover: boolean, pressed: boolean) -> ()

local Press = {}

local function isPress(input: InputObject): boolean
	local kind = input.UserInputType
	return kind == Enum.UserInputType.MouseButton1
		or kind == Enum.UserInputType.Touch
		or input.KeyCode == Enum.KeyCode.ButtonA
end

-- All connections are on the button or on the input, so they end with it.
function Press.watch(button: GuiButton, onChange: Change)
	local hover, pressed = false, false
	local function set(nextHover: boolean, nextPressed: boolean)
		if hover ~= nextHover or pressed ~= nextPressed then
			hover, pressed = nextHover, nextPressed
			onChange(hover, pressed)
		end
	end

	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			set(true, pressed)
		elseif isPress(input) then
			set(hover, true)
			local connection: RBXScriptConnection
			connection = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
				local state = input.UserInputState
				if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
					connection:Disconnect()
					if button.Parent then
						set(hover, false)
					end
				end
			end)
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			set(false, pressed)
		elseif isPress(input) then
			set(hover, false)
		end
	end)
	button.SelectionGained:Connect(function()
		set(true, pressed)
	end)
	button.SelectionLost:Connect(function()
		set(false, false)
	end)
end

return table.freeze(Press)
