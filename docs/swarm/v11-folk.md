# v0.12 FOLK: named villagers, friendship, favours, the feud's story, festivals

Stream notes for the lead. Test section `tests/sections/46_folk.gd`, shots `tests/shots/v11_folk.gd`.

## What is in

**Six named folk** (`data/folk/folk_catalog.gd`), each with a sheet of their own
(`folk_<id>.png`, rendered by `tools/render_v11_folk.py` through the villager body of
`render_characters.py`: new caps, hats and four new faces), a bench at home, a morning and an
afternoon spot (they walk there with `Nav`), a voice, likes and dislikes:

| id | who | voice | loves | heart rewards (1..5) |
|---|---|---|---|---|
| `granny` | Granny Inkcap | dry, sharp, "dear" | honey, meal_tea, snail_silk | a scarf; +10 max hp; a scarf every morning; +15 max hp; `gear_crystal_charm` (150 coins if GEAR has no such item) |
| `sarge` | Sarge Stinkhorn | SHOUTS, drills | meal_stew, ore, bandage, gear_wood_shield | 2 bandages; damage x1.06; fights beside you every night; +5% crit; tougher + pistol |
| `chanty` | Chanty | lazy farmer, bad poems | flowers, fertilizer, berry, meal_tea | 6 flowers; growth x1.08; 3 flowers every morning; +4% golden; growth x1.10 |
| `button` | Button | a kid with forty bugs | bug_shell, crystal, ladybug_egg, `relic_*` | stones + a shell; a "find" every morning; speed x1.05; a crystal; magnet x1.5 + a second find |
| `truffle` | Madame Truffle | posh, prices everything | crystal, snail_silk, meal_feast, `relic_*` | 30 coins; quest rewards x1.15; 12 coins every morning; crate/goblin coins x1.3; 25 more coins every morning |
| `doc` | Doc Enoki | deadpan healer | herb, bandage, meal_tea, honey | 2 bandages; dodge cooldown x0.92; heals 25 at dusk; a bandage every morning; heals 50 at dusk |

