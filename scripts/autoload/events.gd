extends Node
## Global signal bus (autoload name: Events).
##
## Any script can emit or listen to these signals without needing a reference
## to the other node. This keeps scenes decoupled: e.g. the HUD never needs to
## know where the Player lives in the tree.
##
## RULE: when you add a signal here, also add it to the table in
## docs/ARCHITECTURE.md so nobody forgets what it is for.

# --- Economy -----------------------------------------------------------------
signal coins_changed(new_amount: int)
signal flowers_changed(new_amount: int)
signal upgrade_purchased(upgrade_id: StringName, new_level: int)
signal weapon_purchased(weapon_id: StringName)
signal weapon_equipped(weapon_id: StringName)
signal wood_changed(new_amount: int)

# --- Village / helpers -------------------------------------------------------
## A build site was clicked: open the build menu for it.
signal open_build_menu_requested(site_id: String)
signal building_built(site_id: String, building_id: StringName)
## A helper moved in (team = GameConfig.Team, job = GameConfig.HelperJob).
signal helper_hired(team: int, job: int)

# --- Progress, goals & combat feedback (v0.5) ---------------------------------
## Something counted toward daily goals happened (kinds: data/goals/goal_catalog.gd).
signal progress_made(kind: StringName, amount: int)
## One of YOUR attacks (swing or arrow) hit something. Progress counts combos.
signal player_hit_landed(target: Node, damage: int, crit: bool)
## The player got hurt (after dodges/i-frames).
signal player_hurt(amount: int)
## An attack hit you while you were rolling (no damage).
signal player_dodged
## Combo counter changed (0 = the combo ended).
signal combo_changed(count: int)
signal goals_changed
signal goal_completed(text: String, reward: int)
## Every goal of the day is done: bonus coins paid.
signal goals_swept(bonus: int)
## Dawn after a night: {night, stars: [bool x3], coins, damage, kos, best_combo, blood_moon, ...}
signal night_report_ready(report: Dictionary)
## A golden flower was harvested at `position` (world) for bonus coins.
signal golden_flower_harvested(position: Vector2, coins: int)

# --- Day / night cycle ---------------------------------------------------------
signal day_started(day_number: int)
signal night_started(day_number: int)
signal phase_time_changed(time_left: float, phase_length: float)

# --- Combat ------------------------------------------------------------------
signal player_health_changed(current: int, maximum: int)
signal player_knocked_out
signal player_respawned
signal house_health_changed(team: int, current: int, maximum: int)
signal house_destroyed(team: int)
signal neighbor_knocked_out

# --- Doors / interiors --------------------------------------------------------
## Ask Main to move the player (with a fade). interior = null means the overworld.
signal travel_requested(destination: Vector2, interior: Node)
## The player arrived somewhere. interior = null means the overworld.
signal area_changed(interior: Node)

# --- UI ----------------------------------------------------------------------
signal show_message(text: String)
signal interact_prompt_changed(text: String) ## Empty string hides the prompt.
signal open_shop_requested
signal game_over(reason: String)

# --- Saving ------------------------------------------------------------------
signal game_saved
signal game_loaded

# --- v0.6 contracts (swarm build; see docs/swarm/BRIEF.md) ----------------------
## Arcade (score / XP / perks). Emitted by the Arcade autoload unless noted.
signal score_changed(score: int, multiplier: float)
## A score pop for floating text: `points` earned at `world_position` because of `reason`.
signal score_popped(points: int, world_position: Vector2, reason: StringName)
signal xp_changed(xp: int, xp_to_next: int, level: int)
signal level_up(level: int)
## Arcade asks the UI to show perk cards. `choices` = Array of perk ids (StringName).
signal perk_choice_requested(choices: Array)
## The player picked a perk (UI -> Arcade.choose_perk() emits this after applying it).
signal perk_chosen(perk_id: StringName)
## Stat modifiers changed (perk picked, buff started/ended): re-read derived stats.
signal stats_changed
## Big comic callout text ("SPLAT!", "BONK!"). style: &"hit", &"crit", &"ko", &"epic", &"troll".
signal callout(text: String, style: StringName)
## A timed buff started or ended (seconds_left 0 = ended). Emitted by Arcade.add_buff().
signal buff_changed(buff_id: StringName, seconds_left: float)
## Game over summary {score, high_score, new_high_score, level, day, kos, ...} (Arcade).
signal game_results_ready(results: Dictionary)

