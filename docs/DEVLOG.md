# Dev log

Short dated notes: what you did, what you learned, what's next. Newest on top.
This is the memory of the project; write in it every session, even a single line.

## 2026-12-15: v0.10.0 "more to do, more to defend"
- Asked: the roadmap's idea list, "Later" list and known issues, pasted whole. Groundwork commit
  (save v10 `extras`, `Nav` stub, crop contract, scene slots, markers, brief), nine streams in
  worktrees (FARM, DAY, HOME, RAID, RIVAL, ARMS, TOWN, SAVE, PATH), then merge. Decision 0019.
- The usage limit stopped all nine minutes after the start. Six resumed from their transcripts,
  three (no file written yet, worktree auto-removed) were started fresh. Then the owner asked for
  speed: every stream got a "simplest version that works, one screenshot pass, one gate run"
  message with its core list, and committed work in progress after every step.
- Merged each stream as it finished (gate, push) instead of waiting for all: nine clean merges,
  no conflict. Markers per stream in the shared files and "only the steering function body" /
  "append at the end" rules for files with three editors did that.
- Merge fixes: build mode asked Nav before its own pieces (a wall is "not walkable" for the real
  grid); walls joined `nav_breakable`; player 2 may use the well and forage; the wreck-his-
  buildings goal waits for a blue building; turret/mortar kept a freed target (found by PATH's
  benchmark: raiders now reach the defenses).
- Lesson: a new test section that ends at night must wait 40 frames: `NightGlow.canvas_tint()`
  keeps its `CanvasModulate` for 30 frames, also across a scene change (broke `40_vs`).
- Lesson: UI must read saved extras without creating them (`TownDirector.peek()`); `02_v10_core`
  checks that a new game leaves `GameState.extras` empty.

## 2026-12-14: v0.9.0 "ready for the store"
- Asked: "what would make this sell", then "do everything". Groundwork commit (new name, contracts,
  autoload stubs, Main slots, brief), six streams in worktrees (ID, RUN, VS, ONB, PAD, SHIP), then
  me: merge, integration fixes, five languages, docs. Decision 0018.
- The usage limit stopped every agent at once mid-swarm; each resumed from its own transcript with
  one message. Keeping stream notes in `docs/swarm/` made the restart painless.
- Translation runs on English keys: Labels/Buttons translate themselves, `%` templates are wrapped
  in `tr()` by `tools/i18n.py wrap`, hand-drawn text calls `tr()` where it is drawn. The validator
  caught placeholder and `[E]` token slips; the translators also found a real bug: the build menu
  tested `problem.begins_with("Needs")` on already translated text.
- Lesson: never compare a display string in logic. Compare data (levels, ids) and translate last.
- Lesson: a single-word lowercase string looks like an identifier to the extractor; list such words
  in `Loc.EXTRA_STRINGS` with `# i18n-text`.
- Store shots and trailer recorded at the end. The first trailer take hung on its last beat:
  `trailer_victory()` paused the tree and then awaited a timer owned by the paused run director.
  The shot helpers also showed the run badge without the HUD, with a stale night number.
- Lesson: a node timer stops while the tree is paused; whoever pauses must not await its own.
  Check a long recording's finale with a short script before shooting the whole thing.
- Next: real playtests (the playtest log is ready), balance from them, the Steam page.

## 2026-12-13: v0.8.0 "a tougher rival, a working village"
- Asked: "make the pvp more difficult" and "villagers help you work". Two streams on top of
  a markers-only groundwork commit: DUEL (a background agent in a worktree: neighbor tricks,
  stat bumps, EASY..BRUTAL difficulty) and JOBS (me: villager day jobs, DAY JOBS panel, save v8).
- The neighbor's tricks live in a child node (`NeighborDuel`), like MEGA BLUE's `BossBrain`, so
  `neighbor.gd` only asks it each frame. Every trick has a tell; dodges never happen during his
  own wind-ups, so there's always an opening.
- Difficulty is a global setting (settings.cfg), not in the save, and scripted runs pin NORMAL:
  a player's BRUTAL can't break the smoke test (decision 0017).
- Villagers reuse the hut workers' rules (`CropSpot.work_as_helper()`, `claimed_by`), are
  slower than hut workers and prefer work within 420 px of you. Jobs are off in tests unless
  `RedVillage.jobs_enabled_override = 1` (same pattern as the wave and fun directors).
- Lesson: parallel test runs in two checkouts share `user://`. Running each with its own
  `XDG_DATA_HOME` keeps them apart on Linux.
- Gate: full suite green on Godot 4.7.2 after the merge.

## 2026-12-13: v0.7.1, Godot 4.7
- The owner opened the project in Godot 4.7.2, which re-saved `project.godot`; a merge then left
  conflict markers in the `attack` action and the Project Manager showed "Missing Project".
  Removed the markers (Space, J, left mouse), moved the project to 4.7 for good (decision 0016),
  re-imported with 4.7.2 (no asset changes) and ran the full gate on 4.7.2: passes.
