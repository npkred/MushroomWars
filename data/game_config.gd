class_name GameConfig
extends RefCounted
## ALL tunable gameplay numbers live in this file.
##
## Balancing the game = editing this file (and the upgrade .tres files in
## data/upgrades/). Never hard-code a number like "100 HP" inside a scene
## script; add a constant here instead and write down why in
## docs/BALANCING.md.

enum Team { RED, BLUE }
## What a mushroom helper does (BuildingData.job, Helper.job). MINION = the
## neighbor's helper: farms his plot by day, raids your house at night.
enum HelperJob { NONE, FARMER, WOODCUTTER, GUARD, MINION }

# --- Day / night ----------------------------------------------------------------
const DAY_LENGTH_SEC := 120.0
const NIGHT_LENGTH_SEC := 75.0
## Seconds of colour fade at dusk and dawn.
const TWILIGHT_SEC := 8.0
const DAY_TINT := Color(1, 1, 1)
## Darker than v0.4 so lanterns, windows and lamp posts glow (NightLight).
const NIGHT_TINT := Color(0.27, 0.3, 0.55)
## Warm orange mixed in halfway through dusk and dawn.
const DUSK_TINT := Color(1.0, 0.74, 0.58)
const BLOOD_MOON_TINT := Color(0.52, 0.22, 0.26)

# --- Economy --------------------------------------------------------------------
const START_COINS := 10
## Cost of ONE seed (one planting spot).
const SEED_COST := 1
const FLOWER_SELL_PRICE := 3
## Flowers from harvesting one spot (Bigger Harvest adds a chance of more).
const FLOWERS_PER_SPOT := 2
## Coins for flattening the neighbor's house during a night raid.
const RAID_REWARD_COINS := 25
## Coins for knocking out the neighbor.
const NEIGHBOR_KO_REWARD_COINS := 5

# --- Farming --------------------------------------------------------------------
## Seconds per growth stage (seeded -> sprout -> growing -> budding -> bloom).
const GROWTH_STAGE_SEC := 10.0
const GROWS_AT_NIGHT := false
## One watering lasts this many seconds of growth. A plant needs
## 4 x GROWTH_STAGE_SEC = 40 s of growth, so about 2 waterings.
const WATER_LASTS_SEC := 20.0

# --- Player (red mushroom) ------------------------------------------------------
const PLAYER_MAX_HP := 100
const PLAYER_SPEED := 240.0
## Weapon damage / speed / reach live in data/weapons/*.tres.
const PLAYER_RESPAWN_SEC := 4.0

# --- Houses ---------------------------------------------------------------------
const HOUSE_BASE_HP := 200
## Fraction of max HP your house repairs every dawn.
const HOUSE_DAWN_REPAIR_FRACTION := 0.25
const BLUE_HOUSE_BASE_HP := 150
const BLUE_HOUSE_HP_PER_DAY := 40

# --- Neighbor (blue mushroom) ---------------------------------------------------
const NEIGHBOR_BASE_HP := 60
const NEIGHBOR_HP_PER_NIGHT := 15
const NEIGHBOR_BASE_DAMAGE := 6
const NEIGHBOR_DAMAGE_PER_NIGHT := 2
const NEIGHBOR_SPEED := 160.0
const NEIGHBOR_ATTACK_COOLDOWN := 0.9
const NEIGHBOR_ATTACK_RANGE := 55.0
## Neighbor stops marching and chases you when you get this close.
const NEIGHBOR_AGGRO_RANGE := 200.0
const NEIGHBOR_RESPAWN_SEC := 12.0
## How often (s) the neighbor checks his farm for work during the day.
const NEIGHBOR_FARM_THINK_SEC := 1.5
## Time (s) he spends planting / watering / harvesting one spot.
const NEIGHBOR_FARM_ACTION_SEC := 1.0

# --- Interiors --------------------------------------------------------------------
## Seconds to fade to black (and back) when going through a door.
const DOOR_FADE_SEC := 0.25
## Light inside rooms (instead of the night tint).
const INTERIOR_TINT := Color(1.0, 0.96, 0.88)
## Coins in the neighbor's chest, looted once per night.
const CHEST_LOOT_BASE := 10
const CHEST_LOOT_PER_NIGHT := 5

