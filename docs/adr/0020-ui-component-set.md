# 0020: UI component set, image mapping and request helper

**Status:** Accepted with merge of PR #201. Points 8 and 9: Accepted with merge of PR #208. Point 10: Accepted with merge of PR #210. Point 11: Accepted with merge of PR #212.

Builds on [ADR 0008](0008-hud-and-windows.md) (plain Instances, layout, window stack), which stays valid. Source: #196, part of #195.

## Context

The screens so far share one small builder file. It has no waiting, disabled or selected state, no icons, no animation and Roblox's default fonts and scrollbars. Four screens are about to be reworked in parallel (HUD, shop, pets, zones), so they need one set of parts first. Images need an upload by a person (CLAUDE.md section 16), which must not block the code. A button that sends a request gives no sign that it is waiting and can be pressed again.

## Decision

**1. One component set in `src/client/Ui/Components/`, still without a framework.** One module per part, `init.luau` is the entry. Every look value comes from `Config.Ui` (colours, fonts, text sizes) and the new `Config.UiTheme` (radii, strokes, gradients, button faces, motion times, request times).

| Part | Use |
|---|---|
| `Button` | Text button with icon or with a price on its own line. States Normal, Selected, Waiting, Disabled (a tap shows the reason, or always with `reasonAlways`). A fifth state, Behind: [ADR 0028](0028-windows-popup-place-and-test-memory.md). |
| `Request`, `MessageLine` | A request to the server on a button, a line next to it, or a line alone (decision 4). |
| `IconButton` | Square icon button with tooltip and badge. Disabled needs a reason, shown on a tap. |
| `Tooltip` | Name and key on mouse hover and gamepad selection, never on touch. |
| `Badge`, `Toggle`, `Tabs`, `Card`, `CurrencyDisplay`, `ScrollArea`, `StatePanel` | Marker, switch, tab row, item cell with rarity and mark, balance with count-up, themed list, loading/empty/error. |
| `Popup` | The centre pop-up: panel, icon per kind, rarity banner. Screens use `PopupController` (decision 8). |
| `window`, `applyWindow`, `progressBar`, `panel`, `label`, `button`, `valuePanel`, `place`, `scaleText` | The builders from before, same signatures, new look. `button` leaves text and colours to its caller; new screens use `Button`. |

Rules the parts share:
- State is never colour alone: a selected button has a check mark, a selected tab a bar, a card mark its word.
- Every text translates unless the caller passes `autoLocalize` false, which it does for a text that carries a value. Labels, messages, and the reasons of `Button` and `IconButton` all work this way. No part sets `AutoLocalize` false on the parent of a text, because that stops the text too.
- What a part shows is decided in pure modules (`ButtonState`, `DisplayMath`, `ImageMap`, `PendingRequest`, `Placement`); the part only applies it.
- Waiting and disabled buttons stay selectable, so gamepad focus never jumps away from a button that was just pressed.
- A toggle never flips by itself and a currency never shows a guessed balance. They show what they are told.
- Nothing runs per frame. Motion is TweenService only, and connections sit on the object they belong to, so they end with it.

**A buy button has two lines: the word, and the price under it** (`spec.price`, `setPrice`). Both are their own labels: the word translates, the price never does. On the buttons phones really have (77 to 102 px wide) one line cannot hold both at 18 px. The coin stands next to the price where the widest price leaves room for it, else next to the word. This depends on the button's width and the layout scale, not on the price, so a list looks even. The price keeps 18 px up to 999.9Sx at 77 x 45 px. Larger numbers keep the last suffix (ADR 0007) and shrink. Waiting, messages and the Selected state cover both lines.

**2. Windows animate in one place.** `MenuController` runs `Components.Motion` round each window's `setOpen`: `setOpen(true)` and then the opening animation (0.18 s), or the closing animation (0.15 s) and then `setOpen(false)`. The stack itself changes at once, so `isOpen`, the keys and B do not wait. An opening window takes input from the first moment; a closing one takes none (`Interactable = false`). The animation uses a `UIScale` that is exactly 1 at rest, so ADR 0008's 44 px check stays exact. A window can carry a second title line (`window.setLine`, text or values with icons) without changing its content box. A window is a `SelectionGroup` that stops gamepad navigation at its edges.

