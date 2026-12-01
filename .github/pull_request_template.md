## What
<!-- One or two sentences: what does this PR change? -->

Closes #

## How
<!-- Key technical decisions. Mention anything the reviewer should look at closely. -->

## Checks
- [ ] `stylua --check src` passes
- [ ] `selene src` passes
- [ ] `rojo build places/<place>.project.json -o build/test.rbxl` succeeds for every affected Place
- [ ] Playtested in Studio (or explain why not)
- [ ] `docs/adr/` (decisions) or `docs/technical/` (architecture notes) updated if architecture changed
- [ ] No change to save-data format (or marked **BREAKING** below)

## Open questions / assumptions
<!-- Anything unclear in the spec, assumptions made, follow-ups needed. -->
