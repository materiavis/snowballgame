# ADR 0026: Rarity markers of finds, and none in the ball

**Status:** Proposed (final status with the merge of its PR).

Replaces the paragraph "Rarity marker (8.5)" of ADR 0016, its description of the placeholder disc, and what it says about the marker in the ball. Models, templates, culling, following the ball, config values and playtest handles of ADR 0016 (#232) stay.

## Context

#232 draws finds as kit models with a plate over them, sized in studs. The stars shrink with distance, and the crown is an emoji. Source: #197, PR #213, part of #195.

## Decision

1. **In the world every find has a plate with a fixed pixel size**, scaled like the rest of the UI: dark edge, a line in the rarity colour, stars in the same colour on the dark surface, or the crown icon. Stars are 12 px or more at every distance. Plate and model disappear at the same `Visual.MaxDistance`.
2. **A find without a model** (today `PineCone`) is a token in the rarity's full hue, sized in studs, with the same plate over it.
3. **In the ball there are no plates.** Models stand there alone. A find without a model is a token in a neutral colour, because a rarity colour without its stars would be colour alone (8.5). The rarity was shown at the point, and is in the collection.
4. **Edges that shrink are shares of the size**, never pixels. A token in the ball is at most 16 % of the ball's diameter, edge included.

## Reason

On phones a plate in the ball is either unreadable or hides the ball. Measured with `CameraFit` at the usual zoom, 24 finds, three stars, about 12 in front:

| Screen | Ball (studs, pixels) | Readable plates hide | Plates that shrink with the ball: hide, star height at most | Neutral tokens hide |
|---|---|---|---|---|
| 667 x 302 | 1.6, 22 px | 100 % | 33 %, 4 px | 18 % |
| 667 x 302 | 4, 52 px | 99 % | 18 %, 5 px | 19 % |
| 667 x 302 | 12.46, 81 px | 72 % | 26 %, 8 px | 18 % |
| 844 x 390 | 1.6, 28 px | 100 % | 34 %, 5 px | 18 % |
| 844 x 390 | 4, 68 px | 82 % | 18 %, 7 px | 19 % |
| 844 x 390 | 12.46, 105 px | 46 % | 26 %, 11 px | 19 % |

The plates' shares come on top of the models.

## Rejected options

- Plates in the ball on large screens only: the same ball would tell different things on phone and PC.
- One plate for the rarest find in the ball: still 44 x 23 px on a ball of 22 to 105 px on phones.
- Plates in studs in the world, as before: on phones their stars are under 12 px from 20 to 27 studs on.

## Consequences

- The ball shows no rarity. Without the kit all finds in it look the same.
- Worst case, 120 finds in the world and 24 in the ball, models included: 1,296 instances if every find has a model and stars, 1,776 if all were secret, 1,896 if all were finds without a model. One BillboardGui per find in the world, in the ball only for finds without a model. `FindMarker.spec` checks these numbers.
- `Visual.StrokeThickness`, `CornerShare` and `SymbolHeightShare` are no longer read by the markers.
