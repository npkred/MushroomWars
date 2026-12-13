# 0013. v0.6 swarm build: contracts first, disjoint files, then merge
Date: 2026-12-13    Status: accepted

## Context
v0.6 was a big ask ("hyper realistic graphics, troll faces, Miniclip-addictive"):
new art for everything, a whole arcade layer, medals, menus, a boss, new sound.
Done one after another it would take many sessions. We wanted 8 agents to build
it at the same time, each in its own git worktree, without them waiting on each
other or fighting over the same lines at merge time.

## Decision
- **Groundwork first, by the lead, in one commit** (`v0.6 groundwork`): everything
  two streams would otherwise both need to invent.
  - The new `Events` signals (score, XP, perks, callouts, buffs, results, medals,
    `enemy_knocked_out`, `coin_burst`, power-ups, boss), already emitted where
    gameplay knows the fact (KOs, coin payouts).
  - The `Arcade` autoload with the stat-modifier contract (`modify(base, stat)`,
    buffs, perks, score/XP API) and every `GameState` derived stat already routed
    through it; a `Medals` stub (`unlock`, `is_unlocked`, `persist`).
  - Save format v6 with the `"arcade"` dict and its migration.
  - Empty scene slots: `Main/ArcadeOverlay` (layer 4), `Main/MetaOverlay` (layer 6),
    `Main/Mayhem`, `Overworld/YSort/Props`.
  - **Marker sections** in shared files: `data/game_config.gd` has one
    `# --- v0.6 [STREAM]` block per stream; streams add numbers only below their own.
    New signals only at the end of `events.gd` with a `## [stream]` line.
  - A **test-section runner**: the smoke test runs every `tests/sections/NN_*.gd`,
    one file per stream (A1 = 10 ... B4 = 80), plus `tests/shots/<stream>.gd` for
    screenshots. No stream edits the shared test files.
  - `docs/swarm/BRIEF.md`: the vision, the art rules (2x, anchors, one light
    direction, palette), the contracts and a **file ownership table**.
- **Disjoint ownership.** Each file belongs to exactly one stream. Needing a change
  in someone else's file = use a contract, or write it in your notes for the lead.
  For example A1 owns the sprite nodes in the character scenes, B3 the neighbor and
  helper scripts, nobody `player.gd`; A1's `CharacterLook` polls the characters
  instead of editing their scripts.
- **Docs are frozen** during the build. Each stream writes `docs/swarm/<stream>.md`
  (what, how, numbers, gotchas, merge notes) and the lead merges that into the docs.
- **The lead merges and integrates**: the branches one at a time, then a short
  integration commit for the cross-stream wiring the notes asked for (title screen
  with A4's sky + A1's portraits, A3's tool paths in B3's files, Mayhem cues ->
  sounds, boss numbers into `GameState`), and `tools/run_checks.sh` must pass.

## Consequences
- 8 branches merged with **one real conflict**: `scenes/interiors/shop_interior.tscn`,
  where A1 (the shopkeeper) and A3 (the room) both added ext_resources at the top.
  Both notes had predicted it; keeping both sides fixed it.
- Streams can't change a contract on their own. The few gaps went through the rules
  (B3 added one signal, `mayhem_cue`, at the end of `events.gd`) or came back as notes
  (boss stats that belonged in `GameState`, HD tool paths in files A3 didn't own) and
  were fixed at integration. Cross-stream polish waits for the lead.
- Parallel runs share `user://` (same project name), so streams saw flaky save tests
  when they ran checks at the same moment. Run the checks alone.
- `docs/swarm/` stays as the archive of the build. The same recipe (contracts,
  ownership table, marker sections, test sections) works for the next big push.
