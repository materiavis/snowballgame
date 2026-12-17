--!strict
-- Where the screen hints stand (#198, ADR 0025), on every swept screen size: they cover nothing but
-- their own target. Pure, with the real Config.Ui and Config.Tutorial.

local T = require("../../TestKit")
local HudSetup = require("./HudSetup")
local Layout = require("../../../src/client/Ui/Layout")
local TutorialPlace = require("../../../src/client/Ui/TutorialPlace")
local Tutorial = require("../../../src/shared/Config/Tutorial") :: any
local Ui = require("../../../src/shared/Config/Ui") :: any

local Display = Tutorial.Display
local TEXT = 14

local LANDSCAPE = table.clone(HudSetup.SWEEP)
table.insert(LANDSCAPE, { width = 592, height = 360, touch = true })
local ALL = table.clone(LANDSCAPE)
for _, size in HudSetup.PORTRAIT do
	table.insert(ALL, size)
end

local UPRIGHT = table.clone(HudSetup.PORTRAIT)
for width = 320, 500 do
	for _, shape in { 1.6, 1.78, 2.03, 2.2 } do
		table.insert(UPRIGHT, { width = width, height = math.floor(width * shape), touch = true })
	end
end

local function letterOf(kind: string, place: any): number
	local size = if kind == "Keys"
		then Layout.px(Display.KeySize, place.scale)
		else math.floor(place.width * Display.StickKnobFraction)
	return size * Display.KeyTextShare
end

local function inside(r: any, screen: any): boolean
	return r.x >= 0 and r.y >= 0 and r.x + r.width <= screen.width and r.y + r.height <= screen.height
end

-- Every part of the HUD and every clear zone except menu button `index`, by name.
local function others(screen: any, hud: any, index: number): { [string]: any }
	local zones = Layout.zones(screen, Ui)
	local list: { [string]: any } = {
		coins = hud.coins,
		gain = hud.gain,
		ballSize = hud.ballSize,
		zoneName = hud.zoneName,
		hint = hud.hint,
		ball = zones.ball,
		joystick = zones.joystick,
		jump = zones.jump,
	}
	for other, r in hud.menuButtons do
		if other ~= index then
			list[`button {other}`] = r
		end
	end
	for row, r in hud.reserved.events do
		list[`event {row}`] = r
	end
	return list
end

return T.suite("TutorialPlace", function(test)
	test("the hint at the Upgrades button covers no other part, with 1 to 4 buttons", function()
		for _, screen in ALL do
			for count = 1, #Ui.LeftButtons do
				local hud = Layout.hud(screen, Ui, count)
				local place = TutorialPlace.button(screen, hud, 1, Ui, Display, Layout)
				local at = `{HudSetup.name(screen)} with {count}`
				local nudge = Layout.px(Display.HandNudge, hud.scale)
				local parts: { [string]: any } = { badge = place.badge, arrow = place.arrow }
				local hand = TutorialPlace.handRect(place.hand.tip, place.hand.size, Display)
				parts.hand = { x = hand.x, y = hand.y - nudge, width = hand.width, height = hand.height + nudge }
				local reach = TutorialPlace.ringReach(hud.scale, Display)
				local target = place.target
				parts.ring = {
					x = target.x - reach,
					y = target.y - reach,
					width = target.width + 2 * reach,
					height = target.height + 2 * reach,
				}
				for part, r in parts do
					T.isTrue(inside(r, screen), `{at}: {part} on the screen`)
					T.isTrue(inside(r, screen) and r.x >= place.area.x - 1e-6, `{at}: {part} in the area for pop-ups`)
					for name, other in others(screen, hud, 1) do
						T.equal(Layout.overlaps(r, other), false, `{at}: {part} over {name}`)
					end
				end
			end
		end
	end)

	test("the key on the corner: readable, its edge on the screen and the button's middle free", function()
		for _, screen in ALL do
			local hud = Layout.hud(screen, Ui, #Ui.LeftButtons)
			local place = TutorialPlace.button(screen, hud, 1, Ui, Display, Layout)
			local badge, target = place.badge, place.target
			local at = HudSetup.name(screen)
			T.isTrue(badge.x >= Display.Edge, `{at}: edge free at the left, {badge.x}`)
			T.isTrue(math.floor(badge.width * Display.BadgeTextShare + 0.5) >= TEXT, `{at}: letter`)
			T.isTrue(badge.x + badge.width < target.x + target.width / 2 + 1, `{at}: left half only`)
			T.isTrue(place.hand.size >= 30, `{at}: hand {place.hand.size}`)
		end
	end)

	test("an arrow only where nothing stands beside the button", function()
		local function arrowOn(width: number, height: number, touch: boolean, count: number): boolean
			local screen = { width = width, height = height, touch = touch }
			local hud = Layout.hud(screen, Ui, count)
			return TutorialPlace.button(screen, hud, 1, Ui, Display, Layout).arrow ~= nil
		end
		T.isTrue(arrowOn(1920, 1080, false, 4), "one column on the desktop")
		T.equal(arrowOn(844, 390, true, 4), false, "two columns: it would point over Teleport")
		T.equal(arrowOn(568, 262, true, 4), false, "one row")
		T.isTrue(arrowOn(844, 390, true, 2), "one column on a phone")
	end)

	test("keys and stick: off the ball, the joystick and the jump button, and readable", function()
		for _, screen in LANDSCAPE do
			for _, kind in { "Keys", "Stick", "Joystick" } do
				local place = TutorialPlace.controls(kind, screen, Ui, Display, Layout)
				local at = `{HudSetup.name(screen)} {kind}`
				local zones = Layout.zones(screen, Ui)
				T.isTrue(inside(place, screen), `{at} on the screen`)
				T.equal(Layout.overlaps(place, zones.ball), false, `{at} off the ball`)
				if kind ~= "Joystick" or not screen.touch then
					for _, zone in Layout.zoneList(zones) do
						T.equal(Layout.overlaps(place, zone), false, `{at} off the touch controls`)
					end
				end
				T.isTrue(letterOf(kind, place) >= TEXT, `{at}: letter {letterOf(kind, place)}`)
			end
		end
	end)

	test("touch: the symbol is in the middle of the joystick zone, also held upright", function()
		for _, screen in ALL do
			local joystick = Layout.zones(screen, Ui).joystick
			if joystick then
				local place = TutorialPlace.controls("Joystick", screen, Ui, Display, Layout)
				T.near(place.x + place.width / 2, joystick.x + joystick.width / 2, 1e-6)
				T.isTrue(place.y >= joystick.y and place.y + place.height <= joystick.y + joystick.height)
			end
		end
	end)

	test("held upright, 320 to 500 wide: keys and stick are readable, on the screen and off the ball", function()
		for _, screen in UPRIGHT do
			for _, kind in { "Keys", "Stick" } do
				local place = TutorialPlace.controls(kind, screen, Ui, Display, Layout)
				local at = `{HudSetup.name(screen)} {kind}`
				T.isTrue(inside(place, screen), at)
				T.equal(Layout.overlaps(place, Layout.zones(screen, Ui).ball), false, at)
				T.isTrue(letterOf(kind, place) >= TEXT, `{at}: letter {letterOf(kind, place)}`)
			end
		end
	end)

	test("a turned hand keeps its fingertip where it is", function()
		for _, turn in { 0, Display.KeyHandTurn, Display.StickHandTurn, 180 } do
			local size = 50
			local centre = TutorialPlace.handCentre({ x = 100, y = 80 }, size, turn, Display)
			-- The tip from the centre, turned like Roblox does it (clockwise, y down).
			local dx, dy = (Display.HandTip[1] - 0.5) * size, (Display.HandTip[2] - 0.5) * size
			local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
			T.near(centre.x + dx * cos - dy * sin, 100, 1e-6, `{turn}`)
			T.near(centre.y + dx * sin + dy * cos, 80, 1e-6, `{turn}`)
		end
	end)
end)
