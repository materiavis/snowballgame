# 0024: Lobby signs: portal boards, portal countdown and news board

**Status:** Accepted with merge of PR #256.

Replaces the display part of [ADR 0015](0015-lobby-portals.md). Server behaviour, attributes, tags and Studio switches of 0015 stay. Builds on [ADR 0020](0020-ui-component-set.md). Source: #198, part of #195.

## Context

The portals, the countdown and the news board showed plain text labels. On low phones the Lobby HUD puts Snow Coins beside Coins, which leaves no room above the player for the countdown. Playtests read these displays by name, so a new build changes handles that others use.

## Decision

**1. Portal board.** One BillboardGui per portal, sized in studs, with distance limits 25 and 33: between them it scales with the world, beyond them it keeps its size on the screen. Text is at least 14 px on a viewport 360 px high from any distance. The width is fixed and the lower edge stays in place, so the board never grows into the portal. States, never by colour alone:

| State | When | Shows |
|---|---|---|
| Open | `PlayerCountAt` above 0 | Mode, player icon, count, "playing" |
| Loading | `PlayerCountAt` is 0 | The same with "–". The server writes 0 and 0 when it binds, which is not a count. |
| Locked | The player's data is not loaded | Grey band, lock before the mode, count |
| Closed | `PortalClosed` | Grey band, lock, "Coming soon", no count |

**2. Countdown ring.** Two clipped halves, each with a hard-edged gradient on its stroke that one linear tween turns. A countdown costs two tweens and three text changes, and nothing runs per frame. It starts only when `PortalCountdownEnds` lies ahead, because the state attribute arrives before the new end. The last second stays until the server changes the state.

**3. Place of the ring.** `CountdownPlace.find` takes it from `Layout.lobbyHud` (`taken`, `reserved.menuButtons`), `Layout.zones` and `Layout.popup`, without fixed positions. A countdown of 3 s must be easy to notice, so the first place with room for three quarters of the designed size (`MinSize`) wins:
1. Centred above the ball zone. Pop-ups then keep off it through `PopupController.avoid`.
2. Right of the ball zone and below the pop-ups: low phones, and small ones where the "+X" leaves too little room above.
3. At the top, right of the "+X" and over the pop-ups: small, nearly square screens.

The ring does not keep clear of the load hint, because the two never show together: every load status but `Loaded` locks the portals, and the ring also hides by itself when the status is not `Loaded`.

**4. Status line.** Closed, Locked and Travelling use `PopupController.message`, not a label of their own. Locked shows `Config.Ui.Text.StillLoading`, and nothing after a failed load, because the load hint already says that.

**5. News board.** A SurfaceGui with a canvas 288 px high on every board size, so lines are never cut. It has a timer only while a date lies ahead, set to the next whole second.

**6. Playtest handles.** ADR 0015 did not name the display objects. Some names changed:
- `PortalBoard` (BillboardGui, attribute `State`: Open, Loading, Locked, Closed) with `Board.Title`, `Board.Count`, `Board.Playing`, `Board.Status`. Before: `Title`, `Status`, `Players`.
- `PlayerGui.PortalCountdown.Ring` with `Seconds`.
- The status line is `PlayerGui.LobbyHud.Popup`. Before: `PortalCountdown.Status`.
- `NewsBoardGui.Board` (attribute `State`: Loading, Soon, Countdown) with `LatestUpdate` and `NextUpdate`. Before: `LastUpdate`, `NextUpdate`.

## Rejected

- **Board width that follows its text:** it changes when the count changes and lets neighbours overlap at some counts.
- **A frame that turns for the ring:** a turned object is not clipped by its parent.
- **Moving Snow Coins on low phones:** the HUD keeps the top left.
- **An own status label:** it would need its own place next to the pop-ups.

## Consequences

- On a viewport 320 px high, board text is 12 px. Larger boards would overlap each other from the spawn.
- Seen from more than about 60 studs the two boards touch, because they keep their size on the screen.
- The news board is readable from about 16 studs on a phone, not from the spawn.
- There is one message at a time. Another owner of `message()` replaces the status line.
