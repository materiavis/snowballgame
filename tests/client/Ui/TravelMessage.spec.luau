--!strict
-- The travel message in the shared pop-up (#198, ADR 0025), with the real controllers: every state
-- shows, reads well and goes away.

local T = require("../../TestKit")
local HudSetup = require("./HudSetup")
local TutorialSetup = require("./TutorialSetup")
local Layout = require("../../../src/client/Ui/Layout")
local PopupUi = require("../../../src/shared/Config/PopupUi") :: any
local Travel = require("../../../src/shared/Config/Travel") :: any
local Ui = require("../../../src/shared/Config/Ui") :: any

local PHONE, SMALLEST = HudSetup.PHONE, HudSetup.SMALLEST
local GRACE = Travel.MessageGraceSeconds

local function start(place: any?, size: any?, status: string?): TutorialSetup.Setup
	local attributes: { [string]: any } = table.clone(HudSetup.ATTRIBUTES)
	attributes.DataLoadStatus = status or "Loaded"
	return TutorialSetup.start(place or "lobby", size or PHONE, attributes)
end

-- The message on the screen, or nil. A pop-up that fades out is gone once its motion has ended.
local function text(s: TutorialSetup.Setup, place: string?): string?
	s.settle()
	local popup = s.gui(if place == "simulator" then "SimulatorHud" else "LobbyHud"):FindFirstChild("Popup")
	if not popup.Visible then
		return nil
	end
	return popup:FindFirstChild("Text", true).Text
end

return T.suite("Travel message (ADR 0025)", function(test)
	test("every notice has a look that exists, and only a running travel stays", function()
		for key in Travel.Messages do
			local look = Travel.MessageLooks[key]
			T.isTrue(look and PopupUi.Kinds[look.Kind], key)
		end
		for key in Travel.MessageLooks do
			T.isTrue(Travel.Messages[key], key)
		end
		for _, key in { "SaveFailed", "TeleportFailed" } do
			T.equal(Travel.MessageLooks[key].Kind, "Failed", "orange")
			T.equal(Travel.MessageLooks[key].Stays, false, key)
		end
		T.equal(Travel.Messages.NotReady, Ui.Text.StillLoading, "one sentence for it in the game")
		T.isTrue(Travel.MessageMaxSeconds > Travel.TeleportTimeout + Travel.TeleportRetryMax)
	end)

	test("travelling shows until the travel failed, then the failure shows for a while", function()
		local s = start()
		T.equal(text(s), nil, "nothing before")
		s.set("DataLoadStatus", "Teleported")
		T.equal(text(s), Ui.Text.PortalTravelling)
		s.h.advance(20)
		T.equal(text(s), Ui.Text.PortalTravelling, "stays")
		-- The profile comes back, then the notice, as the server sends them.
		s.set("DataLoadStatus", "Loaded")
		s.notice("TeleportFailed")
		T.equal(text(s), Travel.Messages.TeleportFailed)
		s.h.advance(Travel.MessageSeconds - 0.1)
		T.equal(text(s), Travel.Messages.TeleportFailed)
		s.h.advance(0.2)
		T.equal(text(s), nil, "nothing stays")
	end)

	test("trying again stays over the next attempt, in either order of status and notice", function()
		for _, statusFirst in { true, false } do
			local s = start()
			s.set("DataLoadStatus", "Teleported")
			if statusFirst then
				s.set("DataLoadStatus", "Loaded")
				s.notice("TeleportRetry")
			else
				s.notice("TeleportRetry")
				s.set("DataLoadStatus", "Loaded")
			end
			s.h.advance(Travel.TeleportRetryMax)
			T.equal(text(s), Travel.Messages.TeleportRetry, `status first: {statusFirst}`)
			s.set("DataLoadStatus", "Teleported")
			T.equal(text(s), Travel.Messages.TeleportRetry, "the next attempt keeps it")
			s.set("DataLoadStatus", "Loaded")
			s.notice("TeleportFailed")
			s.h.advance(Travel.MessageSeconds + 0.1)
			T.equal(text(s), nil)
		end
	end)

	test("a travel that ends without a notice takes its message with it", function()
		local s = start()
		s.set("DataLoadStatus", "Teleported")
		s.set("DataLoadStatus", "Loaded")
		s.h.advance(GRACE + 0.1)
		T.equal(text(s), nil)
		s.notice("SaveRetry")
		T.equal(text(s), Travel.Messages.SaveRetry)
		s.h.advance(Travel.MessageMaxSeconds + 0.1)
		T.equal(text(s), nil, "and at the latest after MessageMaxSeconds")
	end)

	test("the profile back right after a notice ends the message, if no attempt gave it away", function()
		local s = start("simulator", PHONE, "Failed")
		s.notice("TeleportRetry")
		s.h.advance(0.2)
		s.set("DataLoadStatus", "Loaded")
		s.h.advance(GRACE + 0.1)
		T.equal(text(s, "simulator"), nil)
	end)

	test("Studio: a retry that works ends its message, though no change of the status is seen", function()
		for _, fires in { false, true } do
			local s = start()
			s.set("TravelState", "Waiting")
			s.notice("TeleportRetry")
			s.h.advance(Travel.TeleportRetryBase)
			s.set("TravelState", "Teleporting")
			if fires then
				s.set("DataLoadStatus", "Loaded") -- given away and taken back: the same value again
			end
			T.equal(text(s), Travel.Messages.TeleportRetry)
			s.set("TravelState", "Done")
			s.h.advance(GRACE + 0.1)
			T.equal(text(s), nil)
		end
	end)

	test("the same status again right after a notice does not end the message", function()
		local s = start()
		s.notice("TeleportRetry")
		s.set("DataLoadStatus", "Loaded")
		s.h.advance(Travel.TeleportRetryBase)
		T.equal(text(s), Travel.Messages.TeleportRetry)
	end)

	test("once the second save has worked it says teleporting, also from a portal", function()
		for _, portal in { "", "Travelling" } do
			local s = start()
			s.set("PortalState", portal)
			s.notice("SaveRetry")
			s.h.advance(Travel.SaveRetryDelay)
			T.equal(text(s), Travel.Messages.SaveRetry)
			s.set("DataLoadStatus", "Teleported")
			T.equal(text(s), Ui.Text.PortalTravelling)
			s.set("DataLoadStatus", "Loaded")
			s.notice("TeleportFailed")
			s.h.advance(Travel.MessageSeconds + 0.1)
			T.equal(text(s), nil)
		end
	end)

	test("the load failure in the Simulator goes when the progress is there after all", function()
		local s = start("simulator", PHONE, "Failed")
		s.notice("LoadFailedReturn")
		T.equal(text(s, "simulator"), Travel.Messages.LoadFailedReturn)
		s.h.advance(Travel.LoadFailReturnDelay)
		s.set("DataLoadStatus", "Loaded")
		s.h.advance(GRACE + 0.1)
		T.equal(text(s, "simulator"), nil)
	end)

	test("in the Simulator the load hint is gone while a travel message is there, in either order", function()
		for _, statusFirst in { true, false } do
			local s = start("simulator", PHONE, if statusFirst then "Failed" else "Loaded")
			local hint = s.gui("SimulatorHud").LoadHint
			T.equal(hint.Visible, statusFirst)
			s.notice("LoadFailedReturn")
			s.set("DataLoadStatus", "Failed")
			s.settle()
			T.equal(hint.Visible, false, "only the travel message")
			s.popup.show("PetInventoryFull")
			s.settle()
			T.equal(hint.Visible, false, "also while a pop-up shows in front of it")
			s.h.advance(Travel.MessageMaxSeconds + 0.1)
			s.h.advance(Ui.Popup.DurationSeconds)
			s.settle()
			T.equal(text(s, "simulator"), nil)
			s.h.fire(s.gui("SimulatorHud").Popup, "prop:Visible")
			T.equal(hint.Visible, true, "back when the message is over and the load still failed")
		end
	end)

	test("a listener that fails does not stop the message from ending", function()
		local s = start("simulator")
		local popups = s.h.load("Client/Controllers/PopupController")
		local seen = {}
		local calls = 0
		popups.onMessageChanged(function()
			calls += 1
			if calls == 2 then -- the first call only tells the state at the start
				error("a listener fails")
			end
		end)
		popups.onMessageChanged(function(hasMessage: boolean)
			table.insert(seen, hasMessage)
		end)
		-- Roblox reports the error of a spawned thread and goes on; the harness hands it to the test.
		local ok, problem = pcall(s.notice, "TeleportFailed")
		T.equal(ok, false)
		T.isTrue(string.find(tostring(problem), "a listener fails", 1, true) ~= nil)
		T.equal(text(s, "simulator"), Travel.Messages.TeleportFailed)
		s.h.advance(Travel.MessageSeconds + GRACE + 1)
		T.equal(text(s, "simulator"), nil, "its time still ends")
		T.equal(seen[#seen], false, "and the other listener hears the end")
	end)

	test("one message at a time: the portal's own, and a newer one stays when a travel ends", function()
		local s = start()
		s.set("PortalState", "Travelling")
		s.set("DataLoadStatus", "Teleported")
		T.equal(text(s), nil, "the portal shows its own message")
		s.set("PortalState", "")
		s.set("DataLoadStatus", "Loaded")
		s.set("DataLoadStatus", "Teleported")
		local other = s.popup.message({ kind = "Waiting", text = "Other" })
		s.set("DataLoadStatus", "Loaded")
		s.h.advance(GRACE + 0.1)
		T.equal(text(s), "Other", "a travel closes only its own message")
		other.close()
		T.equal(text(s), nil)
	end)

	test("beside an open window every message is readable on phones held sideways", function()
		for _, size in { SMALLEST, HudSetup.SMALL, PHONE, HudSetup.DESKTOP } do
			local s = start("simulator", size)
			s.menu.open("Upgrades")
			for key, message in Travel.Messages do
				s.notice(key)
				T.equal(text(s, "simulator"), message)
				local label = s.gui("SimulatorHud"):FindFirstChild("Popup"):FindFirstChild("Text", true)
				local found = HudSetup.drawn(s, label)
				T.isTrue(found >= 14, `{HudSetup.name(size)} {key}: {found}`)
			end
		end
	end)

	test("an unknown key or a text from the server shows nothing", function()
		local s = start()
		for _, key in { "Nope", 5, true, {}, "Teleport failed. You stay here." } :: { any } do
			s.notice(key)
			T.equal(text(s), nil)
		end
	end)

	test("every message at the edge sizes: readable, also 40 % longer, and clear of HUD and controls", function()
		for _, size in { SMALLEST, HudSetup.SMALL, PHONE, HudSetup.DESKTOP } do
			local s = start("simulator", size)
			for key, message in Travel.Messages do
				s.notice(key)
				T.equal(text(s, "simulator"), message)
				local gui = s.gui("SimulatorHud")
				local popup = gui:FindFirstChild("Popup")
				local label = popup:FindFirstChild("Text", true)
				local at = `{HudSetup.name(size)} {key}`
				T.isTrue(HudSetup.drawn(s, label) >= 14, `{at}: {HudSetup.drawn(s, label)}`)
				local x, y, width, height = s.h.rect(popup)
				local r = { x = x, y = y, width = width, height = height }
				for name, zone in Layout.zones(size, Ui) :: any do
					-- Layout.popup: a phone has no room above the ball, so every pop-up stands a little
					-- over the top of its zone there.
					if type(zone) == "table" and not (name == "ball" and size.touch) then
						T.equal(Layout.overlaps(r, zone), false, `{at} over {name}`)
					end
				end
				for _, id in Ui.LeftButtons do
					local button = gui:FindFirstChild(`{id}Button`)
					if button and button.Visible then
						local bx, by, bw, bh = s.h.rect(button)
						T.equal(
							Layout.overlaps(r, { x = bx, y = by, width = bw, height = bh }),
							false,
							`{at} over a button`
						)
					end
				end
				-- The pop-up follows its text, so a translation is another message and not another text in
				-- the same box.
				s.popup.message({ kind = "Waiting", text = HudSetup.longer(message) })
				T.equal(text(s, "simulator"), HudSetup.longer(message))
				T.isTrue(HudSetup.drawn(s, label) >= 12, `{at} longer: {HudSetup.drawn(s, label)}`)
			end
		end
	end)
end)