## Medals autoload.
signal medal_unlocked(medal_id: StringName)

## World events (emitted by gameplay; consumed by Mayhem, Arcade, Medals, Audio).
## An enemy was knocked out. kind: &"neighbor", &"minion", &"boss". by_player = your hit did it.
signal enemy_knocked_out(enemy: Node, world_position: Vector2, kind: StringName)
## Coins were paid out at a spot in the world (KO, raid, chest, golden flower):
## purely visual (GameState already added them) -> coins fly to the HUD.
signal coin_burst(world_position: Vector2, amount: int)
signal powerup_collected(powerup_id: StringName)
signal boss_spawned(boss: Node)
signal boss_health_changed(current: int, maximum: int)
signal boss_defeated

## [B3 MAYHEM] A spectacle beat for sounds/effects (hook it in audio.gd). kinds:
## &"ko_launch", &"ko_bounce", &"ko_poof", &"coin_land", &"powerup_drop", &"powerup_expire",
## &"spore_bomb", &"boss_hulk", &"boss_step", &"boss_swipe", &"slam_windup", &"slam",
## &"charge_windup", &"charge", &"boss_dazed", &"summon", &"enrage", &"boss_ko".
signal mayhem_cue(kind: StringName, world_position: Vector2)

# --- v0.7 contracts (second swarm; see docs/swarm/BRIEF_v07.md) ----------------
## Guns. A gun (player, villager, turret or raider) fired. team = GameConfig.Team.
## weapon_id = WeaponData id (&"pistol"...) or a turret/raider gun id (&"turret_mg"...).
signal gun_fired(weapon_id: StringName, world_position: Vector2, team: int)
## A bullet stopped: surface &"flesh" (a character), &"wood" (building), &"ground" (max range),
## &"shield" (blocked). Purely for effects and sounds.
signal bullet_impact(world_position: Vector2, surface: StringName)
## Something blew up (rocket, bomber, mortar, barrel): radius in px. For effects/sounds.
signal explosion(world_position: Vector2, radius: float, team: int)
## The player's ammo changed. reloading = a reload is in progress (UI shows a bar).
signal ammo_changed(weapon_id: StringName, in_magazine: int, magazine_size: int, reloading: bool)
## A reload started (seconds) / finished.
signal reload_started(weapon_id: StringName, seconds: float)
signal reload_finished(weapon_id: StringName)

## Village. The village level (GameState.village_level). upgraded = true only when the
## Town Hall was just upgraded (celebrate!); false = state sync (new game, load).
signal village_level_changed(level: int, upgraded: bool)
## A building on a site got a new level (GameState.building_levels).
signal building_upgraded(site_id: String, level: int)
## A village building's HP changed / it was wrecked (stops working) / repaired at dawn.
signal building_health_changed(site_id: String, current: int, maximum: int)
signal building_wrecked(site_id: String)
signal building_repaired(site_id: String)
## Villager count changed (team RED = yours, BLUE = the neighbor's).
signal population_changed(team: int, count: int, capacity: int)
## The neighbor's village grew (his own village level).
signal blue_village_level_changed(level: int)
## Ask the UI to open the Town Hall / village menu.
signal open_town_menu_requested

## Night raid waves (G2). wave = 1-based index, total = waves tonight.
signal wave_started(wave: int, total: int, enemy_count: int)
signal wave_cleared(wave: int, total: int)
## Every wave of tonight is beaten (bonus paid).
signal all_waves_cleared(night: int, bonus: int)