Everybody loves `gift_ribbon`. An item nobody listed (another stream's, a new one) is "neutral".

**Friendship** 0..5 hearts from points (`GameConfig.FOLK_HEART_POINTS` = 0/10/26/46/70/100):
first chat of a day +2 (+3 more at a festival), one gift per person and day (loved +12, liked +7,
neutral +3, disliked -4; `&"flowers"` = a bunch of 3 flowers), a finished favour +14.
All stat bonuses are ONE Arcade state (`folk_hearts`), rebuilt from the hearts; one-time rewards
are paid once (`got`), the morning post once a day.

**Talking** (E): opens the talk menu (a `GameMenu`, so the clock stands still): their line, the
hearts, the favour they are on, the gifts in your bag. Lines turn with hearts (3 tiers x 3),
season, weather (`GameState.get_weather()` guarded with `has_method`), how last night went, and
festivals. No randomness: `FolkDirector.pick_line()`.

**Favours** (personal requests, in the journal, not a second board): 3 per person, asked when you
talk to them (the 2nd needs 1 heart, the 3rd 3). Counting ones (`raider_ko`, `water`, `harvest`,
`plant`, `forage`, `sell`, `quest`, `fish`, `dodge`, and WILD's `creature`) finish by themselves;
deliveries (flowers, wood, `fiber`, `honey`, `stone`, `bug_shell`, `crystal`, `herb`) are handed
over in the talk menu. Reward: coins + friendship.

**The feud's story** (`data/folk/folk_story.gd`), six chapters:
1. *The Complaint*: a letter from the neighbor in the mailbox (day 2).
2. *Little Bluebell*: Granny (1 heart, day 3).
3. *The Daisy*: Sarge (2 hearts, day 5).
4. *The Jam*: Perry, a nervous blue villager who trades in secret (a letter on day 6 says where).
5. *The Punch Bowl*: Granny again (3 hearts, day 8, chapters 3 and 4): she trampled the moonbell
   herself, thirty years ago. She hands you her letter (`gift_invitation`).
6. *The Reply*: give the letter to Perry; from day 11 the neighbor writes back.
**Final Night**: with chapter 6 open, Granny joins the fight with her rolling pin (a tough red
guard in her colours + a banner). Without it, a taunt letter arrives that morning. Text plus one
ally, nothing else changes.

**The mailbox** by your house (`FOLK_MAILBOX_POS`): the flag goes up when there is mail; E reads
the letters one by one (story letters, festival invitations).

**Perry's crate** by the big tree at the east end of the road (from day 6, by day): blue jam for
8 flowers (a gift most people like), a crystal for 45 coins, and he BUYS Granny's scarves for 25
coins ("it's cold over there").

**Festival**: the last day of each season (days 3, 6, 9, 12), by day, at the meadow ground
(`FOLK_FESTIVAL_POS` = (120, 1150); the ribbon pole always stands there, the arch and the prize
table only on festival days). Everyone gathers, a banner and a letter announce it. One contest
each: spring = flowers harvested today, summer = fish caught, autumn = gifts given, winter = all
three weighted. Bronze / silver / gold (`FESTIVAL_TIERS`) pay 20 / 45 / 80 coins, gold also a
`gift_ribbon`. E at the prize table takes the prize for the tier reached SO FAR, once (claim
early or keep going); an unclaimed prize is paid at dusk.

**Journal** on `open_journal` (N): FOLK (hearts, likes found by giving, the latest heart reward),
FAVOURS, THE FEUD (chapters, hints for locked ones, letters you read). Read-only.

## Files
- `data/folk/folk_catalog.gd` (`FolkCatalog`), `data/folk/folk_story.gd` (`FolkStory`), `data/items/items_folk.gd`
- `scenes/folk/folk_director.gd` (`FolkDirector`, the `Main/Folk` slot, group `folk_director`)
- `scenes/folk/folk_person.gd` (`FolkPerson`, groups `folk_person` + `gift_target`)
- `scenes/folk/folk_places.gd` (`FolkPlaces`, the world slot: people, benches, mailbox, festival, Perry)
- `scenes/folk/ui/folk_talk_menu.gd`, `folk_journal.gd`, `folk_ui.gd`
- `tools/render_v11_folk.py`; art in `assets/sprites/characters/hd/folk_*.png`, `assets/sprites/folk/hd/`, `assets/sprites/folk/icons/`

## Contracts
- Provided: group `gift_target` + `receive_gift(item_id) -> bool` on the six `FolkPerson`s.
- `Events.progress_made`: `gift` (every gift), `friend` (someone reaches 3 hearts), `story` (a chapter opens).
- `Medals.bump`: `gifts_given`, `friends_made`, `story_chapters`.
- Items listed: `gift_blue_jam`, `gift_scarf`, `gift_ribbon`, `gift_invitation` (kind `gift`).
- Used (by id only, never required): `honey`, `snail_silk`, `beetle_milk`, `ladybug_egg`, `stone`,
  `ore`, `crystal`, `fiber`, `bug_shell`, `relic_*`, `fish`, `berry`, `herb`, `meal_*`, `fertilizer`,
  `bandage`, `bomb`, `gear_wood_shield`, `gear_crystal_charm`; progress kind `creature`.
- New signals (events.gd, FOLK marker): `folk_changed`, `folk_friendship_changed(id, hearts, points)`,
  `folk_gift_given(id, item, reaction)`, `folk_request_done(id, index)`, `folk_story_unlocked(chapter)`,
  `folk_letter_arrived(letter_id)`, `festival_started(season)`, `festival_ended(season, tier)`.
- GameState (FOLK marker): `get_folk_hearts_for(points)`, `get_folk_gift_points(reaction)`,
  `get_folk_ally_hp(best, final_night)`, `get_folk_dusk_heal(best)`, `is_festival_day(day)`.
- Saved in `GameState.get_extra(&"folk")` (keys in the header of `folk_director.gd`). No save version bump.
- Cues (audio.gd, FOLK marker, existing sounds): `folk_talk`, `folk_gift_loved`, `folk_gift_liked`,
  `folk_gift_bad`, `folk_heart`, `folk_letter`, `folk_mail`, `folk_story`, `folk_request`,
  `folk_festival`, `folk_prize`, `folk_ally`.

## Scripted runs
`FolkDirector.is_live()` is false while `Arcade.paused` unless `enabled_override = 1`. Off then:
the morning post, letters at dawn, festival days, Perry, the routines (everyone stays on their
bench), Sarge / Granny at night, Doc's house call. Talking, gifts, favours and the story work
always (they have no timer and no dice). The folk are hidden at night and while the tutorial runs
(mailbox too). Their talk area has interact priority 2.0, so plants, doors and stations win.
`weather_override` pins the weather for tests.

## Surgical edits
None outside my markers (game_config.gd, events.gd, game_state.gd, audio.gd `CUE_SOUNDS`) and the
two slot scenes (a script each).

## For the lead at the merge
- **`ItemCatalog.get_name(id)` does not work**: called on the class it resolves to
  `Object.get_name()` ("Expected 0 argument(s)" at runtime). I read the name through
  `ItemCatalog.get_item(id).name` instead (`FolkCatalog.item_name()`). Rename it in the groundwork
  (`get_item_name`?) and tell the other streams, or they will hit the same error.
- Run `python3 tools/i18n.py extract`: a lot of new text (all of `data/folk/*.gd`, the menus,
  the item names). The catalog strings are plain constants shown through `tr()`; the extractor
  scans `data/`, but check that the one-word and lowercase-start lines made it in.
- ARCHITECTURE: the eight signals above; the `folk` extras; canvas layer 5 for both menus.
- Positions I use (all non-solid, nothing in `Nav`): benches at (40,735), (700,792), (-315,906),
  (-840,745), (190,906), (-600,760); mailbox (545,912); festival ground around (120,1150) (pole at
  (56,1202), arch at (120,1088), table at (150,1164)); Perry at (1700,650). If CRAFT's yard or
  another stream's prop lands on one of them, move the constant (`FolkCatalog` `home` / GameConfig).
- If SKILL adds medals for `gifts_given`, `friends_made`, `story_chapters`: `friends_made` counts
  folk who reached 3 hearts (max 6 a run), `story_chapters` max 6 a run.
- Heart rewards hand out `bandage`, `stone`, `bug_shell`, `crystal`, `fiber`, `berry`, `herb` by id.
  If one of those ids does not exist after the merge, change the entry in `FolkCatalog` (the bag
  holds unknown ids without error, but they would show as raw ids).

## Left out / known gaps
- No shop discount as a heart reward (it would need a line in the shop's price function, which is
  not mine); Truffle pays coins and boosts quest / crate rewards instead.
- No recipe hints (I could not know CRAFT's recipes); nothing in the text promises one.
- The festival contest does not use `Main/Fun`'s target range.
- No pad button for `open_journal` yet (keyboard N only); the journal and the talk menu work with
  a pad once open (focus on open, LB / RB turn pages, B closes).
- Allies are a red guard `Helper` in the folk's colours (same fists / pistol as a guard); Sarge
  and Granny themselves stay indoors at night like everyone else.
- Co-op: player 2 can talk and give; friendship is shared. Versus: untested beyond `40_vs` passing.
- Endless runs: the story letters come once; festival letters come again every season.
- `last_night` (the "how did last night go" lines) is not saved: a loaded morning has no gossip.
- Folk do not react to raids or weather beyond their lines.

## Sounds wished for
A soft "mail flap", a page turn for letters, a little fanfare for a new heart, festival music.
