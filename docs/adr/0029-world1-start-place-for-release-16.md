# 0029: World 1 as the start place for the release «Testversion ab 16»

**Status:** Accepted with merge of PR #263.

Implements #262 (owner decision, Marco, 2026-12-17). Builds on ADR 0003 ("Places", "Load failure"), ADR 0006 (player data and session locking), ADR 0011 (TravelService) and ADR 0015 (Lobby portals and first-join hints). Number 0029: 0025 to 0028 are taken on open branches.

## Context

**Question:** which place do players join first in the public release «Testversion ab 16» on 2026-12-18?

The release scope is zone 1 with its stations, Egg 1, selling, upgrades and saving. Zone 2 (PR #255) waits until after the release. Concept 10.1 says new players start in the Lobby, but `world/lobby/` holds no map on `main` (the Lobby place only has the Studio test geometry), and the teleports Lobby ↔ World 1 have never run live: in Studio TravelService uses the stub (`game.PlaceId == 0`, ADR 0011).

Audit of World 1 on `main` for Lobby references a player could see while `Config.Places.Lobby = 0` on a live server (#262):

- The left-edge «Lobby» button is never registered with `MenuController.registerButton`; only the Studio placeholder `HudTestButtons` (Studio at PlaceId 0) shows it. Hidden live.
- No client calls `TravelController.RequestLobby()` or the `TravelRequestLobby` remote; the server refuses it live, because the Lobby is not published.
- Portals and the Lobby hints (`LobbyMove`, `LobbyMultiArrow`) exist only in the Lobby place.
- A player who rejoins joins the start place, which is World 1 again.
- `TravelService/LoadFailReturn`: after `Config.Travel.LoadFailuresBeforeLobby` failed loads it showed `LoadFailedReturn` («… Zurück zur Lobby …»), waited `LoadFailReturnDelay`, then found no published Lobby, logged a warning and did nothing. The player was promised a Lobby trip that never came. This is the one reference that needed a change.

## Decision

1. **World 1 (place `world1`) is the start place of the experience** for this release. The Lobby place is not published; it comes later as an update. `Config.Places` stays `0` everywhere in the repository; humans fill the IDs at publish.
2. **LoadFailReturn resolves the Lobby before it says anything.** If the Lobby is not available on this server (no destination, or `placeId == 0` on a live server, i.e. `allowUnpublished == false`), the player gets the new message `LoadFailedRetry` («Deine Daten laden gerade nicht. Neuer Versuch …»), no teleport is attempted, TravelService logs one warning (`LoadFailReturn for <name> skipped: Lobby is not published (Config.Places); the load is retried`) and emits `Refused` for the intent `LoadFailReturn`. The failure count starts over, so the message comes once per `LoadFailuresBeforeLobby` failed loads, not on every failure. DataService keeps retrying the load every `Config.Data.LoadRetryInterval` (30 s), unchanged. With a published Lobby (`placeId ≠ 0`) and in the Studio stub (`allowUnpublished = true`) the behaviour is exactly as before: `LoadFailedReturn`, the delay, the teleport to the Lobby. The same applies to the Arena place, which uses the same module.

**Reason:** World 1 already holds everything in the release scope and has been played in Studio; a Lobby needs a map and the first live teleports on release night. The load-failure message must not promise a place that does not exist.

| Question | Decision | Reason | Rejected options | Source |
|---|---|---|---|---|
| Which place do players join first in the release of 2026-12-18? | World 1 is the start place; the Lobby comes later as an update. | Everything in scope is in World 1; the Lobby has no map and its teleports never ran live. | (b) A simple Lobby with ground, spawn and portal: about 4–6 h, and the first live Lobby ↔ World 1 teleports would happen on release night. (c) Publish the Lobby as start place with only its Studio test geometry: not possible, that geometry is built only in Studio at PlaceId 0. | #262, owner decision Marco 2026-12-17 |
| What does a player see when the load keeps failing and there is no Lobby? | `LoadFailedRetry` once per round of `LoadFailuresBeforeLobby` failed loads; no teleport; DataService keeps retrying. | The player learns the load is retried, and is not promised a trip that never happens. | (a) Keep `LoadFailedReturn` and fail silently (today's state: a broken promise). (b) Kick the player with a rejoin message: a rejoin lands on the same kind of server and the load retry already runs. (c) Change the existing `LoadFailedReturn` text: it is right wherever a Lobby exists. | #262 AC2 |

## What players see

- They join World 1. Until their profile is loaded they stand at the SpawnLocation of the `Placeholder` area (`world/world1/Placeholder.rbxmx`, at x = 0, z = 0), because `Zone01` has no SpawnLocation. As soon as the profile is loaded ZoneService's `placeAtStart` moves them to the start of their zone (zone 1 for a new player). Known and accepted for this release; a SpawnLocation at the zone 1 start is a follow-up.
- No Lobby button, no portal, no Lobby hint. Leaving and rejoining lands in World 1 again.
- If the load keeps failing: `LoadFailedRetry` every second failed load (about once a minute), while the game keeps trying.

## Later: the Lobby as start place without losing progress

Facts from the code on `main` (checked for this ADR):

- Player data lives in the experience's (universe's) DataStores, not per place. Profiles: `Config.Data.ProfileStoreName = "PlayerData"`, key `Config.Data.ProfileKeyPrefix .. UserId` = `user_<UserId>`. Trade ledger: `TradeLedger`, keys `trade_…`. Leaderboards: OrderedDataStores `Board_TotalCoins`, `Board_HighestZone`, `Board_Rebirths`, `Board_Wins`, `Board_Freezes`, `Board_Level`. Presence is the MemoryStore hash map `Presence`, also per experience.
- No store name or key contains a PlaceId. DataService reads `game.PlaceId` only to choose the in-memory `FakeStore` (PlaceId 0) or the real DataStoreService (`StoreProvider.select`); PresenceStore does the same for MemoryStore.
- Roblox does not let you change which place is an experience's start place (platform behaviour, not code in this repository).

Therefore the later switch is:

1. Publish World 1 **into a new place of the same experience**.
2. Publish the Lobby build **onto the existing start place** (the place that runs World 1 after this release).
3. Set `Config.Places.Lobby` to the start place ID and `Config.Places.Worlds[1]` to the new place ID, in the same release; publish both places with that config.
4. Ship it with «Shut down all servers», so every open World 1 server saves and releases its locks in `BindToClose` before players come back.

**Never publish the Lobby as a new experience.** A new universe has empty DataStores: every player would start over. Store names, key prefixes and the save format stay unchanged; the switch needs no data migration.

Side effects to plan for:

- Existing players see the Lobby first-join hints once: `LobbyMove` is not in their `tutorial.hints`, and `tutorial.seenSingleArrow` is `false` (it is set by the first portal travel), so the single arrow to the portal shows on their first Lobby visit.
- Place-level settings (server size, name, description, icons) belong to a place, so they must be set again on the new World 1 place. The start place keeps its settings, which then apply to the Lobby.
- The Lobby ↔ World 1 teleports and the session-lock hand-over (`PrepareTeleport` / load on the other server, ADR 0006, ADR 0011) then run live for the first time. They need their own live test on a private copy before the update.
- `LoadFailReturn` then sends players back to the Lobby again (`LoadFailedReturn`), because `Config.Places.Lobby ≠ 0`.

## Consequences

- The release needs no new place, map or live teleport. World 1's behaviour is unchanged except for the load-failure message.
- The game deviates from concept 10.1 («new players start in the Lobby») for this release only. Notion stays the source for game design.
- The Lobby update is a publish-order task (above), not a data migration, as long as it stays in the same experience.
- `LoadFailReturn` now resolves the Lobby before the message on every server; with a published Lobby the result is the same as before, so ADR 0011 "Load failure outside the Lobby" still describes that case.
- Follow-up: a SpawnLocation at the zone 1 start in World 1, so new players never see the `Placeholder` area while their profile loads.
