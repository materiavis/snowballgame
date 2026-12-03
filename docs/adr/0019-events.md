# 0019: Server events Fresh Snow and Golden Snow

**Status:** Accepted with merge of PR #165.

Implements `7.11-events` (#46) from the `EventService` row of [ADR 0003](0003-snow-rush-intake.md). Uses the ball growth seam (ADR 0002, `GrowthModifiers`), selling and its bonus flags (ADR 0012), the HUD and pop-ups (ADR 0008) and the Net layer only through `PopupService` (ADR 0005).

## Context

Concept 7.11 (v5, approved) says: Fresh Snow (Neuschnee) every 15 minutes for 2 minutes doubles growth, is announced 10 seconds ahead and has a snowfall effect; Golden Snow (Goldener Schnee) about once per hour for 1 minute makes every sold ball count three times. Events run per server and apply to every player on it. The developer product "Neuschnee sofort" (9.3) starts an extra Fresh Snow for everyone on the server and shows who bought it; the normal schedule keeps running (Q15 default: server-wide). Schedule and effect are Fix (start values already in `Config/Events.luau`), effects and sounds are Spielraum. Acceptance: Fresh Snow every 15 minutes for 2 minutes, a countdown top right shows the next event, a ball sells for three times the coins during Golden Snow.

**Question:** how do the server, the growth, the sale and the client agree on when an event runs, without the client deciding anything and without a playtester waiting 15 or 60 minutes?

## Decision

**Layout.**

| Module | Kind | Role |
|---|---|---|
| `src/places/simulator/server/EventService/EventSchedule` | pure | Per-kind cadence, start/extend/end, announcement, extra starts, Studio time scale, `startIn`, `endNow`. Times are passed in. |
| `EventService/EventSwitches` | pure parsers + Roblox bind | Studio switches. |
| `EventService/init` | Roblox | Clock, replicated state, the effect queries, announcements, Studio diagnostics. |
| `src/places/simulator/client/EventHudController/EventView` | pure | Countdown texts, running rows, row layout. |
| `EventHudController/Snowfall` | client | Snowfall particles around the camera. |
| `EventHudController/init` | client | The `EventHud` ScreenGui. |
| `Config/Events.luau` | data | New technical keys (kinds, flag name, step interval, state folder and attribute names, snowfall look, Studio range, diagnostic names). The 7.11 start values are unchanged. |
| `Config/Ui.luau` | data | Pop-up keys and texts, `EventPopups`, `EventHud` sizes, HUD texts. |

**Schedule (server only, per server).** Each kind runs on its own fixed cadence from the moment `EventService` starts: the first Fresh Snow one interval (900 s) after the server start, then every 900 s, each for 120 s; Golden Snow every 3600 s for 60 s. Time is `workspace:GetServerTimeNow()`. A Heartbeat step every `Config.Events.StepInterval` (0.25 s) starts, ends and announces events. Whether an event is active is decided from its end time at the moment growth or a sale asks, so an effect never runs past its end by a step. A server that stalled past several starts runs one event and keeps the cadence. Golden Snow uses the exact 3600 s interval ("about once per hour"), so at every full hour it overlaps a Fresh Snow (see open questions).

**Overlap and extra starts.** Fresh Snow and Golden Snow are independent; when both run, both effects apply. A start of a kind that is already running extends it to the later end and never shortens it. `EventService.StartExtraFreshSnow(buyer: Player)` (for the 9.3 receipt handler) starts Fresh Snow now, or extends a running one to now + 120 s, and records the buyer's display name; it never moves the regular cadence. It checks that `buyer` is a Player still in the game and returns `false, "BadBuyer"` / `"NotStarted"` otherwise. There is no MarketplaceService code here; that is #9.3.

**Growth ×2 (AC1).** `BallService/GrowthModifiers` (the seam between growth and its outside factors) gets `eventMultiplier()` and `setEventSource`. BallService sets `EventService.GrowthMultiplier` as the source: `Config.Events.FreshSnowGrowthMultiplier` (2) while Fresh Snow runs, else 1. `BallStep.growBall` multiplies the existing surface factor with it; nothing else in growth changes (speed limit, range, surfaces and collisions stay as in ADR 0002). A broken source (not a finite number ≥ 0) counts as 1. The client does not predict growth; it shows the server's `BallSizeMetres`.

**Golden Snow ×3 (AC3).** `activeBonusFlags` in `SellService/init` (the only place the sale reads bonuses, ADR 0012) sets the flag `Config.Events.GoldenSnowSellBonus` (`GoldenSnow`) to `EventService.IsActive("GoldenSnow")` at the moment of the sale. `Formulas.Economy.sellBonus` then applies `Config.Economy.SellMultipliedBonuses.GoldenSnow` (3). The sale formula is unchanged. A ball sold during the event gets ×3; one sold a moment after the end gets ×1.

**Replicated state (no remote).** `EventService` creates `ReplicatedStorage.ServerEvents` (Folder, `Config.Events.StateFolderName`) and writes on every server, on change only:

| Attribute | Value |
|---|---|
| `FreshSnowNextAt` | server time of the next regular Fresh Snow start |
| `FreshSnowEndsAt` | server time the running Fresh Snow ends; `0` while none runs |
| `FreshSnowBuyer` | display name of the buyer of the running extra Fresh Snow, `""` otherwise |
| `GoldenSnowNextAt` | server time of the next Golden Snow start |
| `GoldenSnowEndsAt` | server time the running Golden Snow ends; `0` while none runs |

The client sends nothing for events. Server-written attributes on a server-created instance do not replicate back, so no client value reaches the schedule, the growth or the sale. There is no handler to validate.

**Countdown top right (AC2).** `EventHudController` builds `PlayerGui.EventHud` (CoreUISafeInsets like the Simulator HUD, `DisplayOrder` = `Config.Ui.DisplayOrder.Hud`). Rows sit against the right margin, starting one row below the HUD's top row (the top row's right side is the load hint's place, ADR 0008), each one HUD row high and `Config.Ui.EventHud.Width` (170) scaled wide:
- `Next`, always: caption "Next: Fresh Snow" / "Next: Golden Snow", value the time until it (`m:ss`, `h:mm:ss` from an hour on, rounded up).
- One row per running event: "Fresh Snow ×2 growth" or, for an extra start, "Fresh Snow from <buyer>"; "Golden Snow ×3 coins"; value "<m:ss> left".
The client refreshes every `Config.Ui.EventHud.RefreshInterval` (0.2 s) and on every state change, against `workspace:GetServerTimeNow()`. Missing or broken attributes show no row, never an error. The headless spec checks the rows on five screen sizes: right edge at the margin, at least 44 px high, clear of the top row, the ball size and the ball area.

**Announcement and buyer display.** `AnnouncementService` (#50) does not exist yet. All event messages go through one local function `announce(kind, moment, numbers)` in `EventService/init`, which #50 replaces. Until then it is a centre pop-up for everyone on the server (`PopupService.showAll`), keys from `Config.Ui.EventPopups`: `FreshSnowSoon` "Fresh Snow in 10 s!" (10 s before every regular Fresh Snow), `FreshSnowStarted` "Fresh Snow! Growth ×2", `FreshSnowGift` "Fresh Snow for everyone!" (extra start), `GoldenSnowStarted` "Golden Snow! Coins ×3". Pop-ups carry no free text (ADR 0008), so the buyer's name is shown by the HUD row from `FreshSnowBuyer`. Golden Snow has no announcement ahead (the concept names none).

**Effects (Spielraum).** While an event runs, `Snowfall` puts an Attachment in the Terrain above the camera with one ParticleEmitter per kind (white for Fresh Snow, gold for Golden Snow, `Config.Events.Snowfall`), spraying downwards in a 70° cone. No part (nothing to collide with or hit), no asset ids (the engine's default particle texture), client only. No sounds in this round: every sound would need an asset id, and none is uploaded or audited.

**Studio playtest support (Studio at `game.PlaceId == 0` only; live servers skip all of it).**
- Startup line, always printed: `[EventService] started freshSnow=900s/120s goldenSnow=3600s/60s nextFreshIn=900s nextGoldenIn=3600s studioSwitches=true`. In Studio every event prints `[EventService] <Kind> <started|extended|ended|announce> at=<t> endsAt=<t> nextAt=<t> [in=10s] [extra buyer=<name>]`.
- Switches on `ServerScriptService`, set from the server command bar:
  - `EventStartIn` (string, idle `""`): `"<Kind> <seconds>"`, e.g. `"FreshSnow 12"` or `"GoldenSnow 0"`. Moves the next regular start of that kind to now + seconds (0..3600); the cadence continues from there (next start one interval later). With more than 10 s the Fresh Snow announcement goes out first. Resets to `""`.
  - `EventEndNow` (string, idle `""`): `"FreshSnow"` or `"GoldenSnow"` ends that running event now. Resets to `""`.
  - `EventTimeScale` (number, default `1`, range `0.01..1`): multiplies every interval, duration and announce lead and re-plans every next start from now. `0.1` gives Fresh Snow every 90 s for 12 s (announced 1 s ahead) and Golden Snow every 360 s for 6 s. Running events keep their end. An invalid value prints the problem and is set back.
  - `EventExtraFreshSnowUserId` (number, idle `0`): calls `EventService.StartExtraFreshSnow` for the player with that UserId (the 9.3 path). Resets to `0`.
- Diagnostics on `ReplicatedStorage.ServerEvents`, written every step: `EventActive` (`"FreshSnow,GoldenSnow"`, `""` when none), `EventNext` (kind), `EventNextAt`, `EventNextIn` (seconds, 0.1), `EventGrowthMultiplier` (what growth uses now: 2 or 1), `EventSellBonusFlags` (`"GoldenSnow"` or `""`), `EventTimeScale`, `EventLastLine` (the last log line), `EventFreshSnowStarts`, `EventFreshSnowLastStartedAt`, `EventFreshSnowLastEndedAt`, `EventGoldenSnowStarts`, `EventGoldenSnowLastStartedAt`, `EventGoldenSnowLastEndedAt`, `EventAnnouncements` (count), `EventLastAnnouncement` (pop-up key).
- Per ball (BallService diagnostics, ADR 0002): `GrowthEventMultiplier` on the ball part, the event factor of the last counted growth sample.
- Client handles on `PlayerGui.EventHud`: `NextEvent`, `NextCaption`, `NextValue`, `NextInSeconds`, `ActiveEvents`, `ActiveText`, `Snowfall` (kinds with falling snow).
- How the criteria are reached: AC1 `EventTimeScale = 0.1`, then read `EventFreshSnowLastStartedAt` / `LastEndedAt` over two cycles (90 s apart, 12 s long); at full scale `EventStartIn = "FreshSnow 0"`, then with `BallSetSizeFraction` 0 and pushing, `MeasuredTimeToMax` is about 20 s instead of 40 s, `GrowthEventMultiplier` = 2, and `EventFreshSnowLastEndedAt - LastStartedAt` = 120. AC2 read the `EventHud` handles and the panel positions. AC3 `EventStartIn = "GoldenSnow 0"`, sell with the test scale (`SellScaleTestGeometry`, ADR 0012): `SellLastBonusFlags` = `GoldenSnow`, `SellLastBonus` = 3, and `SellLastCoins` = 3 × the same ball sold without the event (`BallSetSizeFraction` gives the same size).

## Reason

One server clock and a pure schedule keep every player on a server in the same event and make AC1 testable in milliseconds. Reading the effect at the moment of use through the two existing seams (`GrowthModifiers`, `activeBonusFlags`) changes neither the growth rules nor the sale formula.

## Rejected options

- **A remote that pushes event start/end to clients:** the countdown needs the next start anyway, and attributes with server-time stamps give it without a remote, a rate limit or a handler.
- **A shared global schedule (e.g. aligned to UTC quarter hours):** the concept says per server; it would also make every server's Fresh Snow coincide.
- **Stepping the growth multiplier into a ball attribute:** a second copy of the state that can lag the end time; the query is exact and cheap.
- **Building AnnouncementService now:** it is #50; one function in EventService keeps the seam.
- **A snowfall part with `CanCollide = false`:** the Simulator bans setting `CanCollide` (CollisionAssign spec); an Attachment needs no part at all.
- **Sounds from the Creator Store or new uploads:** need an audit / upload gate; left for an owner decision.

## Consequences

- World 1 starts one more server service (`EventService`) and one more client controller (`EventHudController`). Lobby and Arena are unchanged; they only see the new config keys.
- 9.3 calls `EventService.StartExtraFreshSnow(player)` from its receipt handler after a successful purchase; it needs no other change here.
- #50 replaces `announce` in `EventService/init`; the pop-up keys can then move.
- Further sale bonuses (9.x) add their flags in `activeBonusFlags` next to Golden Snow.
- No save data: events are per server and not stored (6.5 unaffected). A rejoin or a new server starts a fresh cadence.
- `BallService/init.luau` grows by three lines (about 490; splitting it is still a separate chore, ADR 0012).

Source: #46, PR #165.
