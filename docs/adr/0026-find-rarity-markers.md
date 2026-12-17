# ADR 0026: Rarity markers of finds in the world and in the ball

**Status:** Accepted with merge of PR #213.

Replaces the paragraph "Rarity marker (8.5)" of ADR 0016, its description of the placeholder disc, and what it says about the size and look of the marker in the ball. Models, templates, culling, following the ball, config values and playtest handles of ADR 0016 (#232) stay.

## Context

#232 draws finds as kit models with a plate over them, sized in studs. The stars shrink with distance, and the crown is an emoji. The concept (7.7) says the rarity is always shown with colour and stars, so this holds in the ball too. Source: #197, PR #213, part of #195.

## Decision

1. **In the world every find has a plate with a fixed pixel size**, scaled like the rest of the UI: dark edge, a line in the rarity colour, stars in the same colour on the dark surface, or the crown icon. Stars are 12 px or more at every distance. Plate and model disappear at the same `Visual.MaxDistance`.
2. **A find without a model** (today `PineCone`) is a token in the rarity's full hue, sized in studs, with the same plate over it.
3. **In the ball every find keeps its plate, and it shrinks with the ball.** Same proportions, dark plate, stars in the rarity colour or the crown. Its height is half the model's size, and the stars are equally large for every rarity. It has no rarity line, which would be under 1 px on phones. The crown is gold for everyone, so its plate is in the Secret colour, with a dark face under the crown. A find without a model keeps its token in the rarity colour, with its plate.
4. **Edges that shrink are shares of the size**, never pixels. A token in the ball is at most 16 % of the ball's diameter, edge included.

## Reason

Plates that shrink leave the snowball visible; plates with readable stars would hide it on phones. Measured with `CameraFit` at the usual zoom, 24 finds, about 12 in front, edges counted. "Mixed" is 10 pine cones and 14 models of every other rarity.

| Screen | Ball (studs, pixels) | Stars in the ball | Markers hide, mixed | Markers and models hide, mixed | Plates with 12 px stars would hide |
|---|---|---|---|---|---|
| 667 x 302 | 1.6, 22 px | 3 px | 25 % | 44 % | 100 % |
| 667 x 302 | 4, 52 px | 5 px | 20 % | 26 % | 99 % |
| 667 x 302 | 12.46, 81 px | 7 px | 21 % | 27 % | 72 % |
| 844 x 390 | 1.6, 28 px | 4 px | 24 % | 41 % | 100 % |
| 844 x 390 | 4, 68 px | 6 px | 20 % | 26 % | 82 % |
| 844 x 390 | 12.46, 105 px | 9 px | 21 % | 27 % | 46 % |

So on phones the stars in the ball are below the 12 px floor for captions. They are a reminder; the readable plate was at the point.

## Open question for the owners

**Should finds in the ball show their rarity at all?** Without plates the ball would show only the models: the markers hide 20 to 25 % of it on phones, and their stars are only 3 to 9 px there. This would change the concept ("always", 7.7), so it is not decided here. Until then the plates stay.

## Rejected options

- Plates in the ball with stars of 12 px: they hide 46 to 100 % of the ball on phones.
- The exact plate size of #232 in the ball: the more stars, the smaller they are, so the rarest finds are the hardest to read.
- Plates in studs in the world, as before: on phones their stars are under 12 px from 20 to 27 studs on.

## Consequences

- Worst case, 120 finds in the world and 24 in the ball, models included: 1,392 instances if every find has a model and stars, 1,920 if all were finds without a model, 1,992 if all were secret. One BillboardGui per find. `FindMarker.spec` checks these numbers.
- In the ball, a plate on a find that faces the camera covers up to about half of its own model. It goes away as the ball rolls. Moving the plate a quarter of the model's size outwards still covers up to 47 % there, and puts the plates of a large ball 3.4 studs out, while the character holds the ball at 1.5.
- `Visual.StrokeThickness`, `CornerShare` and `SymbolHeightShare` are no longer read by the markers.
