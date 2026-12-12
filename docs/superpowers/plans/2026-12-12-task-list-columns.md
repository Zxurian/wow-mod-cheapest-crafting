# Task List Columns and Shortage Warning Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Task List lines state the task's total ("Obtain N" / "Craft N"), show Alts | In Bank | On Hand | Required, tick once met and stay ticked, and warn under a work order when bags no longer hold the materials its remaining crafts need.

**Architecture:** New pure helpers in Core/Tasks.lua (columns, latch, shortages); the latch set lives in `global.latched` next to `global.overrides` and follows the same lifecycle; UI/TaskList.lua renders the table and warnings; the Chain button is renamed.

**Tech Stack:** Lua 5.1 (WoW: Forever Mainline, interface 16001), Ace3, busted + spec/wowmock.lua.

**Spec:** docs/superpowers/specs/2026-12-12-task-list-columns-design.md

## Global Constraints
- Core stays WoW-API-free (spec/purity_spec.lua); nothing periodic (spec/schedule_spec.lua).
- Item counts are integers; On Hand = bags only (`obs.counts`), In Bank = `obs.bank`, both as last seen.
- Copy: "Obtain N <item>", "Craft N <item> on <char>", "Add Work Order", "Work Orders", column heads "Alts", "In Bank", "On Hand", "Required".
- Never modify Blizzard frames (GameTooltip is used via SetOwner/AddLine/Show/Hide only).

## Review Focus
- A latched Obtain line after its materials are crafted away stays ticked (Task 1 test).
- A step whose quantity grows because a new work order merges into it is un-latched (Task 1 test).
- Before materials are gathered (craft step not ready) no shortage warning shows (Task 2 test).
- An old saved plan whose craft steps lack `inputs` shows no warning and no error (Task 2 test).
- A character with no snapshot (alt never logged in since install) counts as 0 everywhere (Task 1 test).

