# v0.12 SKILL stream notes

Skills replace the perk cards: eight skills that level up from what the player does, a small
fixed bonus per level and a choice between two named techniques at levels 3, 6 and 10. Plus
the content the other streams need: medals for every v0.12 stat and daily goals for the new
progress kinds.

## What is in
- **Eight skills** (`data/skills/skill_catalog.gd`, `SkillCatalog`): farming, combat, woodcraft,
  fishing, mining, cooking, husbandry, charm. Levels 1..10, 1095 xp to the top
  (`GameConfig.SKILL_XP_TABLE`).
- **Rules** in `Main/Skills` (`scenes/skills/skills_director.gd`, `SkillsDirector`, group
  `skills_director`). It only listens to the `Events` bus; no stream calls it.
- **48 techniques** (24 choices of 2), all real: 17 are plain stat mods (Arcade state), 31 are
  hooks in `scenes/skills/skill_effects.gd` (`SkillEffects`, the `PerkEffects` pattern).
- **Skills screen** on `open_skills` (L): `scenes/skills/skills_screen.gd` (`GameMenu`, layer 5).
  A technique takes two presses (the first arms the card), because it is kept for the run.
- **Chip** (`scenes/skills/skill_chip.gd`, own CanvasLayer 3): pulses while a choice waits.
  `GameConfig.SKILL_CHIP_RECT` = (20, 636, 300, 54), on the left edge above CRAFT's meal chip.
- **A skill-up**: callout ("FARMING LEVEL 3!"), float text, a message with the new bonus (or
  "a new technique! Press [L]"), the `skill_up` cue.
- **29 new medals** (119 in all) and 6 new badge icons (`pickaxe`, `pot`, `bug`, `gift`, `paw`,
  `book` in `tools/make_medal_art.py`). "Perk Hoarder" (id `perks_5`, unchanged) is now
  "Bag of Tricks": learn 5 techniques in one game (stat `best_techniques`).
- **10 new daily goals** (`skill_up`, `mine`, `creature`, `craft`, `cook`, `eat`, `ranch`, `pet`,
  `gift` by day; `loot` at night), each with a `needs` that `Progress._is_available()` knows.
- Test section `tests/sections/52_skill.gd` (72 checks), shots `tests/shots/v11_skill.gd`.

## What earns xp
`GameConfig.SKILL_XP_SOURCES`: `progress_made` kind -> [skill, xp per unit, cap per report].

| Skill | Sources |
|---|---|
| farming | `plant` 1, `water` 1, `harvest` 1 per flower, `golden` 8, `weather_day` 10 |
| combat | each of your hits 1, your KO 8 (boss 50), `dodge` 2, `wave_cleared` 6, `defend_field` 5, `wreck_blue` 8, `creature` 6, `loot` 3, `equip` 2 |
| woodcraft | `wood` 2 per log, a building built or upgraded 15, `craft` 6, `trap` 3 |
| fishing | `fish` 16, a BIG catch +8 |
| mining | `mine` 6, `explore` 15 |
| cooking | `cook` 12, `eat` 5, `forage` 6 |
| husbandry | `ranch` 8, `pet` 3 |
| charm | `sell` 0.1 per coin (cap 25 per sale), `quest` 20, `gift` 10, `friend` 30, `story` 25 |

- `plant`, `water`, `harvest`, `golden`, `wood` also come from helpers and villagers, so they only
  count while the player is busy with an action (`SKILL_PLAYER_ONLY`; checked at the end of the
  frame because the farm emits before the action starts).
- A KO is yours if you hit that enemy in the last 3 s. Hits on group `wild_creature` count too.
- Nothing is earned while `Arcade.paused` (every scripted run) unless
  `director.enabled_override`; nothing during the guided tutorial day.

## Level bonuses (per level above 1)
farming +2% growth, combat +2% damage, woodcraft 4% chance of +1 wood per tree you fell,
fishing +2.5% catch zone and bite speed, mining 4% chance of +1 `stone` per rock, cooking +2
health when you eat, husbandry +1 coin per product collected, charm +1% tip on flower sales
and +3% quest rewards. Math: `GameState.get_skill_bonus()` / `get_skill_level_mods()`.