**3. One image mapping, `Config.Images`.** `Icons[name] = { Id, Source, Glyph }`. Code uses names only. While `Id` is 0 the icon shows `Glyph`, so nothing is blank and no asset ID is invented. Sources are in `assets/ui/icons/` (SVG) and `assets/ui/icons/png/` (128 px, to upload). After the upload only `Id` changes. An unknown name is an error. Tests check that every entry has its files and every file an entry.

**4. One request helper.** `Components.Request` shows it, the pure `PendingRequest` holds the rules, and pets, eggs, upgrades and zones all use it. Idle, Waiting, then Idle on `confirm()`, or a message for 2 s on `reject(text?)` or after 5 s without an answer. `start(send)` sends nothing while waiting. The caller calls `confirm()` when the server's own state (an attribute) shows the change. A confirmation that comes after the timeout takes the "Try again." message away at once. It decides nothing and adds no remote. The client cannot rule out a second purchase: a press between the timeout and the late answer sends a second request, and only the server can refuse that one.

**5. Rarity has two colours.** `Color` is now the tone that is readable as text on every surface, `FillColor` the stronger original for glows and fills. Callers that use `Color` as text or frame became readable without a change. The find plate and disc (`FindMarker`), the find sparkles (`FindController`), the tint of the egg reveal (`EggLabel`; since #209 in `EggRevealParts`) and the placeholder pet body (`PetFollowController`) use `FillColor`.

**6. UI sections of a feature live in their own config.** `Config.PetUi` and `Config.UpgradeUi` come out of `Config.Ui`, like `Config.ZoneUi`. Shared texts stay in `Config.Ui.Text`, because pop-ups and prompts look them up by key.

**7. Components are tested headless on Lune's Roblox Instances** (`tests/client/Ui/RobloxHarness.luau`). Lune checks classes, properties and enums against its own copy of Roblox's reflection data, which is close but not identical. `TextMetrics` holds the advance widths of the three fonts, so tests can measure the narrow buttons and texts 40 % longer. `ScreenHarness` starts the real HUD and window controllers the same way.

**8. Pop-ups** (PR #208). `Components.Popup` draws every pop-up, `PopupController` decides what shows. `Config.PopupUi` holds the look. This replaces parts of two older ADRs:
  - ADR 0008 "Pop-ups": the fixed label and its layout. Pop-ups are still dropped without a HUD, but a message is not. The text keys, the `Popup` remote, 1.5 s and the queue of 3 stay.
  - ADR 0012 "Feedback (client)": the label is a `Components.Popup`, and the HUD now takes part, because Coins counts up at the landing. Start, target, times and the playtest handles stay.
- **Kinds.** Info, Success, Gain, Waiting (turning icon), Cooldown (clock), Warning and Failed each have an icon and colours. A failure has the orange of `Warning`, as in `MessageLine`, so pop-ups and windows speak one language. A text key without an entry in `Config.PopupUi.Keys` is Info. An Epic find has its rarity as its own line on the normal panel. Legendary and Secret get a solid banner for 2.5 s. Normal text is 22 px.
- **Size.** Each text has a box that depends only on the free space, and the panel follows the `TextBounds` in it. One line, two lines and longer translations need no case of their own. Stars and rarity name share their row in fixed parts, so both shrink alike.
- **Place.** `Layout.popup` takes whether a window is open. Beside a docked window the space ends before the window and the pop-up moves left. Round a centred window it goes above, or below where there is no room above. A rarity pop-up needs two lines: with less room than that above the ball it covers the top of the ball zone. (Replaced by [ADR 0028](0028-windows-popup-place-and-test-memory.md).)
- **Messages.** `message()` shows a text that stays until its owner replaces or closes it. There is one at a time. A timed pop-up shows in front of it for its time, then the message comes back. The handle of a replaced message does nothing. Without a HUD (Arena) a message gets its own ScreenGui, `PopupHud`.
- **Queue.** A banner is dropped from a full queue only when nothing else waits. A timed message goes first and is dropped last.
- **Hatching.** While the hatch reveal is in sight, `PopupController.mute` keeps the server's `PetHatched` away. Where the player can see no reveal (no station loaded, or too far away), the pop-up still shows.
- **Sale.** `SaleController.onFlight` tells the HUD which amount is under way, and `CurrencyDisplay.hold` keeps back exactly that amount until it lands (`HeldBalance`). A purchase or another gain shows at once. If the purchase already spent coins that are still in the air, the display shows the real balance. Each amount lands by itself, at the latest 0.1 s after it was due. A gain that has already counted up is never taken back.

**9. A list keeps a gap to its scrollbar.** `ScrollArea.contentWidth` gives the width for the rows: all of it while they fit, else up to the gap before the bar. The thumb has 3:1 contrast on every surface and runs on a thin rail, a line as long as the canvas.

**10. Simulator HUD** (PR #210). Replaces parts of ADR 0008 "HUD scaffold (#90)" for the Simulator. The button registry, the keys and the places of Coins, ball size and button column stay; the Lobby HUD is unchanged.
- **Ball size** is one panel (`BallPanel`): caption or MAX!, the size, and the bar under them with the zone maximum at its end. The size is no longer repeated in the bar. The zone name hangs from the panel on a plate. Paths: `BallSize.Value`, `BallSize.ZoneProgress`, `ZoneName.Value`. On touch screens size and goal end before the part that a docked window hides with its stroke and snow (`Layout.hud().ballCovered`).
- **Menu buttons** are square `IconButton`s, still `SimulatorHud.<Id>Button`. Name and key are in the tooltip. `KeyLabel` takes the key from `TutorialGlyphs.menuKey`, so a tooltip and a tutorial hint name the same key. The button of the open window is marked.
- **Badges** belong to `MenuController` (`setBadge`, `badge`). One goes when the player opens the window or uses the button. It is not saved. No feature sets one yet; `HudTestButtons` shows two samples.
- **Small screens.** Where one row of buttons fits above the joystick (phones up to 315 px high, e.g. 568 x 262 and 740 x 302), three stand in it and the next one beside Coins, so a pop-up gets the middle of the screen. Where the ball size cannot stay in the top row (narrow portrait windows), it takes the second one.
- **"+X"** stands right of Coins where the widest amount has 18 px (`Layout.hud().gain`), else there is none. With four buttons that leaves out the phones up to 315 px high. A sale shows none, because the flying amount was it. A purchase shows none either, also when it spends coins that are still in the air: only a higher balance from the server is a gain.
- **Load hint** is a `Components.Hint`: a panel with a warning sign in the orange of every failure. While a window covers its place it hides if that window shows an error itself (a visible `StatePanel` of kind Error). If not, it moves beside the window, and goes while a pop-up stands there.
- **Room for later.** `Layout.hud().reserved` names the places of the event rows (those of #46) and the Rebirth button. Tests keep them free. Nothing is drawn there.

**11. Lobby HUD** (PR #212). Replaces ADR 0008 "Lobby HUD" where the two differ. The attributes, the names `LobbyHud.Coins`, `SnowCoins` and `LoadHint`, and the places at the top stay. This replaces "the Lobby HUD is unchanged" in point 10.
- **Balances** are two `CurrencyDisplay`s with their own icon, count-up and "+X". The captions are gone, so the value has the whole height, as in the Simulator. Coins stands in the same place in both. No HUD here uses `valuePanel` any more. It stays for the event rows of #46 (PR #165) and can go once those use the new components.
- **Load hint** is the `Components.Hint` of point 10, at the top centre.
- **Room for Shop, Trade and Settings.** `Layout.lobbyHud().reserved.menuButtons` keeps it under the balances, placed like the Simulator's buttons. Nothing is drawn there until a feature works.
- **Short screens.** Where that row would reach the joystick (under 316 px high), Snow Coins stands beside Coins instead of under it. Coins then has no "+X", because Snow Coins stands in its place.
- **Places to keep free.** `Layout.lobbyHud().taken` lists both balances with their "+X". Pop-ups avoid them, and so does everything else that shows over the Lobby: the HUD keeps the top left, and the portal countdown gives way. The load hint and `reserved.menuButtons` are separate, because they are not always in use. ([ADR 0028](0028-windows-popup-place-and-test-memory.md): only pop-ups that come with a "+X" avoid its place.)
- **Pop-ups beside the middle.** The "+X" of Snow Coins ends close to the middle on small screens. Where the centred space gets narrower than `Config.Ui.Popup.CentredMinWidth`, `Layout.popup` uses the whole free width, and a long text moves a little aside instead of getting small. A short text stays in the middle. This holds for every HUD. (Replaced by [ADR 0028](0028-windows-popup-place-and-test-memory.md))
- **Two currencies in one pop-up** (the group chest) have an icon in front of each line. It is the icon with the name of `SecondColour`.
- **"+X" and balance go together.** When a balance turns to "–", `CurrencyDisplay` hides a running "+X". `LoadStatus.balance` gives no balance for NaN or infinity; `LoadStatus.balanceText` had no caller any more and is gone.

## Reason

Four parallel reworks on one tested set give one look and no duplicates. The states and the mapping sit in pure modules because those are the parts that go wrong quietly. Keeping the old builders means every existing screen gets the new look without being edited.

## Rejected options

- **A UI framework (React-lua, Fusion):** third-party code needs an audit and ADR 0008 decided against it. Nothing here needs it.
- **Uploading the icons first:** would block all UI work on a manual step.
- **Asset IDs in the code that shows them:** an upload would touch many files.
- **Animating in each screen's `setOpen`:** repeats the same code and the case "reopened while closing" in every window.
- **A window root as `CanvasGroup` with a fade:** renders the window to a texture, which blurs text and costs memory on phones.
- **`UIShadow` and the newer per-corner and stroke properties:** they are in the reflection data, but whether they are live for all clients is not verified.
- **"Buy 1.2K" as one text, or the price without a word:** the first cannot translate and gets under 18 px on phones, the second does not say what the button does.
- **A fixed pop-up size per kind:** cuts translations off or leaves empty panels.
- **A travel message as a pop-up with a very long time:** it would block every other pop-up, and nobody could take it back.
- **Pink for failures:** too close to the brand red, and windows show them in orange.
- **17 px pop-up text:** harder to read over the game than 22 px.
- **Ignoring `PetHatched` always:** a hatch without a visible reveal would show nothing.
- **The HUD waiting a fixed time after a sale:** repeats the flight times in a second place. The flight knows when it lands.
- **"1.8 m / 3.1 m" in the bar:** repeats the size that stands right above it, at caption size.
- **Four buttons in one row on 568 x 262:** leaves too little width for a pop-up at 14 px.
- **Hiding the load hint behind every window:** on a desktop the two do not meet, and the hint stays useful.

## Consequences

- New screens use the modules and take no look values of their own. A missing part is added to the set, not built in a screen.
- `setOpen(false)` now comes 0.15 s after `MenuController.close`. Code that needs to know whether a window is open asks `MenuController.isOpen`, not `root.Visible`.
- On a 568 x 262 screen sentences, find names and rarities have 14 px with four buttons. Under the floors stay the longest sentence beside an open window (12 px), and as values (floor 18) the chest amounts and, beside a window, a price (14 px).
- The server has no channel that says why it refused `UpgradeBuy`, `PetEquip` or `ZoneUnlock`. Until there is one, a refusal shows as the 5 s timeout. Adding one is a separate decision.
- The headless harness shows that the code runs and what it sets. How Roblox draws it, touch and gamepad behaviour still need Studio and a device.
