--!strict
-- The central image mapping (ADR 0020): every icon has a source file and a visible fallback.

local fs = require("@lune/fs")

local T = require("../../TestKit")
local ImageMap = require("../../../src/client/Ui/ImageMap")
local Images = require("../../../src/shared/Config/Images") :: any

return T.suite("Ui ImageMap", function(test)
	test("without an asset ID the glyph shows, with one the image", function()
		local icons = {
			Open = { Id = 0, Source = "x", Glyph = "G" },
			Done = { Id = 12345678901234, Source = "x", Glyph = "G" },
		}
		local open = ImageMap.resolve(icons, "Open")
		T.equal(open.image, nil)
		T.equal(open.glyph, "G")
		T.equal(ImageMap.resolve(icons, "Done").image, "rbxassetid://12345678901234")
	end)

	test("an unknown name is an error that names the config", function()
		T.throws(function()
			ImageMap.resolve(Images.Icons, "Nope")
		end, "Config.Images")
	end)

	test("every icon has an SVG and a PNG source and a fallback", function()
		local used = {}
		for name, entry in Images.Icons do
			T.isTrue(table.isfrozen(entry), `{name} is frozen`)
			T.isTrue(entry.Glyph ~= "", `{name} has a glyph`)
			T.isTrue(type(entry.Id) == "number" and entry.Id >= 0 and entry.Id % 1 == 0, `{name} has a whole ID`)
			T.isTrue(fs.isFile(entry.Source), `{name}: {entry.Source} is missing`)
			local file = string.match(entry.Source, "([%w%-]+)%.png$")
			T.isTrue(file, `{name}: the source is a PNG`)
			T.isTrue(fs.isFile(`assets/ui/icons/{file}.svg`), `{name}: the SVG is missing`)
			T.isTrue(not used[entry.Source], `{name}: {entry.Source} is used twice`)
			used[entry.Source] = true
		end
	end)

	test("every exported icon is in the mapping", function()
		local known = {}
		for _, entry in Images.Icons do
			known[entry.Source] = true
		end
		for _, file in fs.readDir("assets/ui/icons/png") do
			T.isTrue(known[`assets/ui/icons/png/{file}`], `{file} has no entry in Config.Images`)
		end
	end)
end)
