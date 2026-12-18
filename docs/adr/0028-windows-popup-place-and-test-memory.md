# 0028: Only the top window is drawn, where pop-ups stand, and what a headless UI test frees

**Status:** Accepted with merge of PR #258.

Replaces the place rules of [ADR 0020](0020-ui-component-set.md): point 8 "Place" and point 11 "Pop-ups beside the middle". Adds to the window stack of [ADR 0008](0008-hud-and-windows.md). The rest of both stays. Source: #196 and the [cross-lane review on #195](https://github.com/materiavis/snowballgame/issues/195#issuecomment-7804840030), part of #195.

## Context

- **Windows.** Several windows can be open at once, and on phones all stand in the same place. The stack only ordered their ids, so a second window opened behind the first (Pets has `DisplayOrder` 11, the others 10), and B closed one the player could not see. Question: what does the player see while two windows are open?
- **Pop-ups.** ADR 0020 chose a pop-up's place by the width that was left (`CentredMinWidth`). Width says little about how a text reads: a wide, flat space can draw it smaller than a narrow, high one. In the Lobby long messages stood up to 180 px beside the middle for a "+X" that was not there.
- **Tests.** `lune run tests` took four to five minutes and over 4 GB, half of the time CI allows, and stopped on one machine with "memory allocation failed".

## Decision

**1. Only the window on top of the stack is drawn.** Opening a second window hides the one below. When the top one closes, the one below comes back with its state and scroll position. `MenuController` does this once for every window.
  - A hidden window is still open: `isOpen` is true, its `setOpen(false)` does not run, and `onWindowsChanged` says that a window is open. Hints, egg card and pop-up place follow "any window open" as before.
  - X and B close the window the player sees. The key or HUD button of a hidden window brings it to the top; pressed again, it closes it. Controller selection goes to the visible window.
  - With a controller the D-pad moves the selection while a window is open (ADR 0008), so it raises nothing then. A hidden window comes back when B closes the one above it; touch and mouse also have its HUD button.
  - The HUD button of the visible window is lit (`Selected`). The button of a hidden window has the quieter state `Behind` of `ButtonState`: the thin ring in the same colour, without the thick one. It takes presses like a normal button.
  - A window may close while it is hidden, e.g. Unlock zone after the unlock. Nothing on the screen changes then, and the selection stays.
  - Two windows are never drawn at once. The one that leaves goes at once. A window that opens or is raised plays its open animation; one that is only uncovered is simply there again. The close animation plays for the last window.

**2. The place follows how the longest texts read.** `Layout.popup` goes through the free spaces from the best place to the worst: centred above the ball, centred under the side parts of the HUD, all the free width, and last over the top of the ball zone. It takes the first one where `Config.Ui.Popup.References` (the longest message, and the same 40 % longer) reach 14 px, else the one where they read best. A worse place must be worth `WorthMoving`. So the place belongs to the screen and not to the text, and pop-ups do not jump between two messages.

**3. A text is one line where that keeps 85 % of its size, else lines of even length** (`Layout.textLines`). The real, translated text is measured on an unseen label (`Style.ruler`).

**4. "+X" is avoided only by the pop-ups it shows together with** (kind Gain). Other pop-ups avoid only what is on the screen. One exception: the Lobby's countdown ring stands over the pop-ups on small, nearly square touch screens ([ADR 0027](0027-lobby-signs.md)). It was placed there for pop-ups that keep off both "+X" and the load hint, so while it runs there every pop-up keeps off them too (`CountdownPlace` reports `popupParts`, `PortalController` passes them to `PopupController.avoid`).

**5. In the Simulator the load hint is gone while a message stands** (`PopupController.onMessageChanged`). "Trying again…" and "Back to the Lobby…" contradict each other, and the message is the later news.

**6. A held-back text can come back.** `PopupController.unmute` ends a mute early and says whether a text waited. The hatch reveal uses it when it is interrupted, so every hatch still has one visible message ([ADR 0023](0023-egg-station-card-and-reveal.md), decision 5).

**7. Headless UI tests free what they build.** `RobloxHarness` keeps the trees and signals of a spec file and frees them after it (`TestKit.afterFile`). A sweep that builds a setup per screen calls `RobloxHarness.release()` between two screens. `layout()` goes from the top down and stops when nothing changes, and each module is compiled once per run. The result: 79 s and 0.5 GB (246 s and 4.3 GB before, same machine) with every screen size still on the real windows.

## Reason

A player can only use the window they see, so keys, selection and drawing must mean the same one. The stack of ADR 0008 already knows which one that is.

A player reads the text, so its size is what the place has to serve. One rule for all HUDs replaces three special cases.

The harness computed every rectangle from the root again and held every Instance until the end. With that fixed, the size sweeps did not have to shrink.

## Rejected

- **One window at a time** (opening one closes the other): the player loses the place in the first window.
- **Raising `DisplayOrder`:** both windows stay visible where their sizes differ, with two title bars, and every new window has to care about its order.
- **Another value for `CentredMinWidth`:** every value that helps one screen hurts another.
- **The place per text:** a pop-up would jump when a new message replaces an old one.
- **Smaller pop-up text everywhere:** harder to read over the game.
- **Fewer screen sizes in the tests, or real windows only at edge sizes:** loses proof, and was not needed for the time.
- **Several lune processes side by side:** faster, but the memory peaks add up.

## Consequences

- On 568 x 262 beside a window a 40 % longer message still falls to 10 px, and upright phones beside a window to 9 to 12 px. English stays readable there.
- Screens under about 360 px height still lose a few pixels of the ball zone to a pop-up.
- A "+X" can come up under a message that already stands in the Lobby, because only a Gain pop-up keeps off it.
- `MenuController.luau` is a little over 400 lines: stack, keys, badges and now the drawing of the top window share one state, and splitting them would spread that over two modules.
- `Layout.luau` is longer than 400 lines, because pure modules cannot load each other in the tests.
- A new long message must fit `References`. If it is longer than "Load failed. Back to the Lobby…", change them.
