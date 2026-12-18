# 0027: Lobby signs: portal boards, portal countdown and news board

**Status:** Accepted with merge of PR #256.

Replaces the display part of [ADR 0015](0015-lobby-portals.md). Server behaviour, attributes, tags and Studio switches of 0015 stay. Builds on [ADR 0020](0020-ui-component-set.md). Source: #198, part of #195.

## Context

The portals, the countdown and the news board showed plain text labels. On low phones the Lobby HUD puts Snow Coins beside Coins, which leaves no room above the player for the countdown. Playtests read these displays by name, so a new build changes handles that others use.

## Decision

**1. Portal board.** One BillboardGui per portal, sized in studs. It scales with the world until a stud is 7.8 px on the screen (`StudPixels`, the rule of the barrier sign), so its text has at least 14 px from any distance on any screen. The width is fixed and the lower edge stays in place, so the board never grows into the portal. States, never by colour alone:

| State | When | Shows |
|---|---|---|
| Open | `PlayerCountAt` above 0 | Mode, player icon, count, "playing" |
| Loading | `PlayerCountAt` is 0 | The same with "–". The server writes 0 and 0 when it binds, which is not a count. |
| Locked | The player's data is not loaded | Grey band, lock before the mode, count |
| Closed | `PortalClosed` | Grey band, lock, "Coming soon", no count |

**2. No board covers another** (`BoardSight`). Boards keep a readable size while far portals move together on the screen, so they would lie over each other.
- The first board by the rule below shows up to `MaxDistance`, so one board can be found from far away also after a failed load. Any other locked or closed board shows up to 1.8 times the distance from which boards keep their size. Two boards 28 studs apart would touch at 1.82 times, seen from in front.
- Seen from the side, boards meet at any distance. So the client also compares their places on the screen and hides a board that would touch a shown one. Open goes before locked, locked before closed, and between equals the nearer board wins. This needs no change when several portals are open: one of two boards that meet hides, and one open board always shows.
- The check runs at most every 0.1 s and only while the camera moves, and when a board changes. Some air round the boards covers most of the time between two checks: when the player walks and turns fast, two boards can still overlap for up to 0.1 s, until the next check. A board more than 10 % out of its reach is switched off, so that one that comes nearer is judged before it shows.
- Each pair is judged as if the camera looked at the middle between the two, where boards are closest together on the screen. So turning the camera on the spot never switches a board.

**3. Countdown ring.** Two clipped halves, each with a hard-edged gradient on its stroke that one linear tween turns. A countdown costs two tweens and three text changes, and nothing runs per frame. It starts only when `PortalCountdownEnds` lies ahead, because the state attribute arrives before the new end. The last second stays until the server changes the state.

**4. Place of the ring.** `CountdownPlace.find` takes it from `Layout.lobbyHud` (`taken`, `reserved.menuButtons`), `Layout.zones` and `Layout.popup`, without fixed positions. A countdown of 3 s must be easy to notice, so the first place with room for three quarters of the designed size (`MinSize`) wins:
1. Centred above the ball zone. Pop-ups then keep off it through `PopupController.avoid`.
2. Right of the ball zone and below the pop-ups: low phones, and small ones where the "+X" leaves too little room above.
3. At the top, right of the "+X" and over the pop-ups: small, nearly square screens.

The ring does not keep clear of the load hint, because the two never show together: every load status but `Loaded` locks the portals, and the ring also hides by itself when the status is not `Loaded`.

**5. Status line.** Closed, Locked and Travelling use `PopupController.message`, not a label of their own. Locked shows `Config.Ui.Text.StillLoading`, and nothing after a failed load, because the load hint already says that.

**6. News board.** A SurfaceGui with a canvas 288 px high on every board size, so lines are never cut. It has a timer only while a date lies ahead, set to the next whole second. The countdown starts at a fixed place, because the digits of the font differ in width.

**7. Playtest handles.** ADR 0015 did not name the display objects. Some names changed:
- `PortalBoard` (BillboardGui, attribute `State`: Open, Loading, Locked, Closed) with `Board.Title`, `Board.Count`, `Board.Playing`, `Board.Status`. Before: `Title`, `Status`, `Players`.
- `PlayerGui.PortalCountdown.Ring` with `Seconds`.
- The status line is `PlayerGui.LobbyHud.Popup`. Before: `PortalCountdown.Status`.
- `NewsBoardGui.Board` (attribute `State`: Loading, Soon, Countdown) with `LatestUpdate` and `NextUpdate`. Before: `LastUpdate`, `NextUpdate`.

- The texts of the News step in ADR 0015 ("Next update in 00:01:30", "Next update: coming soon") are replaced: the board shows the caption "Next update" and under it "00:01:30", then "Coming soon".

## Reason

The open portal is the one a new player has to find, so its name must be readable from everywhere and win over a portal that does not open. Places come from the HUD's own layout, so a later change of the HUD moves the ring with it and cannot put one over the other. One pop-up for all messages means one place and one look. Work only on events and tweens keeps the Lobby cheap on phones.

## Rejected

- **Board width that follows its text:** it changes when the count changes and lets neighbours overlap at some counts.
- **Only a shorter `MaxDistance` for closed boards:** it does not help from the side or with several open portals.
- **Smaller boards far away:** the text would fall under 14 px on phones.
- **A frame that turns for the ring:** a turned object is not clipped by its parent.
- **Moving Snow Coins on low phones:** the HUD keeps the top left.
- **An own status label:** it would need its own place next to the pop-ups.

## Consequences

- On phones the closed board goes at about 60 studs, on 1080p at about 180. On a viewport 320 px high it goes at 53 studs, so from the spawn of the test layout (about 59 studs) only the open board shows.
- The news board is readable from about 16 studs on a phone, not from the spawn.
- There is one message at a time. Another owner of `message()` replaces the status line.
