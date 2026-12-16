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

function TextMetrics.width(font: string, text: string, size: number): number
	local widths = assert(ADVANCE[font], `TextMetrics: no widths for {font}`)
	local total = 0
	for _, code in utf8.codes(text) do
		total += if code == STAR_CODE then STAR else widths[code - 31] or OTHER
	end
	return total * size / 1000
end

-- Width and line count when words wrap at `width`. A single word that is too wide stays too wide.
local function wrap(font: string, text: string, size: number, width: number): (number, number)
	local first, rest = string.match(text, "^(.-)\n(.+)$")
	if first then
		local widestFirst, linesFirst = wrap(font, first, size, width)
		local widestRest, linesRest = wrap(font, rest, size, width)
		return math.max(widestFirst, widestRest), linesFirst + linesRest
	end
	local lines, widest, current = 1, 0, ""
	for _, word in string.split(text, " ") do
		local joined = if current == "" then word else `{current} {word}`
		if current ~= "" and TextMetrics.width(font, joined, size) > width then
			lines += 1
			current = word
		else
			current = joined
		end
		widest = math.max(widest, TextMetrics.width(font, current, size))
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
	for size = maximum, 1, -1 do
		local widest, lines = wrap(font, text, size, width)
		if widest <= width and lines * (LINE :: any)[font] * size <= height then
			return size, widest, lines * (LINE :: any)[font] * size
		end
	end
	return 0, 0, 0
end

return table.freeze(TextMetrics)
