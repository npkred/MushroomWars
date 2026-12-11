class_name GameConfig
extends RefCounted
## ALL tunable gameplay numbers live in this file.
##
## Balancing the game = editing this file (and the upgrade .tres files in
## data/upgrades/). Never hard-code a number like "100 HP" inside a scene
## script; add a constant here instead and write down why in
## docs/BALANCING.md.

enum Team { RED, BLUE }

# --- Day / night ----------------------------------------------------------------
const DAY_LENGTH_SEC := 120.0
const NIGHT_LENGTH_SEC := 75.0
## Seconds of colour fade at dusk and dawn.
const TWILIGHT_SEC := 8.0
const DAY_TINT := Color(1, 1, 1)
const NIGHT_TINT := Color(0.32, 0.36, 0.62)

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

# --- Camera / display -------------------------------------------------------------
## 2.0 = everything drawn twice as big; the camera follows the player.
const CAMERA_ZOOM := 2.0
const CAMERA_SMOOTHING_SPEED := 6.0

# --- World ----------------------------------------------------------------------
const WORLD_SIZE := Vector2(1920, 1080)
## Rectangle characters can walk in outdoors (pixels, 1920x1080 world).
## Rooms have their own walk_rect (Interior).
const WALK_AREA := Rect2(30, 560, 1860, 330)

# --- Saving ---------------------------------------------------------------------
const SAVE_PATH := "user://savegame.json"
## Bump when the save format changes; handle the old one in SaveManager._migrate().
const SAVE_VERSION := 3