## Fun (F1): supply crates, the loot goblin, the target range.
## kind: &"supply_drop", &"loot_goblin", &"range_round"...; started/ended for UI and sounds.
signal fun_event_started(kind: StringName, world_position: Vector2)
signal fun_event_ended(kind: StringName, success: bool)

## UI / menus.
## Any full-screen menu opened (true) or closed (false): the player must not
## shoot or swing while one is open (mouse clicks belong to the menu).
signal menu_visibility_changed(menu_open: bool)

## Generic sound/effect cue for v0.7 streams (like mayhem_cue). Kinds are listed
## in docs/swarm/BRIEF_v07.md; audio.gd maps them to sounds.
signal sfx_cue(kind: StringName, world_position: Vector2)

# --- v0.8 [DUEL] signals: add below ---
## The difficulty setting changed (GameConfig.Difficulty; GameState.set_difficulty()).
signal difficulty_changed(difficulty: int)
## You started a melee swing, BEFORE it lands: world_position = your feet, direction =
## your aim, reach = the weapon's reach. The neighbor may dodge-roll out of it.
signal player_swing_started(world_position: Vector2, direction: Vector2, reach: float)
## The neighbor used a duel tactic (for effects, medals, tests). kind: &"dodge",
## &"combo", &"lunge_windup", &"lunge", &"strafe", &"bomb_throw", &"bomb_blast", &"rage".
signal neighbor_tactic(kind: StringName, world_position: Vector2)

# --- v0.8 [JOBS] signals: add below ---
## How many villagers farm / chop wood by day changed (the rest are free).
signal villager_jobs_changed(farmers: int, woodcutters: int)

# --- v0.9 [CORE] signals (lead groundwork) ---
## GameState.session_mode changed (&"solo", &"coop", &"versus").
signal session_mode_changed(mode: StringName)
## A local player joined (player 2 pressed START on a free pad) or left.
signal local_player_joined(player: int, device: int)
signal local_player_left(player: int)
## The last input of a player came from a gamepad (true) or keyboard/mouse (false):
## swap button prompts (Controls.prompt()).
signal input_device_changed(player: int, is_pad: bool)

# --- v0.9 [ID] signals: add below ---

# --- v0.9 [RUN] signals: add below ---
## The run changed (new run, loaded run, a strike, won, endless): badges re-read GameState.
signal run_changed
## His house fell on a new night: `strikes` so far (GameState.run_strikes), on `night`.
signal run_strike(strikes: int, night: int)
## The feud is won. how: &"final_night" (dawn after the Final Night, Town Hall standing)
## or &"strikes" (his house flattened on RUN_STRIKES_TO_WIN nights). The tree is paused;
## MetaOverlay shows the victory results (KEEP PLAYING = endless, or title).
signal run_won(how: StringName)
## The player chose KEEP PLAYING after a win (GameState.run_endless is true now).
signal run_endless_started
## Legacy points or unlocks changed (Legacy autoload): title/legacy screens refresh.
signal legacy_changed(points: int)

# --- v0.9 [VS] signals: add below ---
## Player 2 (the co-op buddy) was knocked out / is back. Player 1 keeps
## player_knocked_out / player_respawned (score, medals); these are only for player 2.
signal local_player_downed(player: int)
signal local_player_respawned(player: int)
## Player 2's health (the buddy in co-op, the neighbor in versus): P2 HUD.
signal p2_health_changed(current: int, maximum: int)
## Versus tally: player 1's KOs on the neighbor and player 2's points.
signal versus_score_changed(p1_points: int, p2_points: int)
## The two-player split screen turned on / off.
signal split_screen_changed(on: bool)

