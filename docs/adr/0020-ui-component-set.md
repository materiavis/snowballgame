# 0020: UI component set, image mapping and request helper

**Status:** Accepted with merge of PR #201.

Builds on [ADR 0008](0008-hud-and-windows.md) (plain Instances, layout, window stack), which stays valid. Source: #196, part of #195.

## Context

The screens so far share one small builder file. It has no waiting, disabled or selected state, no icons, no animation and Roblox's default fonts and scrollbars. Four screens are about to be reworked in parallel (HUD, shop, pets, zones), so they need one set of parts first. Images need an upload by a person (CLAUDE.md section 16), which must not block the code. A button that sends a request gives no sign that it is waiting and can be pressed again.

## Decision

**1. One component set in `src/client/Ui/Components/`, still without a framework.** One module per part, `init.luau` is the entry. Every look value comes from `Config.Ui` (colours, fonts, text sizes) and the new `Config.UiTheme` (radii, strokes, gradients, button faces, motion times, request times).

| Part | Use |
|---|---|
| `Button` | Text button with icon. States Normal, Selected, Waiting, Disabled (a tap shows the reason, or always with `reasonAlways`). |
| `Request`, `MessageLine` | A request to the server on a button, a line next to it, or a line alone (decision 4). |
| `IconButton` | Square icon button with tooltip and badge. Disabled needs a reason, shown on a tap. |
| `Tooltip` | Name and key on mouse hover and gamepad selection, never on touch. |
| `Badge`, `Toggle`, `Tabs`, `Card`, `CurrencyDisplay`, `ScrollArea`, `StatePanel` | Marker, switch, tab row, item cell with rarity and mark, balance with count-up, themed list, loading/empty/error. |
| `window`, `applyWindow`, `progressBar`, `panel`, `label`, `button`, `valuePanel`, `popup`, `place`, `scaleText` | The builders from before, same signatures, new look. `button` leaves text and colours to its caller; new screens use `Button`. |

Rules the parts share:
- State is never colour alone: a selected button has a check mark, a selected tab a bar, a card mark its word.
- What a part shows is decided in pure modules (`ButtonState`, `DisplayMath`, `ImageMap`, `PendingRequest`); the part only applies it.
- Waiting and disabled buttons stay selectable, so gamepad focus never jumps away from a button that was just pressed.
- A toggle never flips by itself and a currency never shows a guessed balance. They show what they are told.
- Nothing runs per frame. Motion is TweenService only, and connections sit on the object they belong to, so they end with it.

**2. Windows animate in one place.** `MenuController` runs `Components.Motion` round each window's `setOpen`: `setOpen(true)` and then the opening animation (0.18 s), or the closing animation (0.15 s) and then `setOpen(false)`. The stack itself changes at once, so `isOpen`, the keys and B do not wait. An opening window takes input from the first moment; a closing one takes none (`Interactable = false`). The animation uses a `UIScale` that is exactly 1 at rest, so ADR 0008's 44 px check stays exact. A window can carry a second title line (`window.setLine`, text or values with icons) without changing its content box. A window is a `SelectionGroup` that stops gamepad navigation at its edges.

**3. One image mapping, `Config.Images`.** `Icons[name] = { Id, Source, Glyph }`. Code uses names only. While `Id` is 0 the icon shows `Glyph`, so nothing is blank and no asset ID is invented. Sources are in `assets/ui/icons/` (SVG) and `assets/ui/icons/png/` (128 px, to upload). After the upload only `Id` changes. An unknown name is an error. Tests check that every entry has its files and every file an entry.

**4. One request helper.** `Components.Request` shows it, the pure `PendingRequest` holds the rules, and pets, eggs, upgrades and zones all use it. Idle, Waiting, then Idle on `confirm()`, or a message for 2 s on `reject(text?)` or after 5 s without an answer. `start(send)` sends nothing while waiting. The caller calls `confirm()` when the server's own state (an attribute) shows the change. It decides nothing and adds no remote.

**5. Rarity has two colours.** `Color` is now the tone that is readable as text on every surface, `FillColor` the stronger original for glows and fills. Callers that use `Color` as text or frame became readable without a change. Four places use it as a fill (the find disc and the find sparkles in `FindController`, the placeholder pet body in `PetFollowController`, the tint of the egg reveal in `EggLabel`) and are paler until they move to `FillColor`.

**6. UI sections of a feature live in their own config.** `Config.PetUi` and `Config.UpgradeUi` come out of `Config.Ui`, like `Config.ZoneUi`. Shared texts stay in `Config.Ui.Text`, because pop-ups and prompts look them up by key.

**7. Components are tested headless on Lune's Roblox Instances** (`tests/client/Ui/RobloxHarness.luau`). Lune checks classes, properties and enums against its own copy of Roblox's reflection data, which is close but not identical. `ScreenHarness` starts the real HUD and window controllers the same way.

## Reason

Four parallel reworks on one tested set give one look and no duplicates. The states and the mapping sit in pure modules because those are the parts that go wrong quietly. Keeping the old builders means every existing screen gets the new look without being edited.

## Rejected options

- **A UI framework (React-lua, Fusion):** third-party code needs an audit and ADR 0008 decided against it. Nothing here needs it.
- **Uploading the icons first:** would block all UI work on a manual step.
- **Asset IDs in the code that shows them:** an upload would touch many files.
- **Animating in each screen's `setOpen`:** repeats the same code and the case "reopened while closing" in every window.
- **A window root as `CanvasGroup` with a fade:** renders the window to a texture, which blurs text and costs memory on phones.
- **`UIShadow` and the newer per-corner and stroke properties:** they are in the reflection data, but whether they are live for all clients is not verified.

## Consequences

- New screens use the modules and take no look values of their own. A missing part is added to the set, not built in a screen.
- `setOpen(false)` now comes 0.15 s after `MenuController.close`. Code that needs to know whether a window is open asks `MenuController.isOpen`, not `root.Visible`.
- The server has no channel that says why it refused `UpgradeBuy`, `PetEquip` or `ZoneUnlock`. Until there is one, a refusal shows as the 5 s timeout. Adding one is a separate decision.
- The headless harness shows that the code runs and what it sets. How Roblox draws it, touch and gamepad behaviour still need Studio and a device.
