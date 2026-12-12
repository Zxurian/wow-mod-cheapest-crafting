# Task List: Obtain/Craft lines, inventory columns, shortage warning — design

Status: approved 2026-12-12.

## Intent
The Task List mixed "what's left" (Buy lines shrank as items arrived) with "the total" (Craft
lines didn't), so a line could say "Craft 3" beside 1/3. One standard: every line states the
task's **total**, and four columns show where the items are.

## Decided (by the user)
- Buy lines read **Obtain N item**; craft lines **Craft N item**. N = the task's total quantity.
  Mail ("Mail X to Alt") and await ("Waiting on X from Guildie") lines keep their wording.
- Columns: **Alts | In Bank | On Hand | Required**.
  - Required = the task's quantity. On Hand = in the line's character's bags. In Bank = in that
    character's bank. Alts = bags + bank of every other owned character; hovering it lists each
    alt with bags and bank.
- A line is complete when On Hand >= Required.
- "Add to Task List" on the Chain tab becomes **Add Work Order**. A work order = the final item
  and quantity to be made.
- When materials for a work order's remaining crafts move in/out of bags, recompute what the
  remaining crafts need; if bags don't hold enough, show a warning below the work order.
  Example: order 5 Woolen Cape, everything done but the final craft, craft 3, move 2 bolts out:
  2 capes left need 2 × bolts-per-cape; fewer on hand → warning.

## Calls made (proposed, accepted)
- Once a line reaches On Hand >= Required it stays ticked for that work order (latched), so
  materials consumed by crafting don't untick their Obtain line. Manual ticks still override.
- Mail/await lines get the same columns; their completion stays as today (sent / received).
- "Take N from the bank" text goes away: the In Bank column says it.
- The "Making" section becomes **Work Orders** (View Chain, Remove stay). Warnings go under
  their work order: "short N <item> for the last K (have H, need R)".
- The shortage check works from the frozen steps, not a re-solve (a re-solve would rewrite
  the list whenever a stack moves). For each open craft step: remaining crafts = crafts −
  crafted; each direct input's need = remaining × per-craft amount, checked against the
  crafter's bags. An input that an earlier, unfinished craft step still makes is not short.

## Approaches considered
- Check from steps (chosen): cheap, stable, matches the list the user is following.
- Re-solve on inventory change: would also pick new buy/craft choices, but rewrites the
  task list under the user; rejected.

## Constraints
Pure Core (no WoW API), nothing periodic (driven by the existing bag/bank events), integer
item counts, spec coverage in busted + ingame_spec.