- Lesson: a conflict in `project.godot` makes Godot treat the folder as no project at all.
  After a merge, search it for `<<<<<<<` before opening the editor.

## 2026-12-13: v0.7.0 "Mushroom villages at war", the second swarm
- Goal: faster progression, shorter days/nights, more to do, better menus, villages
  instead of a lone mushroom, base building + fighting, guns. Built like v0.6: a lead
  groundwork commit (faster numbers, village level + building levels in GameState,
  WeaponData GUN + `Bullet`, `Combat.try_hit_red` / any-time targets, BuildSite lot
  kinds, 21 new signals, save v7, slots `Main/Waves`, `Main/Fun`, `Main/TownMenu`) +
  `docs/swarm/BRIEF_v07.md`, then 7 streams (G1 guns, G2 waves, V1 village, V2 defenses,
  U1 UI, F1 fun, S1 audio) in worktrees (decision 0015).
- Contract-first worked again. Merge conflicts only in append-only lists (the
  building catalog's `PATHS`, new functions at the end of `combat.gd`): keep both sides.
- Sound cues as names (`Events.sfx_cue(kind)`) agreed up front let S1 build every
  sound before the sounds' triggers existed.
- Lesson: in headless tests, frames are not time. Bullets move per physics frame and
  some waits are a fraction of a second: wait with `t.wait_sec()`, not `wait_frames()`.
- Lesson: in Godot 4.5 `set_global_position()` places the SCALED transform's origin:
  `Fx.float_text()` set the scale first, so every float text was ~120 px off. Position first.
- Lesson: shared hit code must know WHO hit. Villagers, guards and turrets went through
  the player's `try_hit()` and shook the screen and fed the combo; `Combat.is_player()`
  now gates the feel and `player_hit_landed`.
- The suite got long (420 s timeout); `SMOKE_ONLY=75_fun` runs one section.
- Lesson: a signal's position argument is a contract too. The player fires `gun_fired` at
  the muzzle, three listeners looked for it at the feet: `Combat.is_player_shot()`.
  Likewise the wave director read `GameState.blue_village_level`, a name that didn't exist
  (`get_blue_village_level()`): `GameState.get(&"x")` hides typos, call the getter.
- Balance: an idle player loses the Town Hall on night 1 even without waves (the neighbor
  alone, ~33 s); with waves the Town Hall got 300 HP so night 1 stays about as hard as before.
- Next: a balance pass from real play (economy curve, wave sizes vs defenses), see ROADMAP v0.7.x.

## 2026-12-13: v0.6.0, the swarm build
- Goal: "hyper realistic graphics, trollface-style faces, fun and addictive like
  an old Miniclip game". Built by 8 parallel stream agents (A1-A4 art, B1-B4
  arcade/meta/mayhem/audio), each in its own worktree.
- Contract-first: one groundwork commit (new `Events` signals, `Arcade.modify()`,
  `Medals` stub, save v6, empty scene slots, per-stream `GameConfig` sections,
  `tests/sections/`) + `docs/swarm/BRIEF.md` (art rules, file ownership). Streams
  wrote notes in `docs/swarm/` instead of the docs. One real merge conflict
  (`shop_interior.tscn`). Then integration: title on the in-game sky + terrain,
  props off road/soil, Mayhem cues -> sounds, boss numbers into GameState (decision 0013).
- Art: offline numpy renderers for a "pre-rendered 3D" look, 2x art at 0.5, one
  shared sun; ground = tileable textures + splat-mask shader (decision 0014).
- Lesson: pending `get_tree().create_timer()` waits and static texture caches show
  up as "ObjectDB instances leaked" at exit. Use `Fx.node_timer()`; drop caches on exit.
- Lesson: parallel test runs share `user://` and clobber each other. Run checks alone.
- Polish after review: boss intro waits for the blood-moon banner; screenshots
  re-shot for v0.6 and stored as JPEG (72 MB -> 13 MB).
- Next: volume sliders, delete unused v0.5 art, balance pass on perks and the boss.

## 2026-12-13: v0.5.0 "make it beautiful, fun and addictive"
- Look: sky/ground/grass shaders, lights at night, particles, new HUD, fonts, theme,
  title screen. Feel: dodge roll, wind-ups, crits, knockback, shake, hit-stop,
  damage numbers, sounds + music (all synthesized, no downloads besides OFL fonts).
- Hooks: daily goals, golden flowers, combos, night stars, blood moon (decisions 0011, 0012).
- Lesson: `TimeManager.begin()` re-emits day/night_started on load; the old note in
  CLAUDE.md said the opposite. Added `TimeManager.resuming` and guarded every
  dawn-only effect (autosave, house repair, heal, goals, banners, stinger).
- Lesson: headless runs + the dummy audio driver leak a playback at exit, so
  `Audio` switches itself off when the display server is "headless".
- Lesson: random crits/golden flowers break exact-number tests; tests set
  `GameState.crit_chance_override` / `golden_chance_override`, `Progress.paused`
  and `Fx.hit_stop_enabled = false`.
