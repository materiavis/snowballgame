--!strict
-- What an egg station shows, and when its prompt may sell (concept 7.9, 8.5, ADR 0023). Pure:
-- catalogue, odds, rarity display and number formats are passed in, so it is tested headless.
--
-- The chances come from the same table the server rolls with (Rng.eggOdds), so the card can
-- never show other odds than the roll uses. The price is the same formula the server charges.
--
-- The rule of view(): an egg can be bought only while its chances are on the screen. The prompt and
-- the card both follow from the same facts, never from each other.

export type Entry = { id: string, weight: number }

export type OddsRow = {
	rarity: string,
	pet: string, -- the pet's name
	stars: string, -- "★★"; empty for the crown of Secret (8.5: never colour alone)
	rarityName: string,
	chance: string, -- "25%"
	rgb: { number },
}

export type Reveal = {
	name: string,
	rarity: string,
	stars: string,
	rarityName: string,
	bonusText: string, -- "×1.1"
	rgb: { number },
	sparkle: string, -- one star, what the burst throws out
}

export type Facts = {
	loaded: boolean, -- the server's DataLoadStatus
	price: number,
	coins: any, -- attributes of the server, nil until they arrive
	pets: number?,
	room: any,
}
-- Why a press sends nothing. nil: the egg can be bought.
export type Obstacle = "Loading" | "Full" | "Coins"
export type Message = { kind: "Waiting" | "Warning", text: string, autoLocalize: boolean }

-- What is going on round one station.
export type Scene = {
	open: boolean, -- on sale (server attribute)
	promptShown: boolean, -- the player stands at it
	requesting: boolean, -- any request has not ended
	pinned: boolean, -- the request is, or was a moment ago, about this station
	windowOpen: boolean,
	revealing: boolean,
}
export type Shown = { prompt: boolean, card: boolean, world: boolean }

export type Deps = {
	catalogue: {
		petFor: (egg: number, rarity: string) -> string?,
		get: (kind: string) -> { name: string, egg: number, rarity: string }?,
		bonusOf: (record: any) -> number?,
		multiplierText: (value: number, decimals: number) -> string,
	},
	rarity: {
		get: (id: string) -> { name: string, stars: number, symbol: string, rgb: { number } },
	},
	text: { [string]: string }, -- Config.Ui.Text
	multiplierDecimals: number,
	star: string, -- Config.Rarity.StarSymbol
}

local EggStationView = {}

-- The symbol, unless it is the crown: that is an icon, never text.
local function starsOf(tier: { stars: number, symbol: string }): string
	return if tier.stars > 0 then tier.symbol else ""
end

-- "60%", "4%", "0.01%": whole chances without decimals, others with up to two.
function EggStationView.chanceText(weight: number): string
	local rounded = math.floor(weight * 100 + 0.5) / 100
	if rounded % 1 == 0 then
		return `{string.format("%d", rounded)}%`
	end
	local text = string.format("%.2f", rounded)
	text = string.gsub(text, "0+$", "")
	return `{text}%`
end

-- One row per rarity of the odds table that has a pet in this egg, in table order (lowest first).
function EggStationView.oddsRows(egg: number, odds: { Entry }, deps: Deps): { OddsRow }
	local rows: { OddsRow } = {}
	for _, entry in odds do
		local kind = deps.catalogue.petFor(egg, entry.id)
		local info = if kind then deps.catalogue.get(kind) else nil
		if info then
			local tier = deps.rarity.get(entry.id)
			table.insert(rows, {
				rarity = entry.id,
				pet = info.name,
				stars = starsOf(tier),
				rarityName = tier.name,
				chance = EggStationView.chanceText(entry.weight),
				rgb = tier.rgb,
			})
		end
	end
	return rows
end

-- "Need 1.2K more" when the coins do not reach the price, else nil. The amount is rounded up
-- (NumberFormat.price), so the message never understates what is missing.
function EggStationView.missingText(
	price: number,
	coins: any,
	formatPrice: (number) -> string,
	text: { [string]: string }
): string?
	if type(coins) ~= "number" or coins >= price then
		return nil
	end
	return (string.gsub(text.EggNeedMore, "{amount}", formatPrice(price - coins)))
end

-- The server's order: room first, then coins (EggCore.purchase). Only a hint, the server decides.
function EggStationView.obstacle(facts: Facts): Obstacle?
	if not facts.loaded or type(facts.coins) ~= "number" then
		return "Loading"
	end
	if type(facts.room) == "number" and facts.pets ~= nil and facts.pets >= facts.room then
		return "Full"
	end
	if facts.coins < facts.price then
		return "Coins"
	end
	return nil
end

-- The line under the chances, or nil for none.
function EggStationView.obstacleMessage(
	obstacle: Obstacle?,
	facts: Facts,
	formatPrice: (number) -> string,
	text: { [string]: string },
	loadingText: string
): Message?
	if obstacle == "Loading" then
		return { kind = "Waiting", text = loadingText, autoLocalize = true }
	elseif obstacle == "Full" then
		return { kind = "Warning", text = text.PetInventoryFull, autoLocalize = true }
	elseif obstacle == "Coins" then
		local missing = EggStationView.missingText(facts.price, facts.coins, formatPrice, text)
		return if missing then { kind = "Warning", text = missing, autoLocalize = false } else nil
	end
	return nil
end

-- `prompt`: the egg's prompt is on. `card`: the full chances stand on the screen. `world`: the pill
-- and the chances hang at the station.
function EggStationView.shown(scene: Scene): Shown
	local covered = scene.windowOpen or scene.revealing
	local card = scene.open and not covered and (scene.promptShown or scene.pinned)
	return {
		-- Off during a request too: a second press could buy a second egg.
		prompt = scene.open and not covered and not scene.requesting,
		card = card,
		world = not card and not scene.revealing,
	}
end

-- "<uid>:<kind>" from the EggLastHatch attribute.
function EggStationView.parseHatch(value: any): (string?, string?)
	if type(value) ~= "string" then
		return nil, nil
	end
	local uid, kind = string.match(value, "^([%w_%-]+):(%w+)$")
	return uid, kind
end

function EggStationView.reveal(kind: string, deps: Deps): Reveal?
	local info = deps.catalogue.get(kind)
	if info == nil then
		return nil
	end
	local bonus = deps.catalogue.bonusOf({ kind = kind }) or 0
	local value = deps.catalogue.multiplierText(1 + bonus, deps.multiplierDecimals)
	local tier = deps.rarity.get(info.rarity)
	return {
		name = info.name,
		rarity = info.rarity,
		stars = starsOf(tier),
		rarityName = tier.name,
		bonusText = (string.gsub(deps.text.PetsBonus, "{value}", value)),
		rgb = tier.rgb,
		sparkle = deps.star,
	}
end

return table.freeze(EggStationView)
