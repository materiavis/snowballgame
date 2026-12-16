# ADR 0023: Egg station card, purchase gate and hatch reveal

**Status:** Proposed (final status with the merge of its PR).

Replaces the parts "Egg station" (label on the client) and "Hatch reveal" of ADR 0013. Everything on the server there stays: remote, price, roll, cooldown, attributes.

## Context

ADR 0013 built a first label: one panel at the station in studs, whose text shrinks with distance, and a reveal inside that panel. The chances of an egg must be readable before every purchase (concept 8.5), also on small phones, and the new pet gets an effect per rarity (7.9). Source: #197, part of #195.

## Decision

1. **No purchase without the chances.** `EggStationView.shown` decides from the same facts whether the prompt is on and whether the chances card stands on the screen. While a window is open, a reveal runs or a request is under way, `ProximityPrompt.Enabled` is false on that client. It is recomputed from the server's `EggOpen` attribute, never saved and restored. `PromptTriggered` checks once more that the card shows that egg before it sends `EggHatch`.
2. **Two places for one card.** At the station: a pill (name, price; up to 80 studs) and the chances (up to 40 studs), sized in pixels. At the prompt: the card stands on the screen in the `ScreenGui` `EggStationCard`, clear of HUD, touch controls and ball. On phones too low for it, it is the compact card: lower rows, and the message takes the place of the name.
3. **Boosts and events step aside.** The card goes below the event area at the top right (#46). Where that does not fit, `EggLayout.dock` says `coversEvents`, and the ScreenGuis in `PetUi.EggStation.Dock.YieldingGuis` are off while the card shows.
4. **One answer, also a late one.** A request is confirmed only by `EggLastHatch`. After 5 s without it the card says "No answer yet…" and not "Try again", and the prompt stays off until that message is gone. A late answer still plays the reveal.
5. **The reveal is the only message about a new pet.** It stands at the station, or on the screen, under the top centre of the HUD, when circle and card would leave the screen or touch the HUD there (`Layout.hud`), or when the station gets unloaded. This is decided once, when it starts. While it runs it keeps the server's `PetHatched` pop-up away (`PopupController.mute`, renewed every 0.3 s, so it ends with the reveal or a skip). A hatch without a reveal (a pet this client does not know) still shows the pop-up. Times are in `Config.Eggs.Reveal`. Tweens and timers only. From `HoldAt` on a press ends it; a new hatch replaces it at once. Legendary and Secret add the banner and a colour at the screen edges. With Roblox's "Reduce motion", or `PetUi.EggReveal.FewerEffects`, wobble, burst and edge colour are left out.

## Reason

One rule for prompt and card makes "never without the chances" testable for every combination. Pixels instead of studs keep the text sizes of ADR 0008 at every distance.

## Rejected options

- The chances only at the station: they leave the screen when the player stands close, and phones have no room for 14 px text there.
- Keeping the card visible over an open window: it would cover the window on phones.
- "No answer. Try again." as in other requests: the first answer can still come, and a second press would buy a second egg.
- Two separate places for card and events on phones: there is not enough room between HUD, ball and jump button.

## Consequences

- A GUI at the top right that shall step aside is added to `YieldingGuis`. A controller that sets `Enabled` of its own GUI must then use something else to hide it.
- The client gate is a display rule. The server still validates every request itself.
- Playtest handles: `PlayerGui.EggStationCard` (`EggIndex`, `CoversEvents`), `EggStationLabel`, `EggStationChances`, `EggReveal` (`Rarity`, `Phase`, `Host`), `EggRevealTint`.