## Calls made in this plan (for review)
- Obtain (buy) lines keep today's progress rule (bags + already mailed on + used in the owner's crafts) for ticking, plus the latch; the On Hand column shows bags only.
- Craft lines keep ticking on crafted count (pre-owned products were already taken off the step's quantity, so On Hand >= Required would tick before crafting), plus the latch. Their On Hand column shows the crafted item in the crafter's bags.
- Shortage is checked only for craft steps that are ready (everything they wait on is done) and not done; that covers "an earlier unfinished craft still makes it".

---

### Task 1: Columns and latch (Core)

**Files:**
- Modify: `Core/Tasks.lua`, `Core/Session.lua`, `Core/Obs.lua` (resetIfIdle), `Core/DB.lua` (TABLES gets "latched")
- Test: `spec/tasks_spec.lua`, `spec/session_spec.lua`

**Interfaces:**
- Produces: `Tasks.columns(step, obs) -> { required, onHand, bank, alts, altsBy = { { char, bags, bank }, ... } }` (altsBy sorted by char, only chars with bags+bank > 0; "alts" = every char in obs.counts/obs.bank other than step.char).
- Produces: `Tasks.isDone(step, obs, overrides, latched)`: override wins; else `latched[step.id]` or the progress rule.
- Produces: `Tasks.latch(steps, obs, overrides, latched)`: sets `latched[id] = true` for each step whose progress is done (not from an override).
- `Session.compute` calls `Tasks.latch(steps, obs, global.overrides, global.latched)` and passes `global.latched` to `pendingFor`/`isDone`; returns it as `s.latched`. `Tasks.ready` and `Tasks.pendingFor` take `latched` as their last argument.
- `Session.addPlan` clears `latched[id]` for its steps (as it does overrides); `dropStaleOverrides` drops stale `latched` too; `Obs.resetIfIdle` resets `global.latched = {}`.

- [ ] **Step 1: failing tests** in tasks_spec: `columns` for a buy step of Main-R with counts Main-R 3, bank Main-R 5, Alt-R bags 2 bank 1, Other-R nothing → `{ required = 4, onHand = 3, bank = 5, alts = 3, altsBy = { { char = "Alt-R", bags = 2, bank = 1 } } }`; empty obs → zeros and `{}`. `latch` then `isDone` with bags dropped to 0 → still true; override false beats latch. Session spec: latched buy step survives bags emptying through `Session.compute`; a second `addPlan` of the same recipe un-latches the merged buy step.
- [ ] **Step 2:** `make test` → those fail.
- [ ] **Step 3:** implement as in Interfaces; DB TABLES gets `"latched"`.
- [ ] **Step 4:** `make test` → all pass.
- [ ] **Step 5:** commit `feat(tasks): inventory columns and ticks that stay once met`.

### Task 2: Craft inputs and shortages (Core)

**Files:**
- Modify: `Core/Tasks.lua` (generate, copyStep, merge, new `shortages`), `Core/Session.lua` (compute returns `shortages`)
- Test: `spec/tasks_spec.lua`, `spec/session_spec.lua`

**Interfaces:**
- Craft steps gain `inputs = { [itemID] = perCraft }` from the node's children (`child.needed / node.crafts`); merge keeps the first step's inputs; copyStep copies it.
- Produces: `Tasks.shortages(steps, byId, obs, overrides, latched) -> { { step, itemID, remaining, have, need }, ... }` ordered by step order then itemID. For each craft step that is ready and not done and has `inputs`: `remaining = max(0, crafts - crafted)`; for each input `need = ceil(remaining * perCraft)`, `have = obs.counts[step.char][itemID] or 0`; listed when `have < need`. `remaining` is in crafts; the UI shows items as `remaining * perCraft(step)` where `perCraft(step) = step.perCraft or quantity/crafts`.
- `Session.compute` result gains `shortages`.

- [ ] **Step 1: failing tests**: generate gives the shoulders craft step `inputs` per craft (from the fixture recipe); the cape example: craft step crafts 5, crafted 3, bolts per craft 2 (or the fixture's value), bags 2 → one shortage `{ remaining = 2, have = 2, need = 4 }`; bags 4 → none; step not ready (its buy step not done) → none; step without `inputs` → none; crafted 5 → none.
- [ ] **Step 2:** `make test` → fail.
- [ ] **Step 3:** implement.
- [ ] **Step 4:** `make test` → pass.
- [ ] **Step 5:** commit `feat(tasks): warn when bags no longer hold what the remaining crafts need`.

### Task 3: Task List table, Work Orders, Add Work Order (UI)

**Files:**
- Modify: `UI/TaskList.lua`, `UI/CraftChain.lua:257` (footer label), `spec/wowmock.lua` (GameTooltip AddLine/SetOwner record lines if needed)
- Test: `spec/ingame_spec.lua` (update every "Add to Task List" and changed step text)

**Interfaces:**
- Consumes: `Tasks.columns`, `s.latched`, `s.shortages`.
- Text: buy → `"Obtain " .. step.quantity .. " " .. item .. who`; craft → `"Craft " .. step.quantity .. " " .. item .. " on " .. char`; mail/await unchanged. "N in bank" suffix and "Take … from the bank" removed.
- Columns right-aligned, 50 px each, header row above the steps: Alts | In Bank | On Hand | Required; the Mail button and "auto" link keep their place to the right. Alts cell is a `c:Link` whose tooltip lists `"<char>: <bags> bags, <bank> bank"` per altsBy entry (no tooltip when alts = 0).
- Header "Making" → "Work Orders". Under each entry, for each shortage whose `step.plans` contains one of `entry.ids`: red line `"short " .. (need - have) .. " " .. itemName .. " for the last " .. items .. " (have " .. have .. ", need " .. need .. ")"` where items = remaining crafts × the step's per-craft output.

- [ ] **Step 1: failing ingame tests**: after Add Work Order of 3 shoulders with bolts bought, the Task List shows "Obtain 9 Bolt of Woolen Cloth" and "Craft 3 Double-stitched…" and the header cells; after crafting 1 the craft line still reads "Craft 3"; buy line stays ticked after bags lose the bolts by crafting; removing bolts from bags with 2 crafts left shows the "short" line under the work order; Chain footer reads "Add Work Order".
- [ ] **Step 2:** `make test` → fail.
- [ ] **Step 3:** implement.
- [ ] **Step 4:** `make test` → pass.
- [ ] **Step 5:** commit `feat(tasks): Obtain/Craft totals, inventory columns, Work Orders with shortage warnings`.

### Task 4: Release 0.5.0
- [ ] CHANGELOG 0.5.0 entry, `make changelog`, TOC 0.5.0, README and main spec §5.6 (+ "Add Work Order" wording), Core/Plans.lua header comment.
- [ ] `make test` → 0 failures; commit; push; build `.release/CheapestCrafting-0.5.0.zip`.

## Status: done (0.5.0)
Review: one fresh reviewer (opus); 2 Important findings fixed (false shortage after mailing to an alt; owned inputs in the bank), 5 minors deferred.
