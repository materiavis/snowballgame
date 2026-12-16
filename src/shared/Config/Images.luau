--!strict
-- The one place for UI image asset IDs (ADR 0020). Id 0 means "not uploaded yet": the icon then
-- shows Glyph instead, so nothing is ever blank. After the upload (a person, CLAUDE.md section
-- 16) only the Id changes. Never put an ID here that was not uploaded from Source.
-- Glyphs are limited to characters of Roblox's bundled emoji font and Builder Sans.

export type Icon = { Id: number, Source: string, Glyph: string }

local FOLDER = "assets/ui/icons/png/"

local function icon(file: string, glyph: string): Icon
	return table.freeze({ Id = 0, Source = `{FOLDER}{file}.png`, Glyph = glyph })
end

local Images = {
	Icons = table.freeze({
		-- Currencies
		Coins = icon("coins", "💰"),
		SnowCoins = icon("snow-coins", "❄"),
		-- Menu buttons: the keys match Config.Ui.LeftButtons.
		Upgrades = icon("upgrades", "⬆"),
		Pets = icon("pets", "🐶"),
		ZoneTeleport = icon("zone-teleport", "📍"),
		Lobby = icon("lobby", "🏠"),
		-- For features that do not exist yet; used only once they work.
		Shop = icon("shop", "🛒"),
		Trade = icon("trade", "🔄"),
		Settings = icon("settings", "⚙"),
		Rebirth = icon("rebirth", "♻"),
		Collection = icon("collection", "📖"),
		-- Signs
		Close = icon("close", "✖"),
		Lock = icon("lock", "🔒"),
		Check = icon("check", "✅"),
		Warning = icon("warning", "⚠"),
		Star = icon("star", "⭐"),
		Info = icon("info", "ℹ"),
		-- Secret rarity: always this icon, never Config.Rarity's symbol as text. The glyph is only
		-- the stand-in until the image is uploaded.
		Crown = icon("crown", "👑"),
		Waiting = icon("waiting", "⏳"),
		Egg = icon("egg", "🥚"),
		Player = icon("player", "🙂"),
		Arrow = icon("arrow", "→"), -- points right; turn Icon.root for other directions
		Plus = icon("plus", "+"),
		Clock = icon("clock", "⏰"),
		Unlock = icon("unlock", "🔓"), -- Lock is "not yet", this one "open now"
		-- Points up; the fingertip is at (0.41, 0.08) of the square. Turn Icon.root round it.
		Hand = icon("hand", "👆"),
		-- Upgrades: the keys match Config.Upgrades.Order with a capital first letter.
		Growth = icon("growth", "📈"),
		WalkSpeed = icon("walk-speed", "👟"),
		Magnet = icon("magnet", "🧲"),
		SellValue = icon("sell-value", "🏷"),
		Stability = icon("stability", "🛡"),
		-- Events and boosts
		FreshSnow = icon("fresh-snow", "🌨"),
		GoldenSnow = icon("golden-snow", "🌟"),
		GrowthBoost = icon("growth-boost", "🚀"),
		CoinBoost = icon("coin-boost", "⚡"),
		LuckBoost = icon("luck-boost", "🍀"),
	}) :: { [string]: Icon },
}

return table.freeze(Images)
