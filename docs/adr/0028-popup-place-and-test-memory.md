# 0028: Where pop-ups stand, and what a headless UI test frees

**Status:** Accepted with merge of the last polish PR of #196.

Replaces the place rules of [ADR 0020](0020-ui-component-set.md): point 8 "Place" and point 11 "Pop-ups beside the middle". The rest of ADR 0020 stays. Source: #196, part of #195.

## Context

- **Pop-ups.** ADR 0020 chose a pop-up's place by the width that was left (`CentredMinWidth`). Width says little about how a text reads: a wide, flat space can draw it smaller than a narrow, high one. In the Lobby long messages stood up to 180 px beside the middle for a "+X" that was not there.
- **Tests.** `lune run tests` took 308 s and 4.7 GB, half of the time CI allows, and stopped on one machine with "memory allocation failed".

## Decision

**1. The place follows how the longest texts read.** `Layout.popup` goes through the free spaces from the best place to the worst: centred above the ball, centred under the side parts of the HUD, all the free width, and last over the top of the ball zone. It takes the first one where `Config.Ui.Popup.References` (the longest message, and the same 40 % longer) reach 14 px, else the one where they read best. A worse place must be worth `WorthMoving`. So the place belongs to the screen and not to the text, and pop-ups do not jump between two messages.

**2. A text is one line where that keeps 85 % of its size, else lines of even length** (`Layout.textLines`). The real, translated text is measured on an unseen label (`Style.ruler`).

**3. "+X" is avoided only by the pop-ups it shows together with** (kind Gain). Other pop-ups avoid only what is on the screen.

**4. In the Simulator the load hint is gone while a message stands** (`PopupController.onMessageChanged`). "Trying again…" and "Back to the Lobby…" contradict each other, and the message is the later news.

**5. A held-back text can come back.** `PopupController.unmute` ends a mute early and says whether a text waited. The hatch reveal uses it when it is interrupted, so every hatch still has one visible message ([ADR 0023](0023-egg-station-card-and-reveal.md), decision 5).

**6. Headless UI tests free what they build.** `RobloxHarness` keeps the trees and signals of a spec file and frees them after it (`TestKit.afterFile`). A sweep that builds a setup per screen calls `RobloxHarness.release()` between two screens. `layout()` goes from the top down and stops when nothing changes, and each module is compiled once per run. The result: 98 s and 0.5 GB with every screen size still on the real windows.

## Reason

A player reads the text, so its size is what the place has to serve. One rule for all HUDs replaces three special cases.

The harness computed every rectangle from the root again and held every Instance until the end. With that fixed, the size sweeps did not have to shrink.

## Rejected

- **Another value for `CentredMinWidth`:** every value that helps one screen hurts another.
- **The place per text:** a pop-up would jump when a new message replaces an old one.
- **Smaller pop-up text everywhere:** harder to read over the game.
- **Fewer screen sizes in the tests, or real windows only at edge sizes:** loses proof, and was not needed for the time.
- **Several lune processes side by side:** faster, but the memory peaks add up.

## Consequences

- On 568 x 262 beside a window a 40 % longer message still falls to 10 px, and upright phones beside a window to 9 to 12 px. English stays readable there.
- Screens under about 360 px height still lose a few pixels of the ball zone to a pop-up.
- `Layout.luau` is longer than 400 lines, because pure modules cannot load each other in the tests.
- A new long message must fit `References`. If it is longer than "Load failed. Back to the Lobby…", change them.
