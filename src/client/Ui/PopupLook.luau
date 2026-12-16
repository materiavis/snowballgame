--!strict
-- What a pop-up shows for a text key (ADR 0020 "Pop-ups"). Pure: configs and Rarity are passed in.
-- A find's text in Config.Ui starts with its rarity in symbols and words ("★★★★ Epic: Rock
-- Crystal!"). The pop-up draws that as its own line in the rarity's look, so it is cut off here.

export type Entry = {
	kind: string, -- a key of Config.PopupUi.Kinds; ignored with a rarity
	text: string?, -- nil: only the rarity line
	autoLocalize: boolean?, -- false for a text with a value
	icon: string?, -- instead of the kind's icon
	rarity: string?,
	textSize: number?, -- instead of Config.Ui.TextSize.Popup; not with a rarity
}

local PopupLook = {}

-- Config.Finds item id -> rarity, by the item's pop-up key.
function PopupLook.findRarity(key: string, finds: any): string?
	for _, item in finds.Items do
		if item.PopupKey == key then
			return item.Rarity
		end
	end
	return nil
end

function PopupLook.withoutRarity(text: string, info: { symbol: string, name: string }): string
	local prefix = `{info.symbol} {info.name}: `
	if string.sub(text, 1, #prefix) == prefix then
		return string.sub(text, #prefix + 1)
	end
	return text
end

-- `text` is the finished text of PopupText.format.
function PopupLook.entry(
	key: string,
	text: string,
	hasNumbers: boolean,
	popupUi: any,
	finds: any,
	getRarity: (id: string) -> any
): Entry
	local rarity = PopupLook.findRarity(key, finds)
	local look = popupUi.Keys[key]
	return {
		kind = if look then look.Kind else "Info",
		icon = if look then look.Icon else nil,
		text = if rarity then PopupLook.withoutRarity(text, getRarity(rarity)) else text,
		autoLocalize = not hasNumbers,
		rarity = rarity,
	}
end

-- A banner is never dropped from a full queue and shows longer.
function PopupLook.isBanner(entry: Entry, popupUi: any): boolean
	return entry.rarity ~= nil and popupUi.Banners[entry.rarity] ~= nil
end

return table.freeze(PopupLook)