# --- v0.9 [ONB] signals: add below ---
## The guided tutorial (Main/Tutorial) moved to a step; step &"" = no step (between
## steps or ended). index is 1-based of total.
signal tutorial_step_changed(step: StringName, index: int, total: int)
## The tutorial ended for good (skipped = the player skipped it, or turned hints off).
signal tutorial_finished(skipped: bool)
## A first-time hint showed (once per profile; ids in Tutorial.HINTS, settings.cfg [hints]).
signal first_hint_shown(hint_id: StringName)
## HUD reveal (new game with the tutorial): the HUD hides its late parts now...
signal hud_reveal_started
## ...and shows one when asked (part ids in HudReveal.PARTS, &"all" = everything)...
signal hud_reveal_requested(part: StringName)
## ...emitting this when a part pops in.
signal hud_part_revealed(part: StringName)
## A big centred banner, queued with the HUD's own DAY / NIGHT banners (one at a time).
signal banner_requested(title: String, subtitle: String, color: Color)
## The "Tutorial hints" setting was switched (settings panel; Onboarding.set_enabled()).
signal onboarding_setting_changed(enabled: bool)

# --- v0.9 [PAD] signals: add below ---
## Key bindings or controller options changed (settings): redraw button prompts.
signal controls_changed

# --- v0.9 [SHIP] signals: add below ---
## A demo build reached its end (the dawn after GameConfig.DEMO_LAST_NIGHT): the
## "thanks for playing" screen is up. nights = nights survived.
signal demo_ended(nights: int)


# --- v0.9 [LOC] languages ---
## The game language changed (Loc.set_language): rebuild text made in code.
signal language_changed(code: String)


# --- v0.10 [CORE] signals (lead groundwork; see docs/swarm/BRIEF_v10.md) ---
## Something solid appeared, moved or went away (a placed wall, a built or wrecked
## building): Nav rebuilds its grid. Emit it; never poke Nav's insides.
signal nav_changed
## A crop spot was stomped flat (CropSpot.trample) or picked by a thief (steal_bloom).
signal crop_trampled(world_position: Vector2, team: int)
signal crop_stolen(world_position: Vector2, team: int, amount: int)

# --- v0.10 [FARM] signals: add below ---
## The watering can's water changed: pours left and how many it holds.
signal can_water_changed(water: int, capacity: int)
## The seed the player plants next changed (a FlowerCatalog id).
signal seed_selected(kind: StringName)
## A sprinkler (the building on `site_id`) watered `count` thirsty spots.
signal sprinkler_watered(site_id: String, count: int)

# --- v0.10 [DAY] signals: add below ---
## A catch came out of the pond (the coins are already paid). kind = a GameConfig.FISH_KINDS
## key (fish, &"boot" or &"treasure"); big = struck in the gold zone of the timing bar.
signal fish_caught(kind: StringName, coins: int, big: bool, world_position: Vector2)
## The fishing mini-game moved on: &"cast", &"wait", &"bite", &"catch", &"miss" or &"idle".
signal fishing_changed(phase: StringName)
## A forage spot was picked (kind = a GameConfig.FORAGE_KINDS key) by `by` (player or buddy).
signal forage_picked(kind: StringName, world_position: Vector2, by: Node)
## Today's forage spots were placed (at dawn, on load, when the tutorial ends).
signal forage_rolled(count: int)

# --- v0.10 [HOME] signals: add below ---
## You bought a furniture piece from the catalog (FurnitureCatalog id).
signal furniture_bought(furniture_id: StringName)
## The home changed: a piece was bought or sold, or flowers went in or out of the chest
## (GameState.get_extra(&"home")). The room and its menus re-read it.
signal home_changed

