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
