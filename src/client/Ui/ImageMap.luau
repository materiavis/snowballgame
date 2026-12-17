--!strict
-- What an icon name shows (ADR 0020): the uploaded image, or the glyph of Config.Images while
-- the image is not uploaded. Pure. An unknown name is an error, so a typo is found at once.

export type Resolved = { image: string?, glyph: string }

local ImageMap = {}

function ImageMap.resolve(icons: { [string]: { Id: number, Source: string, Glyph: string } }, name: string): Resolved
	local entry = icons[name]
	if entry == nil then
		error(`ImageMap: unknown icon '{tostring(name)}' (add it to Config.Images.Icons)`, 2)
	end
	return {
		image = if entry.Id > 0 then `rbxassetid://{string.format("%.0f", entry.Id)}` else nil,
		glyph = entry.Glyph,
	}
end

return table.freeze(ImageMap)