# --- v0.10 [RAID] signals: add below ---
## Tonight's field raid begins: his minions (thieves, stompers) or raiders head for your
## fields. Sent once per night, with the warning message. thieves = sneaking minions planned.
signal field_raid_warned(night: int, thieves: int)
## A thief, stomper or field raider was knocked out on the job (flowers = what he dropped).
signal field_thief_stopped(world_position: Vector2, flowers: int)
## A thief got away with `amount` of your flowers (home, or still out at dawn).
signal field_loot_lost(amount: int)
## A dropped flower bundle was picked back up.
signal field_loot_recovered(amount: int, world_position: Vector2)
## One of the neighbor's buildings (building_id = its node name under BlueCamp; kind
## &"hut" or &"sentry") lost health / was wrecked / stands again.
signal blue_building_health_changed(building_id: String, current: int, maximum: int)
signal blue_building_wrecked(building_id: String, kind: StringName, world_position: Vector2)
signal blue_building_rebuilt(building_id: String, kind: StringName)

# --- v0.10 [RIVAL] signals: add below ---
## The neighbor spent his own coins at dawn (GameState.rival_buy): which upgrade
## (a key of GameConfig.RIVAL_UPGRADES) and its new level. Main/Rival tells the player.
signal rival_upgrade_bought(upgrade_id: StringName, level: int)
## A beat of one of the neighbor's schemes (NeighborSchemes / Main/Rival), for fx, tests
## and other streams. kind: &"trample_trip" (he sets off for your fields),
## &"trample_windup" (the hop over a plant: the tell), &"trample" (a plant is flat),
## &"trample_over", &"door_knock" (he bangs on the door of the room you are in),
## &"door_burst" (he is inside), &"door_leave" (back outdoors), &"lurk" (he hides in his
## house), &"lurk_over" (he came out again), &"ambush_tell" (the table rattles),
## &"ambush" (he pounces), &"ambush_won" (you knocked him out in that fight),
## &"snack_start" / &"snack" (his Flower Snack trick: munching / healed),
## &"twin_bomb" (the second spore bomb of his Twin Bombs trick), &"thugs" (hired thugs
## arrived at nightfall), &"farm_harvest" (he picked a bloom on his own plot),
## &"purse_lost" (a KO at night made him drop coins).
signal rival_scheme(kind: StringName, world_position: Vector2)

# --- v0.10 [ARMS] signals: add below ---
## Build mode (B) went on or off for player 1 (the HUD bar, the ghost).
signal build_mode_changed(active: bool)
## A build-mode piece (kind: &"wall", &"spike_trap", &"sticky_trap", &"mine") was placed /
## went away (picked up, blown up). The saved list changed either way.
signal arms_piece_placed(kind: StringName, world_position: Vector2)
signal arms_piece_removed(kind: StringName, world_position: Vector2)
## A trap or mine went off on an enemy.
signal trap_sprung(kind: StringName, world_position: Vector2)

# --- v0.10 [TOWN] signals: add below ---
## The quest boards changed: offers rolled at dawn, a quest accepted / dropped / counted / done.
signal quests_changed
## A quest was finished and paid. reward = {"coins": n} / {"wood": n} / {"trinket": id}.
signal quest_completed(text: String, reward: Dictionary)
## Something was bought in town (&"repair_kit", &"guard", &"fertilizer", &"stew", &"fortune").
signal town_purchase(id: StringName)
## The town's state changed in another way (a tinker ware was used up, trinkets, the market day).
signal town_changed

# --- v0.10 [SAVE] signals: add below ---

# --- v0.10 [PATH] signals: add below ---

# --- v0.11 [CORE] signals (lead groundwork; docs/swarm/BRIEF_v11.md) ---
## The bag changed: `count` of item `id` is what is left now.
signal items_changed(id: StringName, count: int)

# --- v0.11 [SEASON] signals: add below ---
## Today's weather is known (every dawn, and once after a load / new game): clear, rain,
## storm, heat, snow, fog. Ask GameState.get_weather() any time.
signal weather_changed(kind: StringName)
## A new season began (dawn of its first day; also once after a load / new game).
signal season_changed(season: StringName)
## Lightning: a strike is coming at `world_position` (the tell) / it hit there.
signal lightning_warned(world_position: Vector2, radius: float)
signal lightning_struck(world_position: Vector2, radius: float)

