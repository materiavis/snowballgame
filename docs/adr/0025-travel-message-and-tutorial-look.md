# 0025: Travel message in the shared pop-up, and the look of the onboarding hints

**Status:** Accepted with merge of PR #257.

Replaces the client part of [ADR 0011](0011-travel-service.md) ("Client") and the look in [ADR 0017](0017-onboarding.md) ("Look"). Builds on the component set and the pop-ups of [ADR 0020](0020-ui-component-set.md). When a hint shows, its steps, its saving and everything on the server stay as they are.

## Context

The travel message was a plain label of its own and could stand on top of another message. The hints were shapes without the theme. On phones the arrow and the key beside the Upgrades button lay over the button next to it.

## Decision

**1. A travel speaks through `PopupController.message`.** There is one message at a time in the whole game, so two can never overlap. `Config.Travel.MessageLooks` gives each message key its kind and says whether it stays. "Trying again" stays until the next message. A failure shows for `MessageSeconds`. While the profile is handed over (`DataLoadStatus` "Teleported") the client shows "Teleporting…", except at a Lobby portal, which has its own message.

**2. The client ends a standing message itself.** It ends when `DataLoadStatus` is "Loaded" again and no notice follows within `MessageGraceSeconds`, at the latest after `MessageMaxSeconds`. In Studio it also ends with `TravelState` "Done", because there both statuses change in one step. The server already writes that attribute on every server, so this needs no new remote.

**3. `TutorialPlace` is the one place for hint positions.** It is pure and takes the places from `Layout.hud`. The key or D-pad sits on the top left corner of the ringed button, a hand taps it on touch, and the arrow shows only where nothing stands beside the button. While the hint shows, `PopupController.avoid` keeps pop-ups away.

**4. Guide yellow with a dark edge, from the theme.** `Config.Tutorial.Display` names theme colours instead of holding its own. Two nested shapes make the edge, because it must also go round the turned arms of the arrow.

**5. The hints on the screen make room for a window** and come back when it closes. They are drawn above the windows.

**6. Nothing polls.** The window state comes from `MenuController.onWindowsChanged`. The trails follow the player with a timer that runs only while there is a trail.

## Consequences

- `PlayerGui.TravelMessage` is gone. A playtest reads the pop-up in the HUD (`<Hud>.Popup`, or `PlayerGui.PopupHud` in a Place without a HUD). The attributes of ADR 0011 and all handles of ADR 0017 stay.
- `Messages.ResumeFailed` is also the text of the kick dialog, so its new wording shows there too.
- The messages are English now (`Config.Travel.Messages`). This replaces the German texts in the test table of ADR 0011.

## Rejected

- A travel label of its own in the new look: it needs its own rules for place and order, and two messages can overlap.
- A fixed time for "Trying again": attempts take from two seconds to more than half a minute.
- A smaller arrow between two buttons on phones: there are 4 px.

Source: #198, PR #257.