# --- Farming feel ----------------------------------------------------------------
## Seconds the player is busy doing a farm/chop action (shows the tool animation).
const WATERING_SEC := 0.45
const PLANT_SEC := 0.2
const HARVEST_SEC := 0.25
const CHOP_SEC := 0.3
## Holding E repeats the action on the next spot/tree after this many seconds.
const INTERACT_REPEAT_SEC := 0.12
## Water meters show on the spots of plots the player is this close to.
const SPOT_DETAILS_RANGE := 260.0

# --- Trees / wood -----------------------------------------------------------------
const CHOPS_PER_TREE := 4
const WOOD_PER_TREE := 4
## Felled trees grow back at dawn after this many days.
const TREE_REGROW_DAYS := 1

# --- Helpers (your mushroom villagers and the neighbor's minions) ----------------
const HELPER_SPEED := 150.0
## Seconds a farmhand / the neighbor's minion spends on one farm spot.
const HELPER_WORK_SEC := 1.2
## Seconds between a woodcutter's chops.
const HELPER_CHOP_SEC := 1.0
## Seconds before a knocked-out helper comes back home.
const HELPER_RESPAWN_SEC := 20.0
const HELPER_WORKER_HP := 40
const GUARD_HP := 70
const GUARD_DAMAGE := 8
const GUARD_ATTACK_COOLDOWN := 1.0
## Guards attack enemies this close to their post (next to your house).
const GUARD_AGGRO_RANGE := 260.0
const HELPER_ATTACK_RANGE := 45.0
## The neighbor's minions.
const MINION_BASE_HP := 40
const MINION_HP_PER_NIGHT := 8
const MINION_BASE_DAMAGE := 3
const MINION_DAMAGE_PER_NIGHT := 1
const MINION_ATTACK_COOLDOWN := 1.1
const MINION_AGGRO_RANGE := 160.0
const MINION_KO_REWARD_COINS := 3
## He hires one helper for each one you have (decided at dawn), and at least
## one every NEIGHBOR_HIRE_EVERY_DAYS days anyway, up to NEIGHBOR_MAX_HELPERS.
const NEIGHBOR_HIRE_EVERY_DAYS := 3
const NEIGHBOR_MAX_HELPERS := 3

# --- Camera / display -------------------------------------------------------------
## 2.0 = everything drawn twice as big; the camera follows the player.
const CAMERA_ZOOM := 2.0
const CAMERA_SMOOTHING_SPEED := 6.0

# --- World ----------------------------------------------------------------------
## The outdoor world. The original sketch is x 0..1920; v0.4 added the
## "homestead" west of the shop (x -1440..0: extra fields, trees, village).
const WORLD_RECT := Rect2(-1440, 0, 3360, 1080)
## Rectangle characters can walk in outdoors. Rooms have their own walk_rect (Interior).
const WALK_AREA := Rect2(-1410, 500, 3300, 390)

# --- Combat feel (v0.5) -----------------------------------------------------------
## Dodge roll (Shift / K): a quick dash you can't be hurt during.
const DODGE_SPEED := 640.0
const DODGE_SEC := 0.22
const DODGE_COOLDOWN := 0.55
## Invulnerable this long from the start of a roll (a bit longer than the roll).
const DODGE_IFRAMES_SEC := 0.32
## Chance per swing / arrow to deal CRIT_MULTIPLIER damage.
const CRIT_CHANCE := 0.15
const CRIT_MULTIPLIER := 2.0
## Push (pixels/s) a hit gives; it fades out quickly (KNOCKBACK_DECAY per second).
const KNOCKBACK := 260.0
const CRIT_KNOCKBACK := 520.0
const KNOCKBACK_DECAY := 9.0
## How hard enemies push YOU when they hit.
const PLAYER_KNOCKBACK := 200.0
## Enemies lean back this long before a hit lands (a tell: roll away!).
## A crit interrupts the wind-up.
const NEIGHBOR_WINDUP_SEC := 0.32
const MINION_WINDUP_SEC := 0.4
## A wound-up hit still lands if the target is within range x this.
const WINDUP_REACH_MULT := 1.35
## Hits closer together than this keep your combo going.
const COMBO_WINDOW_SEC := 2.5
## Every COMBO_COIN_EVERY hits in one combo pays COMBO_COINS.
const COMBO_COIN_EVERY := 5
const COMBO_COINS := 2

