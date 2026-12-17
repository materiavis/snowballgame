--!strict
-- The neutral picture of every pet until the pet pictures exist (open question in #195): a white
-- paw drawn from Frames, so it needs no upload and never looks like one certain animal.

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PetUi = require(
	game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")
) :: any

local Style = Components.Style

export type PetPicture = {
	root: Frame,
	setTransparency: (transparency: number) -> (),
}

local PetPicture = {}

function PetPicture.new(zIndex: number): PetPicture
	local root = Style.frame("Picture", nil, zIndex)
	local parts: { Frame } = {}
	for index, shape in PetUi.PetsWindow.Paw do
		local part = Style.frame(`Part{index}`, Theme.Colours.Snow, zIndex)
		part.Position = UDim2.fromScale(shape[1], shape[2])
		part.Size = UDim2.fromScale(shape[3], shape[4])
		Style.corner(part, Style.Round)
		part.Parent = root
		table.insert(parts, part)
	end
	return table.freeze({
		root = root,
		setTransparency = function(transparency: number)
			for _, part in parts do
				part.BackgroundTransparency = transparency
			end
		end,
	})
end

return table.freeze(PetPicture)
