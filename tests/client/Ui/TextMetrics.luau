--!strict
-- How wide a text is, for the headless layout checks (ADR 0020). Advance widths of the fonts in
-- Config.Ui.Fonts for the characters 32 to 126, in thousandths of the text size; numbers only, no
-- font file. They assume that a text size of 18 draws an 18 px em, as a browser does.

-- Line height in text sizes.
local LINE = { FredokaOne = 1.21, BuilderSansBold = 1.26, BuilderSansMedium = 1.26 }

-- stylua: ignore
local ADVANCE: { [string]: { number } } = {
	FredokaOne = {
		253, 267, 429, 749, 475, 838, 748, 208, 384, 384, 503, 527, 238, 433, 237, 526, 608, 407, 609, 608,
		592, 530, 560, 561, 582, 560, 238, 237, 627, 478, 627, 512, 908, 765, 646, 679, 704, 638, 637, 714,
		699, 257, 549, 639, 587, 870, 720, 775, 632, 830, 631, 583, 731, 726, 783, 999, 741, 686, 643, 348,
		528, 348, 526, 826, 482, 596, 592, 517, 598, 573, 450, 585, 605, 255, 252, 536, 327, 851, 606, 600,
		582, 582, 457, 489, 449, 606, 638, 793, 567, 604, 586, 381, 217, 381, 651,
	},
	BuilderSansBold = {
		250, 278, 458, 685, 580, 894, 704, 268, 366, 366, 431, 518, 264, 350, 264, 424, 646, 407, 585, 587,
		612, 589, 615, 528, 632, 615, 292, 292, 518, 518, 518, 541, 919, 704, 635, 677, 702, 576, 574, 693,
		720, 280, 505, 649, 566, 894, 720, 745, 627, 745, 641, 574, 556, 690, 716, 960, 658, 642, 559, 377,
		424, 377, 476, 422, 276, 566, 613, 533, 613, 567, 405, 616, 601, 260, 255, 531, 260, 879, 601, 590,
		613, 613, 415, 483, 403, 591, 574, 806, 536, 574, 465, 478, 294, 478, 600,
	},
	BuilderSansMedium = {
		263, 243, 413, 697, 563, 852, 687, 236, 343, 343, 414, 502, 239, 334, 239, 405, 613, 386, 570, 572,
		585, 571, 588, 519, 604, 588, 267, 267, 502, 502, 502, 522, 899, 654, 630, 673, 682, 549, 549, 683,
		706, 260, 479, 612, 542, 875, 707, 738, 603, 738, 626, 558, 529, 669, 675, 889, 611, 609, 549, 350,
		405, 350, 451, 402, 248, 546, 588, 526, 592, 562, 380, 590, 592, 236, 242, 498, 236, 870, 592, 578,
		588, 592, 392, 471, 373, 582, 535, 750, 498, 535, 456, 437, 275, 437, 581,
	},
}
-- Everything else ("…", "×") counts as a wide character.
local OTHER = 1000
local STAR_CODE, STAR = 0x2605, 833 -- Builder Sans Bold

local TextMetrics = {}

-- Width of a text in thousandths of the text size. The same few words come again for every screen.
local known: { [string]: { [string]: number } } = {}
local function units(font: string, text: string): number
	local ofFont = known[font]
	if ofFont == nil then
		ofFont = {}
		known[font] = ofFont
	end
	local total = ofFont[text]
	if total == nil then
		local widths = assert(ADVANCE[font], `TextMetrics: no widths for {font}`)
		total = 0
		for _, code in utf8.codes(text) do
			total += if code == STAR_CODE then STAR else widths[code - 31] or OTHER
		end
		ofFont[text] = total
	end
	return total
end

function TextMetrics.width(font: string, text: string, size: number): number
	return units(font, text) * size / 1000
end

-- The words of every paragraph, in units.
local function paragraphs(font: string, text: string): { { number } }
	local result = {}
	for _, paragraph in string.split(text, "\n") do
		local words = {}
		for _, word in string.split(paragraph, " ") do
			table.insert(words, units(font, word))
		end
		table.insert(result, words)
	end
	return result
end

-- Width and line count when words wrap at `width`. A single word that is too wide stays too wide.
local function wrap(text: { { number } }, space: number, size: number, width: number): (number, number)
	local lines, widest = 0, 0
	for _, words in text do
		lines += 1
		local current = -1 -- nothing on the line yet
		for _, word in words do
			local joined = if current < 0 then word else current + space + word
			if current >= 0 and joined * size / 1000 > width then
				lines += 1
				current = word
			else
				current = joined
			end
			widest = math.max(widest, current * size / 1000)
		end
	end
	return widest, lines
end

-- The size TextScaled picks in a box (whole pixels, at most `maximum`), and the width and height it
-- draws.
function TextMetrics.fit(
	font: string,
	text: string,
	maximum: number,
	width: number,
	height: number
): (number, number, number)
	local words, space = paragraphs(font, text), units(font, " ")
	local line = (LINE :: any)[font]
	for size = maximum, 1, -1 do
		if #words * line * size <= height then
			local widest, lines = wrap(words, space, size, width)
			if widest <= width and lines * line * size <= height then
				return size, widest, lines * line * size
			end
		end
	end
	return 0, 0, 0
end

return table.freeze(TextMetrics)