- Lesson: a typed `Array[Dictionary]` property can't be assigned a plain array
  literal from an untyped test script; use `clear()` + `append()`.

## 2026-12-12: v0.4.0, homestead, village and helpers
- World extended WEST instead of making new scenes: mirroring the sketch
  background makes a seamless seam at x = 0 (decision 0009).
- Watering feel: the problem was "what am I watering and how long does it
  last". Fixes: water meters near the field, info tag on the target, a short
  pour you can see, top-ups, and E prefers spots that need something, so
  holding E sweeps the whole field.
- Helpers are one class (`Helper`) with a job; the neighbor's minions are the
  same class on the BLUE team. He hires at dawn to match you (decision 0010).
- Lesson: a sub_resource shape in a .tscn is SHARED by every instance; resizing
  one hut's footprint resized all. Fixed with `resource_local_to_scene = true`.
- Lesson: farm/chop actions make the player busy for a moment, so tests that
  attack right after must wait for `is_busy()` to end.
- Next: sounds, animations, helper upgrades (ROADMAP v0.5).

## 2026-12-11: v0.3.0, weapons + interiors
- Weapons are `WeaponData` resources (melee / ranged) like upgrades; damage =
  weapon + Mushroom Muscles bonus, computed in GameState. Arrows are Area2Ds.
- Melee: switched from an always-on AttackArea to a one-off shape query. The area
  reported overlaps a frame late after moving it, so hits were missed.
- Interiors live in the same world, far to the right (x 2400+), not separate
  scenes, so the night keeps running outside (decision 0007). Doors emit
  `travel_requested`; Main fades and calls `player.enter_area()`.
- Placeholder art for weapons/furniture/rooms is generated by a script so it can
  be regenerated or replaced by OpenToonz exports with the same file names.
- Next: sounds, animations, real art (ROADMAP v0.4).

## 2026-12-11: v0.2.0, farming rework + camera
- Per-spot farming: the plot's sketch frames were cut into 8 spots (one per
  half-furrow) by assigning each little plant blob to its nearest spot centre.
  Per-pixel splitting sliced flowers in half; grouping by dilated blobs merged
  everything into one spot. Small blobs whole + big blobs per pixel worked.
- Watering added (water = growth-seconds budget). Neighbor got a FARM state and his own mirrored blue plot.
- Buildings got footprint collisions. The neighbor needed a "detour upward when
  stuck" rule to get past his own house on the way to ours.
- 2x camera + fullscreen. Sketch-size art looks a little soft at 2x: redraw at 2x in OpenToonz later.
- Wrote docs/OPENTOONZ_PIPELINE.md for the user's art workflow.

## 2026-12-11: Project created
- Turned the sketch video (`reference/mushroomgamesketchup.mp4`) into game art:
  shop, both houses, both mushrooms, town sign, clean background, and the 5
  farm-plot frames as growth stages (+ a generated "empty soil" frame).
- Built the Godot 4.5 project: autoloads (Events, GameState, TimeManager,
  SaveManager), data-driven upgrades, player, neighbor AI, houses, farm, shop,
  HUD, title screen, save system.
- Lesson: don't `preload()` custom-script `.tres` files inside a `const` in a
  `class_name` script that autoloads use; they load as plain `Resource`.
  `UpgradeCatalog` uses lazy `load()` instead. (See decision 0003.)
- Lesson: a `-s` test script compiles before autoloads exist, so it can't name
  classes that use autoloads. Tests use untyped vars.
- Next: sounds and animations (ROADMAP v0.2).
- 2026-12-15 (v0.11.0): world extended south to y 1620 (walk area to 1490), terrain mask padded + trail, layout tool makes 2055 props, 16 new trees (Tree9..24), grass field doubled. Perk cards off behind `GameConfig.PERK_CARDS`; level-up = full heal + coins. Player camera's bottom limit now comes from WORLD_RECT.
- 2026-12-15 (v0.12.0): seven-stream swarm (SEASON, SKILL, CRAFT, WILD, GEAR, FOLK, RANCH) on a groundwork of the item bag (`extras.bag`), `ItemCatalog`, `GameState.get_season()`, 9 scene slots and 3 keys. All seven merged without git conflicts. Groundwork bugs found by the streams: `ItemCatalog.get_name` clashed with `Object.get_name` (now `name_of`), catalog markers sat after the closing bracket.
- 2026-12-20 (v0.13.0): owner feedback (overwhelming, hard to start, too many popups, ugly combo popups). Days 150 s / nights 60 s; `Main/Guide` (staged slot openings by day + NEXT chip, extras `guide`); `Arcade.calm` from `GameConfig.CALM_SCREEN` mutes non-epic callouts, score pops and the combo counter in the real game (scripted runs keep them for their tests).
- 2026-12-21 (v0.13.1): retune for the longer day. `FARM_PACE` 2.0 / `FARM_PACE_NIGHT` 1.2 through `GameState.get_farm_pace()` (1.0 in scripted runs), sprinklers / fishing / meals slowed to match, waves ~15% bigger. Prices unchanged. Not play-tested.
