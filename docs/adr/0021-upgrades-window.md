# 0021: Upgrades window: cards, waiting and layout

**Status:** Accepted with merge of PR #206.

## Context

Issue #198 rebuilds the Upgrades window with the component set of [ADR 0020](0020-ui-component-set.md). The question: how does the window show an upgrade, how does it wait for the server, and how do its texts keep their size floors on every phone?

This ADR replaces two paragraphs of [ADR 0010](0010-upgrades.md): "Menu (client)" and "Playtest handles in the window". Everything else there still applies: the server's purchase, the remote, the attributes, the upgrade stand, and the missing amount with its rounding.

## Decision

**Modules** in `src/places/simulator/client/SimulatorHudController/`: `UpgradesView` (pure: texts and layout), `UpgradeRow` (the Instances of one card) and `UpgradesPanel` (attributes and requests). Names, units, decimals, pictures and sizes are in `Config.UpgradeUi`, shared texts in `Config.Ui.Text`.

**Cards.** One card per upgrade in `Config.Upgrades.Order`: picture, name, `level/100`, effect now `→` after the next level with its unit, and a buy button that carries the coin and the next price (`NumberFormat.price`).

| State | The card shows |
|---|---|
| Can buy | the red button |
| Too few coins | the greyed button with "Buy" and the price. A tap sends nothing and shows "Need X more" for `MissingMessageSeconds` (2 s) in place of the effect |
| Locked | a lock and "Coming soon", a faded picture, the level and the current effect |
| Level 100 | a check mark and "MAX", only the final effect |
| Not loaded, or no valid level | "–" for every value. A tap says that the progress is still loading |
| Load failed | the error text instead of the list |

The affordability is a display hint from the `Coins` attribute; the server decides.

**Waiting.** A press goes through `Components.Request`. The button waits until this row's `Upgrade<Id>Level` is higher than at the press; if the level is lowered meanwhile, it counts from there. The balance confirms nothing, because the coins change before the level. Without an answer the timeout message shows after 5 s and the button works again; a late answer takes the message away. If the row costs more than the balance by then, or while the message shows, the message is the missing amount instead.

**Layout by what the texts need.** `UpgradesView.layout` picks the mode and the width of the button from the widest texts, given in text sizes in the config (`EffectEms`, `MessageEms`, `LevelUnitEms`, `NameEms`), not from a screen width:

- *Wide:* effect and unit on one line.
- *Compact:* the unit under the effect. The lines stand closer than the label boxes are high (`LinePitch`), so the cards are lower.
- *Narrow:* the picture before the name, the level before the unit, or above it where one line has no room (`stacked`). The button gives way to the texts down to `NarrowBuyLeast`.

From 640 px screen width every English text keeps its floor: names, effects and messages 14 px, level and unit 12 px, price 18 px. The button is at least 44 px. The coin stands beside the price where `Placement.priced` has room for it, else beside "Buy".

Correction (#196): beside "MAX" at level 100 the unit fell to 9 to 11 px on some narrow cards. Since the polish PR of #196 the sentence above holds there too, checked from 302 px height.

**A list that scrolls always ends inside a card** (`Peek`, `UpgradesView.stretch`), so it never looks finished. The cards are built once, so the list keeps its place in every state. A card without a button can itself be selected with a gamepad.

**Playtest handles.** Each card is a Frame named after the upgrade id under `UpgradesWindow.Content.Rows`, with children `Name`, `Level`, `Effect` (now), `EffectNext`, `Unit`, `Buy` (with `Label` and `Price`), `Max`, `ComingSoon` and `MessageLine`. The card has the attribute `State`: `Buy`, `TooFewCoins`, `Max`, `Locked` or `Unavailable`. The `Buy` button has the component's `State`: `Normal`, `Waiting` or `Disabled`. `MessageLine.Visible` and `MessageLine.Message.Text` show the message, and `Effect.Visible` is false meanwhile. `Content.LoadState` is the error state.

## Reason

A fixed width limit let texts fall under 14 px on common phones between 700 and 800 px; the needs of the texts do not depend on the device. Only the level attribute proves that a purchase went through.

## Rejected options

- **Confirm by the balance:** another purchase or a sale changes it too.
- **Width limits for each mode:** every new text or scale needs a new limit, and gaps between tested sizes stay unseen.
- **Smaller text on small phones:** under the size floor.
- **An arrow or a fade at the end of the list:** one more element, while a cut card says the same.

## Consequences

- A longer name, unit or effect needs new values in `Config.UpgradeUi`. `UpgradesView.spec` measures every text on touch screens from 640 x 302 to 1366 x 800 and fails if one gets too small.
- Below 640 px screen width small texts can still fall under their floor. Follow-up of #195.
- The server sends no reason for a refusal, so a refused purchase ends in the timeout message or the missing amount.
- `UpgradeRow` moves the icon and the sentence inside `MessageLine`. That needs an option in the component.