# --- Golden flowers (v0.5) ----------------------------------------------------------
## Chance that one of YOUR plants blooms golden. Harvesting it pays extra coins.
const GOLDEN_FLOWER_CHANCE := 0.12
const GOLDEN_FLOWER_COINS := 15

# --- Daily goals & night report (v0.5) ------------------------------------------------
## Goals offered each morning (definitions: data/goals/goal_catalog.gd).
const GOALS_PER_DAY := 3
## Extra coins for finishing ALL of a day's goals.
const GOAL_SWEEP_BONUS := 15
const GOAL_SWEEP_BONUS_PER_DAY := 5
## Coins per star in the dawn night report (stars: survived / house held / fought back).
const NIGHT_STAR_COINS := 5
const NIGHT_STAR_COINS_PER_NIGHT := 2
## "House held" star: the house lost less than this fraction of its max HP.
const NIGHT_STAR_MAX_HOUSE_LOSS := 0.4

# --- Blood moon (v0.5) ----------------------------------------------------------------
## Every Nth night the moon turns red: tougher enemies, double rewards.
const BLOOD_MOON_EVERY := 5
const BLOOD_MOON_ENEMY_HP_MULT := 1.4
const BLOOD_MOON_ENEMY_DAMAGE_MULT := 1.3
const BLOOD_MOON_REWARD_MULT := 2

# --- Saving ---------------------------------------------------------------------
const SAVE_PATH := "user://savegame.json"
## Bump when the save format changes; handle the old one in SaveManager._migrate().
const SAVE_VERSION := 6


# =============================================================================
# v0.6 (swarm build). Each stream adds its numbers ONLY below its own marker
# line (keeps parallel merges clean). See docs/swarm/BRIEF.md.
# =============================================================================

## Core (shared): stat modifiers, XP curve, pickups.
## Attacks can't get faster than this, whatever perks you stack.
const MIN_ATTACK_COOLDOWN := 0.12
## Pickups within this many px fly to the player (perks can grow it).
const MAGNET_RADIUS := 90.0
## XP needed for level 2; each level needs XP_GROWTH times more.
const XP_BASE := 100
const XP_GROWTH := 1.35

# --- v0.6 [B1 ARCADE] score, multiplier, XP sources, perks: add below ---
const _B1_ARCADE_SECTION := true

# --- v0.6 [B2 META] medals, menus, results: add below ---
const _B2_META_SECTION := true

# --- v0.6 [B3 MAYHEM] KO launch, loot, power-ups, boss: add below ---
const _B3_MAYHEM_SECTION := true

# --- v0.6 [A1 CHARACTERS] add below ---
const _A1_CHARACTERS_SECTION := true

# --- v0.6 [A2 BUILDINGS] add below ---
const _A2_BUILDINGS_SECTION := true

# --- v0.6 [A3 FARM+INTERIORS] add below ---
const _A3_FARM_SECTION := true

# --- v0.6 [A4 WORLD] terrain, sky, light: add below ---
const _A4_WORLD_SECTION := true
## World tint (Main/NightTint, see WorldMood.tint()): a warm sunny day, a
## golden glow mixed in halfway through dusk and dawn, a moonlit blue night
## and a red blood moon. Replaces DAY/NIGHT/DUSK/BLOOD_MOON_TINT above.
const GRADE_DAY_TINT := Color(1.0, 0.985, 0.95)
const GRADE_DUSK_TINT := Color(1.0, 0.76, 0.56)
const GRADE_NIGHT_TINT := Color(0.29, 0.34, 0.6)
const GRADE_BLOOD_TINT := Color(0.56, 0.22, 0.25)
## Colour grading + glow (WorldEnvironment made by ScreenFx), per mood:
## Vector4(saturation, contrast, glow_intensity, glow_threshold).
const GRADE_DAY := Vector4(1.12, 1.05, 0.35, 0.9)
const GRADE_DUSK := Vector4(1.2, 1.07, 0.7, 0.72)
const GRADE_NIGHT := Vector4(0.86, 1.08, 0.9, 0.5)
const GRADE_BLOOD := Vector4(1.15, 1.12, 0.9, 0.5)
const GRADE_INDOORS := Vector4(1.06, 1.04, 0.35, 0.85)

# --- v0.6 [B4 AUDIO] add below ---
const _B4_AUDIO_SECTION := true