# --- v0.11 [SKILL] signals: add below ---
## A skill earned xp (GameState.get_skill_xp(skill) is the new total).
signal skill_xp_gained(skill: StringName, amount: int)
## A skill reached a new level (2..GameConfig.SKILL_MAX_LEVEL).
signal skill_level_up(skill: StringName, level: int)
## A technique was picked (SkillCatalog.TECHNIQUES id); kept for the run.
signal technique_chosen(skill: StringName, technique_id: StringName)
## Skill levels, picks or pending choices changed (new game and load too): redraw.
signal skills_changed

# --- v0.11 [CRAFT] signals: add below ---
## A recipe was made `count` times at a station (scenes/craft/craft_director.gd).
signal recipe_crafted(recipe_id: StringName, count: int)
## A bag item was used (eaten, thrown, placed...).
signal item_used(item_id: StringName)
## The active meal changed (&"" = it wore off); `seconds` it still lasts.
signal meal_changed(item_id: StringName, seconds: float)
## A craft station was upgraded to `tier`.
signal craft_station_upgraded(station: StringName, tier: int)

# --- v0.11 [WILD] signals: add below ---

## A rock, vein or reed clump was mined out / cut (kind: stone, ore, crystal, fiber).
signal wild_node_mined(kind: StringName, world_position: Vector2)
## A wild creature was knocked out (kind: puff, beetle, slug, stalker, guardian).
signal creature_beaten(kind: StringName, world_position: Vector2)
## The player arrived on a mine floor (1..5); `deepest` = a new record for this run.
signal mine_floor_entered(floor_number: int, deepest: bool)
## A relic came out of the ground (or off the guardian).
signal relic_found(item_id: StringName, world_position: Vector2)

# --- v0.11 [GEAR] signals: add below ---
## Equipment changed (a piece put on / taken off / upgraded): slot &"" = everything (a load).
signal gear_changed(slot: StringName)
## A piece of gear fell on the ground / was picked up (rarity = GameConfig.GEAR_RARITIES).
signal gear_dropped(item_id: StringName, world_position: Vector2, rarity: StringName)
signal gear_picked_up(item_id: StringName, rarity: StringName)
## Open the bag screen. forge = at the tinkerer's (cheaper upgrades).
signal open_bag_requested(forge: bool)

# --- v0.11 [FOLK] signals: add below ---

## Anything in the folk state changed (hearts, requests, letters, story): journal, mailbox flag.
signal folk_changed
## Someone's friendship moved (hearts 0..5).
signal folk_friendship_changed(folk_id: StringName, hearts: int, points: int)
## A gift was handed over; reaction = loved / liked / neutral / disliked.
signal folk_gift_given(folk_id: StringName, item_id: StringName, reaction: StringName)
signal folk_request_done(folk_id: StringName, index: int)
## A chapter of the feud's story opened (1..6).
signal folk_story_unlocked(chapter: int)
signal folk_letter_arrived(letter_id: StringName)
## A festival day began / its contest was judged (tier 0 nothing .. 3 gold).
signal festival_started(season: StringName)
signal festival_ended(season: StringName, tier: int)

# --- v0.11 [RANCH] signals: add below ---

## The ranch changed (pen built, an animal bought / born / stolen, fed, petted, a dawn).
signal ranch_changed
## You collected `amount` of product `item` from an animal at `world_position`.
signal ranch_product_collected(item: StringName, amount: int, world_position: Vector2)
## You petted an animal (kind: bee, ladybug, snail, beetle).
signal ranch_animal_petted(kind: StringName, world_position: Vector2)
## A rustler is coming for the pen tonight (once a night, when he appears).
signal ranch_rustler_warned(night: int)
## A rustler carried the animal off the map (`saved` = false) or you got it back (`saved` = true).
signal ranch_animal_rustled(kind: StringName, saved: bool)


