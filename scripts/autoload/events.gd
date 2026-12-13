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
## Big comic callout text ("SPLAT!", "OWNED!"). style: &"hit", &"crit", &"ko", &"epic", &"troll".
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
