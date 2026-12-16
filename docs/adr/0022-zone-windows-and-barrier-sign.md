# 0022: Zone windows and barrier sign

**Status:** Accepted with merge of PR #214.

## Context

Issue #198 (theme pass). ADR 0014 describes the first version of the teleport window, the unlock window and the barrier label: text buttons that close at once and a text without a background. The new look needs rules for waiting, refusals and late answers, which the UI standard asks for, and it changes names that playtests use. This ADR replaces ADR 0014 only for the items listed here; the server side, the remotes, walking in and the prompts stay as they are.

Concept: 7.6 (barriers, zone teleport), 8 (look).

## Decision

**One message per event.** The server already sends a pop-up for a refused teleport, a teleport that comes too early, too few coins and an unlocked zone. That pop-up is the only message. The window ends its wait when it arrives (`Request.reject()`, ADR 0020 point 4) without showing a text of its own, and speaks itself only when no answer comes within 5 s. `ZoneRequests.onPopup` is a second, read-only listener on the `Popup` remote.

**What counts as done.**

| Window | Confirmed by | Not enough |
|---|---|---|
| Teleport | the attribute `Placements` of the own ball (ADR 0002) goes up: the server has put character and ball down | `BallZone`: it changes before the move, which can still fail |
| Unlock | the zone appears in `ZonesUnlocked` (ADR 0014) | `Coins` going down |

Both windows stay open until then, and close by themselves. A confirmation after the timeout still counts: it takes the timeout text away and closes the window. The server may need up to 5 s to stream a far zone before it moves the player, as long as the window waits, so "No answer" can show just before the move. A press in that moment is a second teleport to the server.

**Teleport window.** One row per unlocked zone, built once; a change of state never moves a row or the scroll position. The list scrolls to the player's zone only when the window opens. A list that scrolls always ends inside a row, so it is visible that there is more (`ZoneLayout.teleport`). All rows are greyed while the server's wait after a teleport runs; a press then repeats the pop-up with the seconds left.

**Unlock window.** Zone, name and price are separate labels, so words translate and values do not. "Yes" is greyed with a warning sign when the coins drop while the window is open; a press repeats the pop-up with the missing amount. On low phone screens the number badge and the zone's name go, so that question, price and both buttons stay whole.

**Barrier sign.** The BillboardGui keeps its name, parent, offset and centre (#186 may change them). It is sized in studs, scales with the world from 25 studs on and stops shrinking once a stud is 7.8 pixels on the screen (33 studs away on a 360 px high phone, 99 studs at 1080 px), so its text stays readable and is not larger than needed on a large screen, and is drawn on top (`AlwaysOnTop`), because its middle is level with the top of the barrier.

**Playtest handles.**

| Where | Handle |
|---|---|
| `PlayerGui.ZoneHud.ZoneTeleportWindow.Content` | `Rows.Zone<N>` (attributes `Zone`, `State`), with `ZoneName`, `Here`, `MessageLine`, `Pin`; `ListState` (attribute `Kind`: Loading, Empty, Error) |
| `PlayerGui.ZoneHud.ZoneUnlockWindow` | attribute `Zone`; `Content.Question`, `ZoneName`, `Price.Value`, `MessageLine`, `No`, `Yes` (attribute `State`) |
| `BarrierLabel` | attribute `State` (Locked, Affordable, ComingSoon), with `Zone`, `Price`, `Soon`; the old child `Text` is gone |

## Reason

Two messages for one refusal read like two errors, and a window that closes before the server answers looks like success. Both signals exist already, so the server needs no change.

## Rejected options

- **An answer remote per request.** A cleaner signal, but a server change for something two attributes already say.
- **Closing on the press, as before.** Shows success before the server confirms it.
- **Refusal text in the window as well as the pop-up.** Says the same thing twice.
- **Moving the sign up so the barrier does not cover it.** Its position belongs to #186.

## Consequences

- A new server pop-up that refuses one of these two requests has to be added to `answered` in its window, else the window waits for the 5 s timeout.
- Another placement of the ball while a teleport request runs, such as a respawn, also closes the window. That is rare and harmless. Without a ball of one's own at the moment of the press, the window cannot see the arrival and says "No answer" after 5 s.
- `AlwaysOnTop` signs also show through trees and buildings, up to 200 studs. Whether that disturbs is a question for the END PLAYTEST.
