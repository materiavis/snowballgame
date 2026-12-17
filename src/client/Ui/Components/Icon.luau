--!strict
-- An icon by its Config.Images name (ADR 0020). It shows the uploaded image, or the glyph while
-- the image has no asset ID yet, so it is never blank. Always square, and never takes input.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent
local ImageMap = require(UiFolder:WaitForChild("ImageMap"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Images = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Images")) :: any
local Style = require(script.Parent:WaitForChild("Style"))

export type Icon = {
	root: Frame,
	set: (name: string) -> (),
	-- 0 is fully visible.
	setTransparency: (transparency: number) -> (),
}

local Icon = {}

function Icon.new(name: string, zIndex: number): Icon
	local root = Style.frame("Icon", nil, zIndex)
	root.Size = UDim2.fromScale(1, 1)
	local square = Instance.new("UIAspectRatioConstraint")
	square.AspectRatio = 1
	square.Parent = root

	local image = Instance.new("ImageLabel")
	image.Name = "Image"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromScale(1, 1)
	image.ScaleType = Enum.ScaleType.Fit
	image.ZIndex = zIndex
	image.Parent = root

	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.BackgroundTransparency = 1
	glyph.BorderSizePixel = 0
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.Font = Theme.FontBold
	glyph.TextColor3 = Theme.Text
	glyph.TextScaled = true
	glyph.AutoLocalize = false -- a symbol, not a word
	glyph.ZIndex = zIndex
	glyph.Parent = root

	local function set(nextName: string)
		local resolved = ImageMap.resolve(Images.Icons, nextName)
		image.Image = resolved.image or ""
		image.Visible = resolved.image ~= nil
		glyph.Text = resolved.glyph
		glyph.Visible = resolved.image == nil
		root:SetAttribute("Icon", nextName)
		root:SetAttribute("Uploaded", resolved.image ~= nil)
	end
	set(name)

	return table.freeze({
		root = root,
		set = set,
		setTransparency = function(transparency: number)
			image.ImageTransparency = transparency
			glyph.TextTransparency = transparency
		end,
	})
end

return table.freeze(Icon)