## Contract names
- Provided: `GameState.get_skill_level(skill)`, `get_skill_xp(skill)`, `has_technique(id)`,
  `get_technique_pick(skill, level)`, `get_techniques()`; signals `skill_xp_gained(skill, amount)`,
  `skill_level_up(skill, level)`, `technique_chosen(skill, id)`, `skills_changed`; progress kind
  `skill_up`; medal stats `skill_levels` (bump), `best_skill_level`, `best_techniques` (record_best).
- Used: every `progress_made` kind and `Medals.bump` stat of the brief's table; item ids `stone`,
  `ore`, `crystal`, `bug_shell` (given by mining techniques); group `wild_creature`.
- Saved in extras `"skill"`: `{"xp": {skill: xp}, "picks": {"farming_3": id}, "rocks": n,
  "belly_day": day}`. No `SAVE_VERSION` bump. Reading never creates it.
- Arcade states: `skill_levels`, `skill_techniques`, `skill_full_belly`; buff `skill_well_fed`.
- Cues (existing sounds): `skill_up` (level_up), `technique_ready` (shine), `technique_pick`
  (stamp), `technique_arm` (card_flip).

## Surgical edits
- `scripts/autoload/progress.gd`: six `needs` arms in `_is_available()` + the helper
  `_slot_live(path)` (both marked `v0.11 [SKILL]`).
- `tests/sections/60_meta.gd`: the medal count line (90 -> 119).
- Marker blocks in `game_config.gd`, `game_state.gd`, `events.gd`, `audio.gd`.

## For the lead at the merge
- **`ItemCatalog.get_name(id)` is broken** (groundwork, not my file): a static `get_name` with an
  argument collides with `Object.get_name()`, the call fails at runtime with "Expected 0
  argument(s)". I read the name from `ItemCatalog.get_item(id)` instead. Other streams that
  call `get_name` will hit it: rename it (`display_name`) or tell them.
- `docs/ARCHITECTURE.md`: add the four signals and the `Main/Skills` node. `CLAUDE.md` gotchas:
  skills are off in scripted runs unless `Main/Skills.enabled_override`; `player_check` and
  `roll_override` pin the rest.
- i18n: all new text is literal English in `skill_catalog.gd` (`name`, `desc`, `earn`, `bonus`,
  `text`), the medal and goal catalogs and `tr()` calls in `scenes/skills/`. Check that
  `tools/i18n.py extract` picks up the `earn` and `bonus` fields of `SkillCatalog.SKILLS`.
- The goal needs look for: a script on `Overworld/YSort/Wild` ("wild") and on `Main/Gear`
  ("gear"), group `workstation` ("craft"), group `gift_target` ("folk"), a non-empty extras
  `"ranch"` ("ranch"). If a stream ends up without those, its goals are never offered.
- Medal targets assume `Medals.bump` adds one per event (also `mine_depth`: one per floor gone
  down, `seasons_seen`: one per season, `animals_owned`: one per animal bought). If a stream uses
  `record_best` instead, lower the big targets (`depth_30`, `seasons_20`).
- Three techniques guess another stream's item from `Events.items_changed` in the same frame as
  its report: Second Helping (`cook` + a `food` item or `meal_*` gained), Full Baskets / Prize
  Animals (`ranch` + a `product` item gained), Regifter (`gift` + any item lost). If CRAFT, RANCH
  or FOLK change the bag more than 2 frames away from their `progress_made`, the bonus does
  nothing (no error). Cooking's level bonus and the meal techniques need CRAFT to emit `eat`.

## Left out / known issues
- No pad button for `open_skills` (the brief has none yet); once open, the screen works with a
  pad (focus on open, released on close, B closes).
- Player 2 (co-op buddy) has no skills; his farm work does not count (he is not `player`).
- Bulk Sower plants with the selected seed and stops when the coins run out.
- Timber Baron's dawn wood and the Lumberjack bonus count toward the "chop wood" goal (like the
  old Lumberjack perk did); Scrap Saver's refund does not.
- Balance is by numbers, not by play: a focused skill should reach about level 8 to 10 in a
  12-day run, the others 3 to 6.
- Sounds wished for: a short "skill up" jingle of its own and a page-turn for the screen.
