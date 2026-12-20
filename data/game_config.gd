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
## v0.7: shorter days and nights (were 120 / 75 s), so the loop comes round faster.
const DAY_LENGTH_SEC := 150.0  # v0.13: was 70; days felt rushed
const NIGHT_LENGTH_SEC := 60.0  # v0.13: was 50
## Seconds of colour fade at dusk and dawn.
const TWILIGHT_SEC := 6.0
## World tints per time of day: see GRADE_*_TINT (A4 world section).

# --- Economy --------------------------------------------------------------------
const START_COINS := 60
## Cost of ONE seed (one planting spot).
const SEED_COST := 1
const FLOWER_SELL_PRICE := 5
## Flowers from harvesting one spot (Bigger Harvest adds a chance of more).
const FLOWERS_PER_SPOT := 2
## Coins for flattening the neighbor's house during a night raid.
const RAID_REWARD_COINS := 60
## Coins for knocking out the neighbor.
const NEIGHBOR_KO_REWARD_COINS := 15  # v0.8: was 12 (he fights harder now)

# --- Farming --------------------------------------------------------------------
## Seconds per growth stage (seeded -> sprout -> growing -> budding -> bloom).
const GROWTH_STAGE_SEC := 5.0
const GROWS_AT_NIGHT := false
## One watering lasts this many seconds of growth. A plant needs
## 4 x GROWTH_STAGE_SEC = 20 s of growth, so about 2 waterings.
const WATER_LASTS_SEC := 10.0
## v0.13.1: every flower kind's stage and watering seconds are multiplied by this (days went
## from 70 s to 150 s). Kinds that only grow at night use FARM_PACE_NIGHT (nights: 50 s -> 60 s).
const FARM_PACE := 2.0
const FARM_PACE_NIGHT := 1.2

# --- Player (red mushroom) ------------------------------------------------------
const PLAYER_MAX_HP := 100
const PLAYER_SPEED := 240.0
## Weapon damage / speed / reach live in data/weapons/*.tres.
const PLAYER_RESPAWN_SEC := 3.0

# --- Houses ---------------------------------------------------------------------
const HOUSE_BASE_HP := 300  # v0.7: was 200 (raiders join the neighbor at night)
## Fraction of max HP your house repairs every dawn.
const HOUSE_DAWN_REPAIR_FRACTION := 0.25
const BLUE_HOUSE_BASE_HP := 150
const BLUE_HOUSE_HP_PER_DAY := 40

# --- Neighbor (blue mushroom) ---------------------------------------------------
const NEIGHBOR_BASE_HP := 80  # v0.8: was 60
const NEIGHBOR_HP_PER_NIGHT := 20  # v0.8: was 15
const NEIGHBOR_BASE_DAMAGE := 7  # v0.8: was 6
const NEIGHBOR_DAMAGE_PER_NIGHT := 2
const NEIGHBOR_SPEED := 172.0  # v0.8: was 160
const NEIGHBOR_ATTACK_COOLDOWN := 0.8  # v0.8: was 0.9
const NEIGHBOR_ATTACK_RANGE := 55.0
## Neighbor stops marching and chases you when you get this close.
const NEIGHBOR_AGGRO_RANGE := 260.0  # v0.8: was 200
const NEIGHBOR_RESPAWN_SEC := 7.0  # v0.8: was 9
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
const CHEST_LOOT_BASE := 25
const CHEST_LOOT_PER_NIGHT := 10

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
const CHOPS_PER_TREE := 3
const WOOD_PER_TREE := 6
## Felled trees grow back at dawn after this many days.
const TREE_REGROW_DAYS := 1

# --- Helpers (your mushroom villagers and the neighbor's minions) ----------------
const HELPER_SPEED := 150.0
## Seconds a farmhand / the neighbor's minion spends on one farm spot.
const HELPER_WORK_SEC := 1.2
## Seconds between a woodcutter's chops.
const HELPER_CHOP_SEC := 1.0
## Seconds before a knocked-out helper comes back home.
const HELPER_RESPAWN_SEC := 12.0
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
const MINION_AGGRO_RANGE := 200.0  # v0.8: was 160 (his minions join a fight)
const MINION_KO_REWARD_COINS := 6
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
const WORLD_RECT := Rect2(-1440, 0, 3360, 1620)
## Rectangle characters can walk in outdoors. Rooms have their own walk_rect (Interior).
const WALK_AREA := Rect2(-1410, 500, 3300, 990)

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
const GOLDEN_FLOWER_COINS := 25

# --- Daily goals & night report (v0.5) ------------------------------------------------
## Goals offered each morning (definitions: data/goals/goal_catalog.gd).
const GOALS_PER_DAY := 3
## Extra coins for finishing ALL of a day's goals.
const GOAL_SWEEP_BONUS := 30
const GOAL_SWEEP_BONUS_PER_DAY := 10
## Coins per star in the dawn night report (stars: survived / house held / fought back).
const NIGHT_STAR_COINS := 10
const NIGHT_STAR_COINS_PER_NIGHT := 4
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
const SAVE_VERSION := 11  # v0.10 [CORE] 10: game_state.extras; [SAVE] 11: mid-night node state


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
const XP_BASE := 60
const XP_GROWTH := 1.25

# --- v0.6 [B1 ARCADE] score, multiplier, XP sources, perks: add below ---
const _B1_ARCADE_SECTION := true
## SCORE (x the multiplier) and XP for everything the Arcade hears about.
## Farming counts when YOU do it (helpers' work scores a little, no XP).
const SCORE_PLANT := 10
const SCORE_WATER := 5
const SCORE_HARVEST_PER_FLOWER := 15
const SCORE_STEAL_PER_FLOWER := 30
const SCORE_SELL_PER_COIN := 5
const SCORE_WOOD_PER_PIECE := 10
const SCORE_GOLDEN := 250
const SCORE_DODGE := 60
## Your hits: points per damage dealt (crits count CRIT_SCORE_MULT times).
const SCORE_PER_DAMAGE := 5
const SCORE_CRIT_MULT := 2
## Knock-outs by kind (enemy_knocked_out kind). Not your KO (guards...) = SCORE_ASSIST_FRACTION.
const SCORE_KO := {&"neighbor": 1000, &"minion": 400, &"boss": 10000, &"raider": 350, &"goblin": 800}
const SCORE_ASSIST_FRACTION := 0.25
## A KO counts as yours if you (or one of your perks) hit it this recently.
const KO_CREDIT_SEC := 4.0
## Extra points for each extra KO within MULTI_KO_SEC of the last one.
const SCORE_MULTI_KO := 500
const MULTI_KO_SEC := 3.0
const SCORE_RAID := 2500
const SCORE_GOAL := 500
const SCORE_SWEEP := 2000
const SCORE_PER_STAR := 750
const SCORE_PERFECT_NIGHT := 1500
const SCORE_BOSS_DEFEATED := 5000
const SCORE_POWERUP := 200
## Every COMBO_MILESTONE_EVERY combo hits pay this x (combo / COMBO_MILESTONE_EVERY).
const COMBO_MILESTONE_EVERY := 5
const SCORE_COMBO_MILESTONE := 100
## Helpers' farm work (no XP, no multiplier).
const SCORE_HELPER_FRACTION := 0.5

const XP_PLANT := 4
const XP_WATER := 3
const XP_HARVEST_PER_FLOWER := 3
const XP_STEAL_PER_FLOWER := 4
## 1 XP per this many coins earned selling flowers.
const XP_SELL_COINS_PER_XP := 3
const XP_WOOD_PER_PIECE := 2
const XP_GOLDEN := 25
const XP_DODGE := 6
const XP_HIT := 2
const XP_CRIT_BONUS := 2
const XP_KO := {&"neighbor": 40, &"minion": 20, &"boss": 300, &"raider": 15, &"goblin": 30}
const XP_RAID := 80
const XP_GOAL := 30
const XP_SWEEP := 75
const XP_PER_STAR := 12
const XP_BOSS_DEFEATED := 150
const XP_POWERUP := 8

## MULTIPLIER: x1 .. MULT_MAX. Grows with what you do, drains after
## MULT_IDLE_SEC without scoring, halves its bonus when you get hurt
## (MULT_HURT_KEEP of the bonus stays), back to x1 when you are knocked out.
const MULT_MAX := 8.0
const MULT_IDLE_SEC := 4.0
## Drain per second once idle (a bit faster the higher it is).
const MULT_DECAY_PER_SEC := 0.3
const MULT_DECAY_HIGH_BONUS := 0.12
const MULT_HURT_KEEP := 0.5
const MULT_PER_HIT := 0.1
const MULT_PER_CRIT := 0.25
const MULT_PER_KO := {&"neighbor": 1.0, &"minion": 0.5, &"boss": 3.0, &"raider": 0.4, &"goblin": 1.0}
const MULT_PER_MULTI_KO := 0.5
const MULT_PER_COMBO_MILESTONE := 0.4
const MULT_PER_RAID := 1.5
const MULT_PER_FARM := 0.05
const MULT_PER_SELL := 0.3
const MULT_PER_DODGE := 0.3
const MULT_PER_GOAL := 0.5
const MULT_PER_GOLDEN := 0.5
## Fighting this long at night without getting hurt: bonus + "UNTOUCHABLE!".
const UNTOUCHABLE_SEC := 15.0
const MULT_PER_UNTOUCHABLE := 0.5
const SCORE_UNTOUCHABLE := 300
## Multiplier milestones that shout a callout when you climb past them.
const MULT_MILESTONES := [3.0, 5.0, 8.0]

## LEVEL UPS (v0.11): perk cards are off. A level-up heals you to full and pays
## LEVEL_UP_COINS x the new level. Set PERK_CARDS true to get the old pick-a-card screen back.
const PERK_CARDS := false
const LEVEL_UP_COINS := 3
## LEVEL-UP PERK CARDS: how many cards, and how likely each rarity is
## (weight + weight_per_level x (level - 2): rarer cards get likelier later).
const PERK_CHOICES := 3
const PERK_RARITY_WEIGHT := {&"common": 100.0, &"rare": 42.0, &"epic": 14.0, &"legendary": 3.0}
const PERK_RARITY_WEIGHT_PER_LEVEL := {&"common": 0.0, &"rare": 2.0, &"epic": 1.5, &"legendary": 0.6}
## All perks maxed: a level-up pays this instead.
const SCORE_PERKS_MAXED := 3000

## CALLOUTS: at most one per CALLOUT_GAP_SEC unless the new one is more
## important; crits / dodges shout at most every CALLOUT_SMALL_COOLDOWN_SEC.
const CALLOUT_GAP_SEC := 0.9
const CALLOUT_SMALL_COOLDOWN_SEC := 3.0
const CALLOUT_COMBO_EVERY := 10

## SPECIAL PERKS (data/perks/perk_catalog.gd, effects in data/perks/perk_effects.gd).
## Kaboom Spores: a KO blasts nearby enemies.
const SPORE_BLAST_RADIUS := 130.0
const SPORE_BLAST_RADIUS_PER_STACK := 25.0
## Blast damage = this x your weapon damage x stacks.
const SPORE_BLAST_DAMAGE_FRACTION := 0.8
const SPORE_BLAST_KNOCKBACK := 700.0
## Spore Lord: chance per hit of a mini blast (half radius, half damage).
const SPORE_LORD_CHANCE := 0.15
## Zap Cap: hits jump to the nearest other enemy within range.
const CHAIN_RANGE := 190.0
const CHAIN_DAMAGE_FRACTION := 0.4
## Vampire Cap: heal this fraction of the damage you deal (at least 1 HP).
const LIFESTEAL_FRACTION := 0.08
## Cha-Ching Crits: coins per crit per stack.
const CRIT_COINS := 2
## Green Thumb: extra flowers per harvest per stack.
const EXTRA_FLOWERS_PER_HARVEST := 1
## Sprinkler Hat: waters one thirsty plant near you every tick.
const AURA_RADIUS := 110.0
const AURA_RADIUS_PER_STACK := 40.0
const AURA_TICK_SEC := 0.6
## Spiky Cap: enemies that hit you within this range take a share of your weapon damage.
const THORNS_RANGE := 110.0
const THORNS_DAMAGE_FRACTION := 0.6
## Snack Break: HP back per KO per stack.
const SNACK_HEAL := 8
## Piggy Bank: coins at dawn = this fraction of your coins (capped per stack).
const PIGGY_INTEREST := 0.1
const PIGGY_MAX_PER_STACK := 25
## Haggler: extra fraction of selling coins per stack.
const HAGGLER_BONUS := 0.15
## Rolling Thunder: rolling through enemies hits them (fraction of weapon damage).
const ROLL_HIT_RANGE := 46.0
const ROLL_HIT_DAMAGE_FRACTION := 0.7
## Adrenaline: a dodge gives this buff for ADRENALINE_SEC.
const ADRENALINE_SEC := 3.0
## Berserker: below this HP fraction you hit harder and faster.
const BERSERK_HP_FRACTION := 0.4
## Rage Quit: getting knocked out blasts enemies this close.
const RAGE_QUIT_RADIUS := 260.0
## Hype Man: the multiplier waits / drains this much longer / slower per stack.
const HYPE_IDLE_BONUS_SEC := 2.0
const HYPE_DECAY_MULT := 0.65
## Plot Armor: part of the multiplier bonus kept when you get hurt.
const PLOT_ARMOR_HURT_KEEP := 0.75
## Clout: the multiplier never drops below 1 + this per stack.
const CLOUT_FLOOR_PER_STACK := 0.5

## HIGH SCORE: global records file (title screen reads it). Keys: high_score, best_level, best_day.
const ARCADE_RECORDS_PATH := "user://arcade_records.json"

# --- v0.6 [B2 META] medals, menus, results: add below ---
const _B2_META_SECTION := true

# --- v0.6 [B3 MAYHEM] KO launch, loot, power-ups, boss: add below ---
const _B3_MAYHEM_SECTION := true
## KO launch: a knocked-out enemy flies off spinning (fake 3D: ground speed + height).
## Ground speed = KO_LAUNCH_SPEED + the last hit's knockback x KO_LAUNCH_KNOCKBACK_SCALE.
const KO_LAUNCH_SPEED := 260.0
const KO_LAUNCH_KNOCKBACK_SCALE := 0.45
## Upward speed (px/s) and gravity (px/s^2) of the launch arc.
const KO_LAUNCH_UP_SPEED := 620.0
const KO_LAUNCH_GRAVITY := 1900.0
## Each bounce keeps this much of the up speed (2 bounces, then it poofs).
const KO_BOUNCE_KEEP := 0.42
## Slow-mo when the neighbor goes down (scale, real seconds) and its screen flash (alpha).
const KO_SLOWMO_SCALE := 0.3
const KO_SLOWMO_SEC := 0.32
const KO_FLASH := 0.3
## Coin flights from Events.coin_burst into the HUD coin counter.
const COIN_FLIGHT_MAX := 28
## Power-ups dropped by enemies knocked out at night (chance per KO).
const POWERUP_DROP_CHANCE_NEIGHBOR := 0.45
const POWERUP_DROP_CHANCE_MINION := 0.2
## How many the boss drops when he goes down.
const POWERUP_BOSS_DROPS := 3
## Seconds a power-up lies around before it fizzles out.
const POWERUP_LIFETIME_SEC := 16.0
## Picked up this close (px); inside GameState.get_magnet_radius() it flies to you.
const POWERUP_PICKUP_RADIUS := 22.0
const POWERUP_MAGNET_SPEED := 560.0
## Rage Shroom: frenzy buff (damage x, attack cooldown x) for RAGE_SEC.
const RAGE_SEC := 8.0
const RAGE_DAMAGE_MULT := 1.5
const RAGE_COOLDOWN_MULT := 0.6
## Speedy Spores: move speed x, dodge cooldown x for SPEEDY_SEC.
const SPEEDY_SEC := 10.0
const SPEEDY_MOVE_MULT := 1.4
const SPEEDY_DODGE_MULT := 0.5
## Heal Cap: heals this fraction of your max HP.
const HEAL_CAP_FRACTION := 0.4
## Spore Bomb: blast around you on pickup (radius px, damage, knockback px/s).
const SPORE_BOMB_RADIUS := 230.0
const SPORE_BOMB_DAMAGE := 30
const SPORE_BOMB_DAMAGE_PER_NIGHT := 4
const SPORE_BOMB_KNOCKBACK := 950.0
## MEGA BLUE: on blood-moon nights the neighbor hulks out into a boss.
## HP and damage x the blood-moon multipliers (like every enemy that night).
const BOSS_BASE_HP := 260
const BOSS_HP_PER_NIGHT := 30
const BOSS_SLAM_DAMAGE := 16
const BOSS_CHARGE_DAMAGE := 12
const BOSS_SWIPE_DAMAGE := 10
## Extra damage per night for all three moves.
const BOSS_DAMAGE_PER_NIGHT := 2
## Coins for beating him (x GameState.get_reward_multiplier()).
const BOSS_REWARD_COINS := 60
const BOSS_SCALE := 2.2
const BOSS_SPEED := 125.0
## He fights you when you're this close (and outdoors), else he pounds your house.
const BOSS_AGGRO_RANGE := 480.0
const BOSS_SWIPE_RANGE := 80.0
## Seconds between special moves (slam / charge); x BOSS_ENRAGE_COOLDOWN_MULT when enraged.
const BOSS_MOVE_COOLDOWN := 2.4
## Ground slam: telegraph (s), then a shockwave ring grows to BOSS_SHOCKWAVE_RADIUS
## in BOSS_SHOCKWAVE_SEC. Dodge-roll through the ring or outrun it.
const BOSS_SLAM_WINDUP_SEC := 1.0
const BOSS_SLAM_TELEGRAPH_RADIUS := 150.0
const BOSS_SHOCKWAVE_RADIUS := 340.0
const BOSS_SHOCKWAVE_SEC := 0.8
## Thickness (px) of the ring that hurts.
const BOSS_SHOCKWAVE_BAND := 36.0
## Ground ellipses (telegraphs, shockwave) are this flat: y distances count 1/this.
const BOSS_GROUND_SQUASH := 0.6
## Charge: telegraph line (s), then a dash of up to BOSS_CHARGE_DISTANCE px.
const BOSS_CHARGE_WINDUP_SEC := 0.8
const BOSS_CHARGE_DISTANCE := 520.0
const BOSS_CHARGE_SPEED := 980.0
const BOSS_CHARGE_HIT_RADIUS := 48.0
## Dazed this long after charging into a building (free hits!).
const BOSS_DAZED_SEC := 1.4
## When MEGA BLUE appears right at nightfall, his bar, callout and message wait
## this long so they don't pile up on the blood-moon banner (HUD BANNER_SECONDS + fades).
const BOSS_INTRO_UI_DELAY_SEC := 3.3
## He summons BOSS_SUMMON_COUNT minions when his HP drops below each of these fractions.
const BOSS_SUMMON_AT := [0.7, 0.4]
const BOSS_SUMMON_COUNT := 2
## Enraged below this HP fraction: faster, shorter tells, double shockwaves.
const BOSS_ENRAGE_AT := 0.3
const BOSS_ENRAGE_SPEED_MULT := 1.35
const BOSS_ENRAGE_COOLDOWN_MULT := 0.6
const BOSS_ENRAGE_WINDUP_MULT := 0.75
## Hits only push him this much (he's huge).
const BOSS_KNOCKBACK_TAKEN := 0.2
## Boss KO: slow-mo (scale, real seconds) and flash.
const BOSS_KO_SLOWMO_SCALE := 0.2
const BOSS_KO_SLOWMO_SEC := 1.3

# --- v0.6 [A1 CHARACTERS] add below ---
const _A1_CHARACTERS_SECTION := true
## CharacterLook (pre-rendered sprite sheets): seconds a swing shows the
## STRIKE frame (rage face) after an attack starts.
const CHARACTER_STRIKE_POSE_SEC := 0.24
## Seconds the HURT frame (pain face) shows after taking damage.
const CHARACTER_HURT_POSE_SEC := 0.32
## Idle loop length; the last CHARACTER_IDLE_WAGGLE_SEC of it is the smug
## eyebrow waggle frame.
const CHARACTER_IDLE_CYCLE_SEC := 2.6
const CHARACTER_IDLE_WAGGLE_SEC := 0.5
## Faster than this (px/s) = walking frames (same threshold as BodyAnimator).
const CHARACTER_MOVING_SPEED := 12.0

# --- v0.6 [A2 BUILDINGS] add below ---
const _A2_BUILDINGS_SECTION := true
## Houses look cracked below this HP ratio and wrecked below the second one
## (art: assets/sprites/buildings/hd/house_*_dmg1/_dmg2.png); destroyed = ruin.
const HOUSE_CRACKED_BELOW := 0.66
const HOUSE_WRECKED_BELOW := 0.33
## How strong the wind sways decorative foliage (px at the top of the sprite).
const PROP_SWAY_STRENGTH := 2.5

# --- v0.6 [A3 FARM+INTERIORS] add below ---
const _A3_FARM_SECTION := true

# --- v0.6 [A4 WORLD] terrain, sky, light: add below ---
const _A4_WORLD_SECTION := true
## World tint (Main/NightTint, see WorldMood.tint()): a warm sunny day, a
## golden glow mixed in halfway through dusk and dawn, a moonlit blue night
## and a red blood moon.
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


# =============================================================================
# v0.7 "Mushroom villages at war" (second swarm). Shared core numbers first,
# then one section per stream: add your numbers ONLY below your own marker.
# See docs/swarm/BRIEF_v07.md.
# =============================================================================

# --- v0.7 [CORE] village level (Town Hall), building levels, guns, teams ---
## Your house is the Town Hall. Upgrading it raises the VILLAGE LEVEL (1..max),
## which unlocks lots, buildings and guns. Cost to reach level 2, 3, 4, 5:
const VILLAGE_MAX_LEVEL := 5
const VILLAGE_LEVEL_COINS: Array[int] = [120, 300, 600, 1000]
const VILLAGE_LEVEL_WOOD: Array[int] = [25, 60, 100, 160]
## Extra Town Hall max HP per village level above 1.
const TOWN_HALL_HP_PER_LEVEL := 120
## Village buildings have HP too (BuildingData.max_hp + hp_per_level). Wrecked
## buildings stop working until dawn, when they are repaired for free.
const BUILDING_DAWN_REPAIR := true
## Fallback gun numbers (WeaponData holds the real ones).
const BULLET_DEFAULT_SPEED := 1400.0
## Bullets fly at "hand height" above the feet line they collide at (visual only).
const BULLET_DRAW_HEIGHT := 26.0

# --- v0.7 [G1 GUNS] player guns, ammo, aiming, recoil: add below ---
const _G1_GUNS_SECTION := true
## Guns may fire faster than MIN_ATTACK_COOLDOWN (SMG, minigun): their own floor.
const GUN_MIN_COOLDOWN := 0.03
## Mushroom Muscles on guns: +2% damage per strength point (+10% per level),
## applied to EACH bullet/pellet, so a 7-pellet shotgun doesn't get +5 x 7.
const GUN_STRENGTH_PCT_PER_POINT := 0.02
## Drawing a gun after a swap (s): it can't fire meanwhile (shots are buffered).
const GUN_SWAP_SEC := 0.2
## A trigger pull this long before the gun is ready still fires (s).
const GUN_INPUT_BUFFER_SEC := 0.18
## Aim at the mouse while it moved (or clicked) in the last N s, else along
## the last walk direction (+ aim assist).
const GUN_MOUSE_AIM_SEC := 2.5
## Keyboard aim assist: snaps to the nearest hittable target inside this cone
## (half angle, degrees) and range (x the gun's reach).
const GUN_AIM_ASSIST_DEG := 22.0
const GUN_AIM_ASSIST_RANGE := 0.9
## Guns are held at "bullet height" (= BULLET_DRAW_HEIGHT above the feet) so
## tracers leave the muzzle; the hand sits this far in front of the body.
const GUN_HOLD_FORWARD := 7.0
## Camera kick per shot: px per point of WeaponData.recoil, and how fast it settles (1/s).
const GUN_KICK_PER_RECOIL := 0.03
const GUN_KICK_RETURN := 14.0
## The camera leans toward the mouse while a gun is out (share of the mouse
## offset from the screen centre, in world px, capped).
const GUN_CAMERA_LEAD := 0.12
const GUN_CAMERA_LEAD_MAX := 34.0
## Spread bloom: a fresh burst starts tight (BLOOM_MIN x spread_deg) and opens up
## to the full spread_deg after GUN_BLOOM_SHOTS shots; it settles at BLOOM_RECOVER/s.
const GUN_BLOOM_MIN := 0.3
const GUN_BLOOM_SHOTS := 6.0
const GUN_BLOOM_RECOVER := 2.2
## Minigun: spins down this much slower than it spins up.
const GUN_SPIN_DOWN_MULT := 1.6
## An empty gun clicks (dry_fire) at most this often.
const GUN_DRY_FIRE_REPEAT_SEC := 0.3
## Shell casings on the ground: max at once, seconds before they fade.
const GUN_CASINGS_MAX := 48
const GUN_CASING_LIFE_SEC := 2.4
## Bullet hit feel (shake per hit for a gun firing every `cooldown` s; automatic
## guns hit many times a second, so they shake less and skip the hit-stop).
const GUN_HIT_SHAKE := 0.2
const GUN_HIT_STOP_SEC := 0.03
## Scorch marks left by explosions fade out after this many seconds.
const GUN_SCORCH_SEC := 9.0
## Bullets are "fat": a miss by up to this many px still catches a character
## (yours / the blue side's bullets). Opts key "radius" overrides it per shot.
const GUN_BULLET_RADIUS := 10.0
const GUN_ENEMY_BULLET_RADIUS := 5.0

# --- v0.7 [G2 WAVES] night raid waves, raiders, enemy guns: add below ---
const _G2_WAVES_SECTION := true
## RAID WAVES (Main/Waves): every night the blue village sends raiders from the
## east edge. Waves tonight = WAVES_BASE + 1 every WAVES_EVERY_NIGHTS nights, up to
## WAVES_MAX (GameState.get_wave_count()).
const WAVES_BASE := 2
const WAVES_EVERY_NIGHTS := 2
const WAVES_MAX := 4
## Raiders in wave w of night n (GameState.get_wave_size()): base + per_night x (n - 1)
## + per_wave x (w - 1) + per blue village level above 1, rounded down, capped.
const WAVE_RAIDERS_BASE := 2.3  # v0.13.1: was 2.0 (60 s nights)
const WAVE_RAIDERS_PER_NIGHT := 0.7  # v0.13.1: was 0.6
const WAVE_RAIDERS_PER_WAVE := 1.0
const WAVE_RAIDERS_PER_BLUE_LEVEL := 0.75
const WAVE_RAIDERS_MAX := 11
## Blood moon: bigger waves (MEGA BLUE is out too, so fewer raiders at once while he stands).
const WAVE_BLOOD_MOON_SIZE_MULT := 1.3
## At most this many raiders in the world at once; the rest wait their turn at the edge.
const WAVE_MAX_ALIVE := 8
const WAVE_MAX_ALIVE_BOSS := 3
## Seconds: first wave after dusk (later on blood moons: after MEGA BLUE's intro), war horn
## warning before each wave, gap between raiders running in, breather after a cleared wave.
const WAVE_FIRST_DELAY_SEC := 2.5
const WAVE_FIRST_DELAY_BOSS_SEC := 5.5
const WAVE_WARNING_SEC := 1.5
const WAVE_SPAWN_GAP_SEC := 0.55
const WAVE_BREATHER_SEC := 3.5
## Every wave gets an equal share of the night (at least WAVE_MIN_SEC); when its share is
## up the next wave comes even if this one isn't beaten. No wave starts in the last
## WAVE_END_MARGIN_SEC of the night.
const WAVE_MIN_SEC := 8.0
const WAVE_END_MARGIN_SEC := 6.0
## Coins for beating a wave, and for beating every wave of a night (x blood-moon reward mult).
const WAVE_CLEAR_COINS := 4
const WAVE_CLEAR_COINS_PER_NIGHT := 2
const ALL_WAVES_BONUS := 20
const ALL_WAVES_BONUS_PER_NIGHT := 8
## Which raiders join from which night, how common they are, at most how many per wave.
const RAIDER_UNLOCK_NIGHT := {&"grunt": 1, &"gunner": 2, &"bomber": 3, &"shield": 4}
const RAIDER_WEIGHT := {&"grunt": 5.0, &"gunner": 3.0, &"bomber": 1.6, &"shield": 1.4}
const RAIDER_MAX_PER_WAVE := {&"grunt": 99, &"gunner": 4, &"bomber": 2, &"shield": 2}
## Raiders run in from just past the east edge, spread over this band of y.
const RAIDER_SPAWN_X := 1975.0
const RAIDER_SPAWN_Y_MIN := 560.0
const RAIDER_SPAWN_Y_MAX := 870.0

## RAIDERS, per kind: HP and damage = base + per night after the first (x blood moon
## like every enemy), speed px/s, coins for a KO (x blood-moon reward mult), size.
const RAIDER_HP := {&"grunt": 28, &"gunner": 20, &"bomber": 14, &"shield": 40}
const RAIDER_HP_PER_NIGHT := {&"grunt": 5, &"gunner": 4, &"bomber": 3, &"shield": 7}
const RAIDER_DAMAGE := {&"grunt": 6, &"gunner": 5, &"bomber": 34, &"shield": 7}
const RAIDER_DAMAGE_PER_NIGHT := {&"grunt": 1, &"gunner": 1, &"bomber": 5, &"shield": 1}
const RAIDER_SPEED := {&"grunt": 150.0, &"gunner": 120.0, &"bomber": 205.0, &"shield": 105.0}
const RAIDER_KO_COINS := {&"grunt": 4, &"gunner": 5, &"bomber": 5, &"shield": 7}
## CharacterLook.display_scale (the neighbor is 1.0, helpers 0.75).
const RAIDER_DISPLAY_SCALE := {&"grunt": 0.8, &"gunner": 0.8, &"bomber": 0.78, &"shield": 0.86}
## Melee raiders (grunt club, shield bash): wind-up tell (roll away!), reach, swing gap.
const RAIDER_WINDUP_SEC := 0.45
const RAIDER_MELEE_RANGE := 46.0
const RAIDER_ATTACK_COOLDOWN := 1.0
## They leave the village alone and come for you when you get this close (outdoors).
const RAIDER_AGGRO_RANGE := 190.0
## Gunners keep their distance, aim (a laser tell) and fire a burst of slow glowing bullets.
## The aim locks GUNNER_AIM_LOCK_SEC before the shot: step aside or dodge-roll.
const GUNNER_RANGE := 320.0
const GUNNER_MIN_RANGE := 140.0
const GUNNER_AGGRO_RANGE := 380.0
const GUNNER_AIM_SEC := 0.8
const GUNNER_AIM_LOCK_SEC := 0.25
const GUNNER_COOLDOWN := 1.7
## Bullets per burst: GUNNER_BURST + 1 every GUNNER_BURST_EVERY_NIGHTS nights, up to the max.
const GUNNER_BURST := 1
const GUNNER_BURST_EVERY_NIGHTS := 3
const GUNNER_BURST_MAX := 3
const GUNNER_BURST_GAP_SEC := 0.16
const GUNNER_SPREAD_DEG := 5.0
## Raider bullets are SLOW (yours fly ~1500 px/s) so you can see them coming.
const RAIDER_BULLET_SPEED := 380.0
const RAIDER_BULLET_RANGE := 520.0
## Bombers run at a building / defense / the Town Hall, light the last of the fuse and
## blow up: RAIDER_DAMAGE to buildings in the radius, x BOMBER_CHARACTER_DAMAGE_MULT to
## characters (you, villagers).
const BOMBER_FUSE_SEC := 1.0
const BOMBER_BLAST_RADIUS := 95.0
const BOMBER_CHARACTER_DAMAGE_MULT := 0.5
const BOMBER_BLAST_KNOCKBACK := 520.0
## Knock a bomber out first and his bomb drops: it goes off after the fuse and hurts HIS side.
const DROPPED_BOMB_FUSE_SEC := 0.7
const DROPPED_BOMB_DAMAGE := 30
const DROPPED_BOMB_DAMAGE_PER_NIGHT := 4
const DROPPED_BOMB_RADIUS := 110.0
## Shield raiders: bullets from the front hit the shield (melee, blasts and shots from
## behind don't); it breaks after this many hits (+ per 2 nights).
const RAIDER_SHIELD_HITS := 6
const RAIDER_SHIELD_HITS_PER_2_NIGHTS := 1

## THE NEIGHBOR'S GUN: from this night on he shoots bursts between melee attacks (not as
## MEGA BLUE). Aim tell (laser) first, then a burst of slow bullets.
## v0.8: per difficulty now (DUEL_GUN_FROM_NIGHT); this is the NORMAL value.
const NEIGHBOR_GUN_FROM_NIGHT := 2  # v0.8: was 3
const NEIGHBOR_GUN_RANGE := 380.0
const NEIGHBOR_GUN_MIN_RANGE := 100.0
const NEIGHBOR_GUN_COOLDOWN := 3.0
const NEIGHBOR_GUN_AIM_SEC := 0.65
const NEIGHBOR_GUN_BURST := 3
const NEIGHBOR_GUN_BURST_GAP_SEC := 0.12
const NEIGHBOR_GUN_SPREAD_DEG := 9.0
const NEIGHBOR_GUN_DAMAGE := 5
const NEIGHBOR_GUN_DAMAGE_PER_NIGHT := 1
const NEIGHBOR_BULLET_SPEED := 460.0

# --- v0.7 [V1 VILLAGE] villages, villagers, buildings, blue village: add below ---
const _V1_VILLAGE_SECTION := true
## VILLAGERS live in the Town Hall (your house) and in Mushroom Homes
## (BuildingData.housing per building level). By day they wander and chat, at
## night they sleep (or grab guns: Armory militia), at dawn they pay tax.
## Arrays are indexed by level - 1 (village level or building level).
## Beds in the Town Hall itself, per village level.
const TOWN_HALL_HOUSING: Array[int] = [2, 2, 3, 3, 4]
## Most villagers per side walking around (performance cap; more beds don't spawn more).
const VILLAGER_MAX := 22
const VILLAGER_SPEED := 62.0
## Militia HP (civilians can't be hurt: they're indoors at night).
const VILLAGER_HP := 34
## Coins each of your villagers pays at dawn, per village level.
const TAX_PER_VILLAGER: Array[int] = [2, 2, 3, 3, 4]
## Seconds a villager stands around between walks (random in this range).
const VILLAGER_IDLE_SEC := Vector2(1.5, 5.0)
## Speech bubbles: each villager speaks every CHAT_SEC (random range), for
## BUBBLE_SEC; at most MAX_BUBBLES at once, only within CHAT_RANGE of the player.
const VILLAGER_CHAT_SEC := Vector2(5.0, 14.0)
const VILLAGER_BUBBLE_SEC := 2.8
const VILLAGER_MAX_BUBBLES := 3
const VILLAGER_CHAT_RANGE := 520.0
## Villagers come in different sizes (CharacterLook display_scale).
const VILLAGER_SCALE := Vector2(0.62, 0.8)
## Seconds villagers cheer (hop + bubble) after good news.
const VILLAGER_CHEER_SEC := 1.6

## GUNS for armed villagers (guards from Guard Hut Lv 2, Armory militia). They fire
## through Bullet.spawn(..., Team.RED) and emit gun_fired(<id>). cooldown = seconds
## between shots; burst = shots in a row before burst_pause.
const VILLAGER_GUNS := {
	&"pistol": {"damage": 6, "cooldown": 0.8, "range": 340.0, "speed": 1100.0, "spread": 4.0, "burst": 1, "burst_pause": 0.0},
	&"smg": {"damage": 3, "cooldown": 0.13, "range": 300.0, "speed": 1200.0, "spread": 9.0, "burst": 5, "burst_pause": 1.1},
	&"rifle": {"damage": 15, "cooldown": 1.5, "range": 470.0, "speed": 1700.0, "spread": 1.5, "burst": 1, "burst_pause": 0.0},
}
## Armed villagers start shooting at enemies this close to them...
const VILLAGER_GUN_AGGRO := 300.0
## ...and keep this distance (they back off from melee).
const VILLAGER_GUN_KEEP_AWAY := 90.0
## Militia farther than this from their post at nightfall come out of the Town Hall door.
const MILITIA_RALLY_DISTANCE := 700.0
## Where militia and gun guards hold the line, relative to the Town Hall.
const MILITIA_POSTS: Array[Vector2] = [Vector2(110, -70), Vector2(190, -20), Vector2(140, 30), Vector2(250, -110),
	Vector2(60, -130), Vector2(230, 45), Vector2(320, -60), Vector2(20, 40)]

## BLUE VILLAGE: the neighbor's village level rises every BLUE_VILLAGE_LEVEL_EVERY_DAYS
## days and never lags more than one level behind yours (max VILLAGE_MAX_LEVEL).
const BLUE_VILLAGE_LEVEL_EVERY_DAYS := 3
## Most minions he keeps, per blue village level (he still hires one for each of
## your helpers, and one every NEIGHBOR_HIRE_EVERY_DAYS days, up to this).
const BLUE_MINION_CAP: Array[int] = [3, 4, 5, 6, 7]
## Blue villagers (unarmed, walk around his camp by day), per blue village level.
const BLUE_VILLAGERS: Array[int] = [2, 3, 4, 5, 6]

## BUILDINGS: small HP bars show on damaged buildings; smoke below these HP ratios.
const BUILDING_SMOKE_BELOW := 0.66
const BUILDING_FIRE_BELOW := 0.33

# --- v0.7 [V2 DEFENSES] turrets, walls, mortars: add below ---
const _V2_DEFENSES_SECTION := true
## Defenses on DefenseSite* lots (data/buildings/{spore_turret,barricade,mortar,
## tesla_shroom}.tres; costs + HP live there). They work only at night, shoot
## `enemy` targets in range and stop while their lot is wrecked.
## Per-level numbers (index 0 = Lv 1); read them with GameState.get_defense_stat().
## Ranges are ground distances: y counts 1/DEFENSE_GROUND_SQUASH (the range ring
## is an ellipse drawn that flat).
const DEFENSE_GROUND_SQUASH := 0.6
## The range ring fades in when you stand this close to a defense at night.
const DEFENSE_RING_SHOW_DIST := 190.0
const DEFENSE_STATS := {
	&"spore_turret": {
		&"range": [300.0, 335.0, 370.0],
		&"damage": [5, 6, 7],
		&"burst": [4, 5, 6],            # bullets per burst
		&"shot_gap": [0.08, 0.07, 0.06],  # s between bullets of a burst
		&"burst_pause": [1.15, 0.95, 0.8],  # s between bursts
		&"turn_speed": [5.0, 6.5, 8.0],  # head turn rate, rad/s
		&"spread_deg": [5.0, 4.0, 3.5],
		&"bullet_speed": [1500.0, 1600.0, 1700.0],
		&"knockback": [45.0, 50.0, 55.0],
		# Lv 3 spore cannon: every Nth burst ends with an explosive shell.
		&"cannon_every": [0, 0, 3],
		&"cannon_damage": [0, 0, 24],
		&"cannon_radius": [0.0, 0.0, 60.0],
	},
	&"mortar": {
		&"range": [470.0, 530.0, 590.0],
		&"min_range": [90.0, 90.0, 90.0],
		&"damage": [28, 36, 46],
		&"radius": [72.0, 82.0, 94.0],
		&"reload": [3.4, 3.0, 2.6],
		&"shells": [1, 1, 2],             # shells per volley (Lv 3: twin tubes)
		&"flight_sec": [1.15, 1.1, 1.05],  # + up to 35% more for far targets
		&"knockback": [520.0, 560.0, 600.0],
		&"turn_speed": [3.0, 3.5, 4.0],
	},
	&"barricade": {
		&"spike_damage": [4, 6, 8],       # to enemies touching the wall, every spike_tick s
		&"spike_tick": [0.7, 0.65, 0.6],
		&"spike_reach": [20.0, 22.0, 24.0],  # px around the footprint
		&"thorns": [5, 8, 12],            # to the melee attacker when it is hit
		&"thorns_reach": [70.0, 70.0, 70.0],
	},
	&"tesla_shroom": {
		&"range": [240.0, 270.0, 300.0],
		&"damage": [20, 26, 34],
		&"chain": [2, 3, 4],              # extra targets the bolt jumps to
		&"chain_range": [150.0, 160.0, 170.0],
		&"chain_falloff": [0.8, 0.8, 0.85],  # damage kept per jump
		&"reload": [1.9, 1.6, 1.3],
		&"knockback": [120.0, 130.0, 140.0],
	},
}
## Damage stats that perks/buffs can scale (Arcade stat &"defense_damage").
const DEFENSE_DAMAGE_STATS: Array[StringName] = [&"damage", &"cannon_damage", &"spike_damage", &"thorns"]

# --- v0.7 [U1 UI] shop, build/town menus, HUD, pause/settings, title: add below ---
const _U1_UI_SECTION := true
## HUD: at most one "X is under attack!" alert per building every this many seconds.
const U1_ATTACK_ALERT_SEC := 8.0
## Build menu: seconds the BUILT! stamp shows before the menu closes by itself.
const U1_BUILT_CLOSE_SEC := 0.55

# --- v0.7 [F1 FUN] supply drops, loot goblin, target range, goals, medals: add below ---
const _F1_FUN_SECTION := true
## Supply drops (day): how many per day (x..y, day 1 always x), when (fraction
## of the day, +- jitter), where (this far from the player, on open grass).
const SUPPLY_DROPS_PER_DAY := Vector2i(1, 2)
const SUPPLY_DROP_TIMES: Array[float] = [0.16, 0.55]
const SUPPLY_DROP_JITTER := 0.06
const SUPPLY_DROP_DISTANCE := Vector2(150.0, 360.0)
## The crate falls this high (world px) for this long under its parachute.
const SUPPLY_DROP_HEIGHT := 460.0
const SUPPLY_DROP_FALL_SEC := 5.0
## The plane's shadow sweeps over at this speed (px/s) just before the drop.
const SUPPLY_PLANE_SPEED := 1100.0
## Crate loot weights. &"gun" only counts while a gun can be given (not owned,
## unlocked by the Town Hall level); otherwise the roll is coins.
const CRATE_LOOT_WEIGHTS := {&"coins": 36, &"wood": 22, &"powerup": 20, &"ammo": 14, &"gun": 8}
const CRATE_COINS := 18
const CRATE_COINS_PER_DAY := 6
const CRATE_WOOD := 6
const CRATE_WOOD_PER_DAY := 2
## Ammo crate: a timed buff (Arcade) + a full refill (player.refill_ammo() if it exists).
const CRATE_AMMO_BUFF_SEC := 45.0
const CRATE_AMMO_MAGAZINE_MULT := 1.5
const CRATE_AMMO_RELOAD_MULT := 0.5
## Unopened crates vanish at the next dawn.

## Loot goblin: shows up on some days (always on the first possible one).
const GOBLIN_FROM_DAY := 2
const GOBLIN_DAY_CHANCE := 0.6
const GOBLIN_APPEAR_AT := 0.3
const GOBLIN_APPEAR_JITTER := 0.08
## He leaves (with a laugh) after this long, or at dusk.
const GOBLIN_STAY_SEC := 20.0
const GOBLIN_HP := 70
const GOBLIN_HP_PER_DAY := 10
## Speeds (px/s): sneaking around, running away (the player walks 240), dodge dash.
const GOBLIN_SNEAK_SPEED := 120.0
const GOBLIN_FLEE_SPEED := 205.0
const GOBLIN_DODGE_SPEED := 560.0
const GOBLIN_DODGE_SEC := 0.2
## He runs when you get this close, and may dodge (chance, cooldown) when you attack nearby.
const GOBLIN_SCARE_DISTANCE := 280.0
const GOBLIN_DODGE_CHANCE := 0.35
const GOBLIN_DODGE_COOLDOWN := 1.4
## Coins on every hit and the jackpot for catching him (+ per day).
const GOBLIN_HIT_COINS := 3
const GOBLIN_HIT_COINS_PER_DAY := 0.5
const GOBLIN_JACKPOT := 40
const GOBLIN_JACKPOT_PER_DAY := 10

## Target Range: a round lasts this long (+ per building level above 1), after
## a 3-2-1 countdown. The first round of a day pays coins, then a few practice rounds.
const RANGE_ROUND_SEC := 20.0
const RANGE_ROUND_SEC_PER_LEVEL := 5.0
const RANGE_COUNTDOWN_SEC := 2.4
const RANGE_PRACTICE_ROUNDS := 3
## Points per target kind; the centre (bull) of a bullseye/cutout pays the second value.
const RANGE_POINTS := {&"bullseye": Vector2i(10, 25), &"blue": Vector2i(15, 30), &"gold": Vector2i(50, 50), &"friend": Vector2i(-20, -20)}
## Every this many good hits in a row raises the multiplier by 1 (max RANGE_STREAK_MAX).
const RANGE_STREAK_STEP := 4
const RANGE_STREAK_MAX := 3
## Pop-ups: at most this many up at once, a new one every x..y seconds, each stays up x..y s.
const RANGE_MAX_TARGETS := 4
const RANGE_SPAWN_EVERY := Vector2(0.45, 0.85)
const RANGE_TARGET_UP_SEC := Vector2(1.8, 3.4)
## Pop-up kind weights (gold only in the back lane, short and fast).
const RANGE_TARGET_WEIGHTS := {&"bullseye": 52, &"blue": 26, &"friend": 13, &"gold": 9}
## Coins for the paid round: score * this, capped.
const RANGE_COINS_PER_POINT := 0.15
const RANGE_COINS_MAX := 90

# --- v0.7 [S1 AUDIO] add below ---
const _S1_AUDIO_SECTION := true


# =============================================================================
# v0.8: two streams, each adds its numbers ONLY below its own marker line.
# =============================================================================

# --- v0.8 [DUEL] tougher neighbor, difficulty setting: add below ---
const _V08_DUEL_SECTION := true
## DIFFICULTY (GameState.difficulty): a GLOBAL setting in user://settings.cfg, section
## "gameplay", key "difficulty" (not in the save file; a new game keeps it). Scripted
## (-s) runs never read or write it and always start on NORMAL.
## Every array below is indexed by GameConfig.Difficulty.
enum Difficulty { EASY, NORMAL, HARD, BRUTAL }
const DIFFICULTY_DEFAULT := Difficulty.NORMAL
const SETTINGS_PATH := "user://settings.cfg"
const DIFFICULTY_NAMES: Array[String] = ["EASY", "NORMAL", "HARD", "BRUTAL"]
const DIFFICULTY_DESCRIPTIONS: Array[String] = [
	"A gentler neighbor: weaker, slow tells, no tricks. Farm in peace.",
	"The real duel: he dodges, lunges, combos and lobs spore bombs.",
	"Tougher and quicker: more HP and damage, more dodges. Pays more.",
	"He reads your every move. Hardest fights, biggest rewards.",
]
## Every enemy (the neighbor, his minions, raiders, MEGA BLUE, his gun and spore bombs):
## HP and damage multipliers; KO / boss coins multiplier (harder pays more).
## Blood-moon multipliers stack on top.
const DIFFICULTY_ENEMY_HP_MULT: Array[float] = [0.8, 1.0, 1.25, 1.5]
const DIFFICULTY_ENEMY_DAMAGE_MULT: Array[float] = [0.75, 1.0, 1.2, 1.4]
const DIFFICULTY_REWARD_MULT: Array[float] = [0.8, 1.0, 1.25, 1.5]

## THE NEIGHBOR'S DUEL TACTICS (scenes/characters/neighbor/neighbor_duel.gd). Every move
## has a tell. None of it runs while he is MEGA BLUE; on EASY he fights like v0.7.
## His melee wind-up (NEIGHBOR_WINDUP_SEC) x this.
const DUEL_WINDUP_MULT: Array[float] = [1.3, 1.0, 0.85, 0.72]
## DODGE ROLL: when you shoot at him (the shot line passes within DUEL_DODGE_SHOT_LANE px,
## up to DUEL_DODGE_SHOT_RANGE away) or swing at him (within your reach + DUEL_DODGE_SWING_MARGIN),
## he may roll sideways (chance per difficulty; a failed roll waits DUEL_DODGE_RETRY_SEC)
## with i-frames: hits during the roll whiff ("DODGE!").
const DUEL_DODGE_CHANCE: Array[float] = [0.0, 0.3, 0.45, 0.6]
const DUEL_DODGE_COOLDOWN := 1.6
const DUEL_DODGE_RETRY_SEC := 0.4
const DUEL_DODGE_SEC := 0.25
const DUEL_DODGE_SPEED := 520.0
const DUEL_DODGE_IFRAMES_SEC := 0.3
const DUEL_DODGE_SHOT_LANE := 46.0
const DUEL_DODGE_SHOT_RANGE := 560.0
const DUEL_DODGE_SWING_MARGIN := 26.0
## COMBOS: a landed wound-up hit is followed by quick swings (short tell) while you stay
## in reach: total hits per attack.
const DUEL_COMBO_HITS: Array[int] = [1, 2, 3, 3]
const DUEL_COMBO_WINDUP_SEC := 0.18
## LUNGE: at DUEL_LUNGE_MIN_RANGE..DUEL_LUNGE_MAX_RANGE px in a chase he crouches and glows
## over a ground lane (the tell, DUEL_LUNGE_WINDUP_SEC), then dashes to where you stood
## (+ DUEL_LUNGE_OVERSHOOT px) and hits you if you're within DUEL_LUNGE_HIT_RADIUS.
## Cooldown per difficulty (0 = never). Damage = his melee damage x DUEL_LUNGE_DAMAGE_MULT.
const DUEL_LUNGE_COOLDOWN: Array[float] = [0.0, 4.5, 3.6, 2.8]
const DUEL_LUNGE_WINDUP_SEC: Array[float] = [0.45, 0.45, 0.4, 0.36]
const DUEL_LUNGE_MIN_RANGE := 90.0
const DUEL_LUNGE_MAX_RANGE := 230.0
const DUEL_LUNGE_OVERSHOOT := 40.0
const DUEL_LUNGE_SPEED := 860.0
const DUEL_LUNGE_HIT_RADIUS := 34.0
const DUEL_LUNGE_DAMAGE_MULT := 1.25
const DUEL_LUNGE_KNOCKBACK := 380.0
## Stands still this long after a lunge (your free hits).
const DUEL_LUNGE_RECOVER_SEC := 0.4
## STRAFE: chasing you while you hold a gun and he can't attack yet (cooldown), he
## zig-zags: up to DUEL_STRAFE_WEAVE x sideways, DUEL_STRAFE_HZ weaves a second.
const DUEL_STRAFE: Array[bool] = [false, true, true, true]
const DUEL_STRAFE_WEAVE := 0.95
const DUEL_STRAFE_HZ := 0.85
## SPORE BOMB: from this night on (-1 = never), with a cooldown, when you're
## DUEL_BOMB_MIN_RANGE..DUEL_BOMB_MAX_RANGE away he lobs a bomb at you (+ a lead of your
## velocity x DUEL_BOMB_LEAD_SEC). A ground ring shows the blast radius during the flight
## and the fuse; then it blows up the red side in the ring (you, villagers, buildings).
## Damage = base + per night after the first, x the enemy damage multipliers.
const DUEL_BOMB_FROM_NIGHT: Array[int] = [-1, 2, 2, 1]
const DUEL_BOMB_COOLDOWN: Array[float] = [7.0, 7.0, 6.0, 5.0]
const DUEL_BOMB_MIN_RANGE := 150.0
const DUEL_BOMB_MAX_RANGE := 420.0
const DUEL_BOMB_WINDUP_SEC := 0.3
const DUEL_BOMB_FLIGHT_SEC := 0.6
const DUEL_BOMB_FUSE_SEC := 0.9
const DUEL_BOMB_RADIUS := 80.0
const DUEL_BOMB_LEAD_SEC := 0.3
const DUEL_BOMB_DAMAGE := 12
const DUEL_BOMB_DAMAGE_PER_NIGHT := 2
const DUEL_BOMB_KNOCKBACK := 420.0
## HIS GUN: from this night on (NORMAL = NEIGHBOR_GUN_FROM_NIGHT); aim time x mult (the
## laser still locks for the last GUNNER_AIM_LOCK_SEC); he leads a moving target by your
## velocity x bullet travel time x lead.
const DUEL_GUN_FROM_NIGHT: Array[int] = [3, 2, 2, 2]
const DUEL_GUN_AIM_MULT: Array[float] = [1.15, 1.0, 0.85, 0.78]
const DUEL_GUN_LEAD: Array[float] = [0.0, 0.5, 0.8, 1.0]
const DUEL_GUN_MAX_LEAD := 220.0
## After a lunge or a throw his other tricks wait this long (no barrage).
const DUEL_MOVE_GAP_SEC := 0.7
## RAGE: below this HP fraction he enrages once per life (red, steaming): faster, and his
## cooldowns (attack, lunge, bomb, gun, dodge) x DUEL_RAGE_COOLDOWN_MULT.
const DUEL_RAGE: Array[bool] = [false, true, true, true]
const DUEL_RAGE_AT := 0.4
const DUEL_RAGE_SPEED_MULT := 1.2
const DUEL_RAGE_COOLDOWN_MULT := 0.75
const DUEL_RAGE_TINT := Color(1.4, 0.68, 0.62)

# --- v0.8 [JOBS] villagers help you work: add below ---
const _V08_JOBS_SECTION := true
## VILLAGER JOBS: by day your villagers farm your fields or chop trees (Town Hall menu,
## JOBS). The rest are free: they wander and chat. Farmers plant (paying SEED_COST), water
## and harvest; flowers and wood go to you. They prefer work near you: a spot or tree
## within VILLAGER_HELP_RADIUS of the player counts as VILLAGER_HELP_BIAS x as far away.
## Slower than hut workers (Helper: HELPER_WORK_SEC / HELPER_CHOP_SEC, HELPER_SPEED).
const VILLAGER_FARM_SEC := 1.6
const VILLAGER_CHOP_SEC := 1.4
## Walking speed on the way to a job (VILLAGER_SPEED is their stroll).
const VILLAGER_WORK_WALK_SPEED := 108.0
## Work speed +this per village level above 1 (GameState.get_villager_work_speed()).
const VILLAGER_WORK_SPEED_PER_LEVEL := 0.15
## Seconds between looks for a job when there is nothing to do.
const VILLAGER_JOB_THINK_SEC := 1.2
## Short breather after each job (random in this range).
const VILLAGER_JOB_REST_SEC := Vector2(0.3, 1.0)
const VILLAGER_HELP_RADIUS := 420.0
const VILLAGER_HELP_BIAS := 0.35
## Chance to say a work line after a job (only while few bubbles are up).
const VILLAGER_WORK_LINE_CHANCE := 0.12
## New villagers join the job with fewer people (farm first on a tie); this share of
## newcomers stays free instead (0 = everybody works).
const VILLAGER_NEWCOMER_FREE_SHARE := 0.0

# --- v0.9 [CORE] identity + local players (lead groundwork) -----------------------------
const _V09_CORE_SECTION := true
## The game's name in ONE place (title logo, credits, store art, demo screen). A working
## title: to rename, change these + `config/name` in project.godot. User data lives in
## project.godot `custom_user_dir_name` ("ShroomFeud"), so a rename never loses saves.
const GAME_TITLE := "Shroom Feud"
const GAME_TITLE_TOP := "SHROOM"
const GAME_TITLE_BOTTOM := "FEUD"
const GAME_TAGLINE := "Farm by day. Raid your neighbor by night."
## Store page (demo WISHLIST button, title screen). "" = not public yet: buttons hide.
const STORE_URL := ""
## Godot's old per-name user folders (before custom_user_dir_name). Boot copies their
## files (save, medals, records, settings) into the new folder once.
const OLD_USER_DIR_NAMES: Array[String] = ["Mushroom Wars"]  # i18n-skip
## Local players (Controls, GameState.session_mode).
const MAX_LOCAL_PLAYERS := 2
## Gamepad sticks: movement deadzone (InputMap) and the right-stick aim deadzone.
const PAD_MOVE_DEADZONE := 0.2
const PAD_AIM_DEADZONE := 0.35
## Triggers count as pressed past this.
const PAD_TRIGGER_PRESS := 0.5

# --- v0.9 [ID] identity art (faces, logo, icon, store art): add below ---
const _V09_ID_SECTION := true

# --- v0.9 [RUN] run goal, legacy unlocks, grudge levels: add below ---
const _V09_RUN_SECTION := true
## THE RUN (GameState "run" vars, Main/Run). A run lasts RUN_NIGHTS nights; the last one is
## the FINAL NIGHT (a blood-moon finale: MEGA BLUE + one more raid wave). See its dawn with
## your Town Hall standing = "HE MOVED OUT!" (victory). Or win early: flatten his house on
## RUN_STRIKES_TO_WIN different nights ("three strikes"). Lose = the Town Hall falls.
## Why 12: a day + night is 2 min of game clock, so 12 nights = 24 min, + ~20-25% in the
## shop/build/town menus and perk cards (they pause the clock) = a 28-32 min NORMAL run.
## Blood moons on nights 5 and 10 are the mid-run exams, night 12 the finale.
const RUN_NIGHTS := 12
const RUN_STRIKES_TO_WIN := 3
## The final night: this many extra raid waves on top of the night's normal count.
const RUN_FINAL_EXTRA_WAVES := 1
## A v8 save that is already past (or close to) RUN_NIGHTS gets at least this many nights left.
const RUN_MIGRATION_MIN_NIGHTS_LEFT := 2
## Real seconds between the winning moment and the victory screen (see the house fall / the sunrise).
const RUN_VICTORY_DELAY_SEC := 2.4
## The badge's "FINAL NIGHT" warning grows big for this long at dusk.
const RUN_FINAL_WARNING_SEC := 3.0

## GRUDGE LEVELS (a challenge ladder, like ascensions): picked on the new-run panel, saved with
## the run. Level N switches on modifiers 1..N (cumulative). Winning at N unlocks N+1
## (Legacy.grudge_unlocked). Grudge 0 = the plain game. Numbers below, applied in GameState.
const GRUDGE_MAX := 10
const GRUDGE_LEVELS: Array[Dictionary] = [
	{"id": &"thick_skulls", "name": "Thick Skulls", "desc": "Enemies have +15% HP."},
	{"id": &"armed", "name": "Armed and Dangerous", "desc": "The neighbor carries his blaster from night 1."},
	{"id": &"cheap_flowers", "name": "Flower Glut", "desc": "Flowers sell for 1 coin less."},
	{"id": &"extra_wave", "name": "Reinforcements", "desc": "One more raid wave every night."},
	{"id": &"hard_hitters", "name": "Hard Hitters", "desc": "Enemies deal +15% damage."},
	{"id": &"stingy", "name": "Stingy Neighbor", "desc": "Knockouts pay 25% fewer coins."},
	{"id": &"mobs", "name": "Angry Mobs", "desc": "Raid waves are 20% bigger."},
	{"id": &"mega_mega", "name": "MEGA MEGA BLUE", "desc": "MEGA BLUE has +35% HP and hits 20% harder."},
	{"id": &"thin_walls", "name": "Thin Walls", "desc": "Your Town Hall has 20% less HP."},
	{"id": &"blood_feud", "name": "Blood Feud", "desc": "A blood moon every 3rd night."},
]
const GRUDGE_ENEMY_HP_MULT := 1.15
const GRUDGE_NEIGHBOR_GUN_NIGHT := 1
const GRUDGE_FLOWER_PRICE_CUT := 1
const GRUDGE_EXTRA_WAVES := 1
const GRUDGE_ENEMY_DAMAGE_MULT := 1.15
const GRUDGE_KO_COINS_MULT := 0.75
const GRUDGE_WAVE_SIZE_MULT := 1.2
const GRUDGE_BOSS_HP_MULT := 1.35
const GRUDGE_BOSS_DAMAGE_MULT := 1.2
const GRUDGE_TOWN_HALL_HP_MULT := 0.8
const GRUDGE_BLOOD_MOON_EVERY := 3

## LEGACY (meta progression, the Legacy autoload, user://legacy.json): every finished run
## pays legacy points, spent on permanent unlocks on the title screen's LEGACY screen.
## Points = (nights survived x PER_NIGHT + your KOs / KOS_PER_POINT + strikes x PER_STRIKE
## + MEGA BLUEs beaten x PER_BOSS + a win: WIN + WIN_PER_GRUDGE x grudge level)
## x the difficulty's reward multiplier (EASY 0.8 .. BRUTAL 1.5), rounded.
## A loss on night 6 pays ~15, a grudge-0 win ~60, a grudge-5 win ~120.
const LEGACY_PATH := "user://legacy.json"
const LEGACY_POINTS_PER_NIGHT := 2
const LEGACY_KOS_PER_POINT := 10
const LEGACY_POINTS_PER_STRIKE := 3
const LEGACY_POINTS_PER_BOSS := 5
const LEGACY_WIN_POINTS := 20
const LEGACY_WIN_POINTS_PER_GRUDGE := 10
## The unlocks (ids are keys in legacy.json: never rename). kind: &"start" (applied by
## GameState.reset() for a new run), &"stat" (Arcade state mods, GameState.get_run_mods()),
## &"rule" (read by a GameState getter), &"cosmetic" (looks only; can be switched off).
## `value` is the number the effect uses. Icons: res paths (drawn on the LEGACY cards).
const LEGACY_UNLOCKS: Array[Dictionary] = [
	{"id": &"nest_egg", "name": "Nest Egg", "desc": "Start every run with +40 coins.", "cost": 10, "kind": &"start", "value": 40, "icon": "res://assets/sprites/ui/hd/coin.png"},
	{"id": &"woodpile", "name": "Woodpile", "desc": "Start every run with +20 wood.", "cost": 10, "kind": &"start", "value": 20, "icon": "res://assets/sprites/ui/hd/wood.png"},
	{"id": &"scavenger", "name": "Scavenger", "desc": "Supply crates hold +30% coins.", "cost": 12, "kind": &"stat", "value": 1.3, "icon": "res://assets/sprites/ui/medals/silver_crate.png"},
	{"id": &"quick_feet", "name": "Quick Feet", "desc": "Walk 8% faster.", "cost": 15, "kind": &"stat", "value": 1.08, "icon": "res://assets/sprites/ui/hd/up_boots.png"},
	{"id": &"thick_cap", "name": "Thick Cap", "desc": "+20 max HP.", "cost": 15, "kind": &"stat", "value": 20, "icon": "res://assets/sprites/ui/icons/heart.png"},
	{"id": &"fertile_soil", "name": "Fertile Soil", "desc": "Your plants grow 15% faster.", "cost": 18, "kind": &"stat", "value": 1.15, "icon": "res://assets/sprites/ui/hd/up_fertilizer.png"},
	{"id": &"sidearm", "name": "Sidearm", "desc": "Start every run with a pistol.", "cost": 20, "kind": &"start", "value": &"pistol", "icon": "res://assets/sprites/ui/hd/tab_guns.png"},
	{"id": &"sturdy_hall", "name": "Sturdy Town Hall", "desc": "Your Town Hall has +60 HP.", "cost": 22, "kind": &"rule", "value": 60, "icon": "res://assets/sprites/ui/hd/up_walls.png"},
	{"id": &"town_charter", "name": "Town Charter", "desc": "The first Town Hall upgrade costs half.", "cost": 25, "kind": &"rule", "value": 0.5, "icon": "res://assets/sprites/ui/hd/town.png"},
	{"id": &"free_home", "name": "Housewarming", "desc": "Start with a free Mushroom Home (+2 villagers).", "cost": 30, "kind": &"start", "value": &"mushroom_home", "icon": "res://assets/sprites/ui/hd/villager.png"},
	{"id": &"lucky_start", "name": "Lucky Start", "desc": "Pick a free perk card at the start of every run.", "cost": 35, "kind": &"start", "value": 1, "icon": "res://assets/sprites/ui/medals/silver_cards.png"},
	{"id": &"head_start", "name": "Head Start", "desc": "Start with your Town Hall at level 2.", "cost": 60, "kind": &"start", "value": 2, "icon": "res://assets/sprites/ui/medals/silver_castle.png"},
	{"id": &"cap_gold", "name": "Golden Cap", "desc": "Cosmetic: paint your cap gold.", "cost": 20, "kind": &"cosmetic", "value": Color(1.0, 0.76, 0.18), "icon": "res://assets/sprites/ui/medals/gold_crown.png"},
	{"id": &"cap_purple", "name": "Royal Purple Cap", "desc": "Cosmetic: paint your cap purple.", "cost": 20, "kind": &"cosmetic", "value": Color(0.62, 0.32, 0.95), "icon": "res://assets/sprites/ui/medals/silver_star.png"},
	{"id": &"fireworks", "name": "Dawn Fireworks", "desc": "Cosmetic: fireworks over your Town Hall at every dawn you survive.", "cost": 12, "kind": &"cosmetic", "value": 5, "icon": "res://assets/sprites/ui/medals/gold_star.png"},
]
## The free Mushroom Home goes on this lot (a VillageSite* name = save key).
const LEGACY_FREE_HOME_SITE := "VillageSite4"
## Cosmetics that can't be on together (one cap colour at a time).
const LEGACY_EXCLUSIVE_COSMETICS: Array[StringName] = [&"cap_gold", &"cap_purple"]

# --- v0.9 [VS] local co-op / versus: add below ---
const _V09_VS_SECTION := true
## Co-op: player 2 is a Buddy (scenes/coop/buddy/), a second red mushroom.
## Its max HP = the player's (upgrades, perks and buffs included) x this.
const BUDDY_HP_MULT := 1.0
## Seconds a knocked-out buddy waits before popping up in front of the Town Hall.
const BUDDY_RESPAWN_SEC := 5.0
## Where the buddy appears next to player 1 (joining, going through a door) and
## next to the Town Hall spawn point (respawn).
const BUDDY_SPAWN_OFFSET := Vector2(54, 8)
const BUDDY_RESPAWN_OFFSET := Vector2(64, 18)
## Pad aim assist of the buddy: cone (degrees either side of the aim) and reach
## (x the weapon's reach). Player 1's keyboard assist is GUN_AIM_ASSIST_DEG.
const BUDDY_AIM_ASSIST_DEG := 28.0
const BUDDY_AIM_ASSIST_RANGE := 1.0
## Melee swings and bow shots also snap to an enemy this close to the aim line.
const BUDDY_MELEE_ASSIST_DEG := 40.0
## Fallback look (until the ID stream's "buddy" sheet exists): the player sheet with
## its red cap hue-shifted to yellow-orange (buddy_cap.gdshader).
const BUDDY_CAP_HUE_SHIFT := 0.105
## Name tags over the heads in a 2-player game.
const P1_TAG_COLOR := Color(1.0, 0.42, 0.36)
const P2_TAG_COLOR := Color(1.0, 0.8, 0.26)
const P2_BLUE_TAG_COLOR := Color(0.5, 0.74, 1.0)
## A pad button press counts as "player 2 joins" (A / START on a free pad).
const P2_JOIN_BUTTONS: Array[int] = [JOY_BUTTON_A, JOY_BUTTON_START]
## Versus: player 2 drives the blue neighbor at night (scenes/coop/versus/neighbor_pilot.gd).
## Walk speed x (the AI's NEIGHBOR_SPEED is slower than you on purpose).
const VS_NEIGHBOR_SPEED_MULT := 1.2
## P2's melee: wind-up = the AI's (GameState.get_neighbor_windup_sec()) x this, hit
## circle radius, cooldown after the last swing of a combo, push.
const VS_WINDUP_MULT := 0.7
const VS_SWING_REACH := 48.0
const VS_ATTACK_COOLDOWN := 0.5
const VS_SWING_KNOCKBACK := 220.0
## Pressing attack again within this window after a landed swing chains a quick
## follow-up (DUEL_COMBO_WINDUP_SEC tell), up to VS_COMBO_HITS swings in a row.
const VS_COMBO_WINDOW_SEC := 0.6
const VS_COMBO_HITS := 3
## Button presses made while busy (a tell, a roll) wait this long to happen.
const VS_INPUT_BUFFER_SEC := 0.22
const VS_DODGE_COOLDOWN := 1.2
## Spore bomb (LB / special): cooldown, how far it flies when nobody is in the aim
## cone, and the cone (degrees) in which it homes in on a red target.
const VS_BOMB_COOLDOWN := 6.0
const VS_BOMB_THROW_RANGE := 260.0
const VS_BOMB_ASSIST_DEG := 35.0
## Gun (from the night he has one, RB toggles it): a short laser tell, then the burst.
const VS_GUN_AIM_SEC := 0.35
const VS_GUN_COOLDOWN := 1.6
const VS_GUN_ASSIST_DEG := 18.0
## By day his AI farms; P2 may walk him around: the AI takes over again after this
## many seconds without P2 input.
const VS_DAY_HANDBACK_SEC := 4.0
## Versus scoring (P2 = blue): points for knocking out player 1, wrecking a
## village building, flattening the Town Hall; player 1 scores per neighbor KO.
const VS_POINTS_P1_KO := 100
const VS_POINTS_WRECK := 50
const VS_POINTS_TOWN_HALL := 500
const VS_POINTS_NEIGHBOR_KO := 100
## Split screen: P2's half is the right one; a dark seam this wide between them.
const SPLIT_SEAM_PX := 6.0
const SPLIT_SEAM_COLOR := Color(0.06, 0.04, 0.03)

# --- v0.9 [ONB] tutorial + HUD reveal: add below ---
const _V09_ONB_SECTION := true
## Guided first day (Main/Tutorial). On day 1 the clock never drops below this many
## seconds left until the farm + shop steps are done ("the day waits for you").
const ONB_DAY_HOLD_SEC := 25.0
## ...but at most this long in total (can't afford anything?), then the day goes on.
const ONB_DAY_HOLD_MAX_SEC := 150.0
## The "night is coming" step starts this many seconds before dusk.
const ONB_DUSK_WARN_SEC := 14.0
## A finished step shows "NICE!" this long before the next one shows.
const ONB_STEP_GAP_SEC := 1.4
## After the first dawn: wait for the banner + night report before the Town Hall step.
const ONB_DAWN_DELAY_SEC := 4.0
## Info-only steps (the last one) close by themselves after this (or on a click).
const ONB_INFO_STEP_SEC := 8.0
## World px to walk for the first step.
const ONB_WALK_DISTANCE := 170.0
## First-time hints: seconds on screen, quiet time after a world loads, and how
## close to an empty lot you must be for the "build here" hint.
const ONB_HINT_SEC := 7.5
const ONB_HINT_START_DELAY_SEC := 5.0
const ONB_LOT_HINT_DISTANCE := 150.0
## HUD clutter limits: the same toast text again within this many seconds only bumps
## the one on screen; at most ONB_TOAST_MAX toasts at once (the rest wait in a queue of
## ONB_TOAST_QUEUE_MAX); "X is under attack!" at most once per this many seconds overall.
const ONB_TOAST_DEDUPE_SEC := 4.0
const ONB_TOAST_MAX := 3
const ONB_TOAST_QUEUE_MAX := 4
const ONB_ATTACK_ALERT_GLOBAL_SEC := 3.0
## A message stays at least this long before the next one replaces it (queue of 3).
const ONB_MESSAGE_MIN_SEC := 1.4
const ONB_MESSAGE_QUEUE_MAX := 3
## Big banners queue (one at a time); more than this waiting drops the oldest.
const ONB_BANNER_QUEUE_MAX := 3
## Callouts while a menu is open: smaller, see-through, and only ko/troll/epic ones.
const ONB_CALLOUT_MENU_SCALE := 0.55
const ONB_CALLOUT_MENU_ALPHA := 0.55
## During a tutorial step: at most this many callouts on screen.
const ONB_CALLOUT_TUTORIAL_MAX := 1
## HUD part pop-in time.
const ONB_REVEAL_POP_SEC := 0.5

# --- v0.9 [PAD] controller, Steam Deck, Steam: add below ---
const _V09_PAD_SECTION := true
## Steam (Platform, only when GodotSteam is installed). 0 = Steam off (itch.io, editor,
## tests). Put the real App ID here before a Steam build (docs/STEAM.md).
const STEAM_APP_ID := 0
## Steam leaderboard that gets the best score of every run (Platform.submit_score()).
const STEAM_LEADERBOARD := "high_score"
## Rich presence ("Day 4 - farming") is refreshed this often (s).
const STEAM_PRESENCE_SEC := 5.0
## Menus with a pad: the left stick counts as a direction past this, and a held
## direction (stick or D-pad) repeats like a key: first after DELAY, then every SEC.
const PAD_NAV_DEADZONE := 0.5
const PAD_NAV_REPEAT_DELAY := 0.38
const PAD_NAV_REPEAT_SEC := 0.11
## Right-stick aim: after the stick is let go you keep aiming that way this long, then
## the aim follows your walk direction again (like keyboard play).
const PAD_AIM_HOLD_SEC := 0.45
## Aim assist while aiming with the right stick: a narrower cone than the walk-direction
## assist (GUN_AIM_ASSIST_DEG) but the full reach of the gun.
const PAD_AIM_ASSIST_DEG := 14.0
const PAD_AIM_ASSIST_RANGE := 1.0
## The camera leans this far (px) toward the right stick (the mouse uses GUN_CAMERA_LEAD).
const PAD_CAMERA_LEAD := 40.0
## The pad reticle sits this far (px) along your aim when no target is locked.
const PAD_RETICLE_DIST := 118.0
## Rumble [weak motor, strong motor, seconds] (Controls; scaled, off in settings).
const RUMBLE_HURT := [0.35, 0.55, 0.2]
## Extra strong-motor strength per point of damage you take (capped at 1).
const RUMBLE_HURT_PER_DAMAGE := 0.012
const RUMBLE_HIT := [0.18, 0.0, 0.05]
const RUMBLE_CRIT := [0.32, 0.18, 0.09]
const RUMBLE_KO := [0.45, 0.35, 0.16]
const RUMBLE_KNOCKED_OUT := [0.8, 0.95, 0.45]
const RUMBLE_SLAM := [0.6, 0.85, 0.3]
## Explosions: full strength on top of you, nothing past this distance (px).
const RUMBLE_BOOM := [0.5, 0.9, 0.28]
const RUMBLE_BOOM_RANGE := 700.0
## Your own gun shots rumble by recoil: weak = recoil / this (heavy guns also the strong motor).
const RUMBLE_SHOT_RECOIL := 650.0
const RUMBLE_SHOT_SEC := 0.07

# --- v0.9 [SHIP] demo, playtest log, release: add below ---
const _V09_SHIP_SECTION := true
## Demo builds (custom feature "demo", see export_presets.cfg): the dawn after this night
## shows "Thanks for playing the demo" (Main/Demo). The full game ignores it.
const DEMO_LAST_NIGHT := 3
## Seconds of the new morning before that screen (the dawn autosave goes first).
const DEMO_END_DELAY_SEC := 2.5
## Playtest log (Playtest autoload): on in debug builds and builds with the custom
## feature "playtest". One JSON file per session + F8 feedback notes in this folder.
const PLAYTEST_DIR := "user://playtest"
const PLAYTEST_LOG_VERSION := 1
## The open log is rewritten this often (and at every dawn/dusk, game over, exit).
const PLAYTEST_AUTOSAVE_SEC := 30.0
## Timeline lines kept per log (oldest dropped first).
const PLAYTEST_MAX_TIMELINE := 600
## "Cause of death": the nearest enemy within this distance when you are knocked out,
## or a blue blast that went off this recently.
const PLAYTEST_CAUSE_RADIUS := 360.0
const PLAYTEST_BLAST_MEMORY_SEC := 0.6


# =============================================================================
# v0.10 "More to do, more to defend" (swarm build; see docs/swarm/BRIEF_v10.md)
# =============================================================================

# --- v0.10 [CORE] (lead groundwork) -------------------------------------------------------
## The town area is a room in the same world, like the interiors (decision 0007).
const TOWN_AREA_ORIGIN := Vector2(6600, 0)

# --- v0.10 [FARM] flower kinds, watering can + well, sprinkler: add below ---
## Flower kinds live in data/flowers/flower_catalog.gd (one line per kind: seed cost,
## growing time, thirst, yield, twist). The daisy keeps SEED_COST, GROWTH_STAGE_SEC,
## WATER_LASTS_SEC and FLOWERS_PER_SPOT above.
## Upgrade that unlocks the kinds (one per level, in FlowerCatalog.ORDER).
const SEED_CATALOG_UPGRADE := &"farm_seed_catalog"
## Thornrose: damage to whoever tramples or steals it (from the "growing" stage on),
## + per day so it keeps up with the raiders. A thief it knocks out takes nothing.
const FLOWER_THORN_DAMAGE := 18
const FLOWER_THORN_DAMAGE_PER_DAY := 3
const FLOWER_THORN_KNOCKBACK := 150.0
## Watering can: pours it holds (one E on a plant = one pour, splash included), and
## how many more per Big Watering Can level. Helpers, villagers and sprinklers don't use it.
const CAN_BASE_POURS := 12
const CAN_POURS_PER_LEVEL := 6
## The HUD gauge turns red (and the well shows a drop) at or below this fraction.
const CAN_LOW_FRACTION := 0.25
## The well: pours per pull, seconds per pull (hold E keeps pulling), reach of its E.
const WELL_PULL_POURS := 6
const WELL_PULL_SEC := 0.4
## Where the well stands (world px; between the homestead fields and the shop).
const WELL_POSITION := Vector2(-4, 652)
## Sprinkler building, per level (index = level - 1): seconds between pulses, thirsty
## spots watered per pulse, and how many of the nearest unlocked fields it reaches.
const SPRINKLER_INTERVAL_SEC: Array[float] = [10.0, 8.0, 6.0]  # v0.13.1: x2 with FARM_PACE
const SPRINKLER_SPOTS: Array[int] = [2, 3, 4]
const SPRINKLER_FIELDS: Array[int] = [1, 2, 5]
## Seconds the little water arc flies from the pipe to the plant.
const SPRINKLER_ARC_SEC := 0.55

# --- v0.10 [DAY] fishing, foraging; new perks, medals, goals: add below ---
const _V10_DAY_SECTION := true
## FISHING (scenes/day/pond). One catch = cast + wait for the bite + the timing bar + reel
## in: 6 to 12 seconds. Fish only bite by day.
const FISH_CAST_SEC := 0.7
## Seconds until the bite: random between x and y, x the perk stat "fish_bite_time", sooner
## with the rod upgrade (data/upgrades/day_fishing_rod.tres), never under FISH_BITE_WAIT_MIN_SEC.
const FISH_BITE_WAIT_SEC := Vector2(4.5, 9.0)  # v0.13.1: was 3.2..6.4 (longer days)
const FISH_BITE_WAIT_MIN_SEC := 1.7
## The timing bar stays FISH_METER_SEC; its marker sweeps FISH_METER_SPEED bar lengths per
## second (x the fish's "speed"). A strike inside the zone = caught; inside its gold middle
## (FISH_GOLD_PART of the zone) = a BIG one (coins x FISH_BIG_COINS_MULT). The zone starts
## somewhere between FISH_ZONE_RANGE.x and .y of the bar and never gets wider than FISH_ZONE_MAX.
const FISH_METER_SEC := 3.2
const FISH_METER_SPEED := 1.0
const FISH_GOLD_PART := 0.32
const FISH_ZONE_MAX := 0.6
const FISH_ZONE_RANGE := Vector2(0.12, 0.88)
const FISH_BIG_COINS_MULT := 1.5
const FISH_REEL_SEC := 0.6
## Catches pay FISH_COINS_PER_DAY more per day survived (like crates), + the rod upgrade.
const FISH_COINS_PER_DAY := 0.08
## You fish from the dock: stand within FISH_REACH px of the fishing spot. Walk further than
## FISH_LEASH from where you cast and the line comes in.
const FISH_REACH := 46.0
const FISH_LEASH := 30.0
## What bites. weight = how often, coins = pay on day 1, zone = width of the catch zone (part
## of the bar), speed = marker speed factor. rarity: common / rare / epic / legendary are
## fish (they count for the fish medals); "junk" and "treasure" are not.
const FISH_KINDS := {
	&"minnow": {"name": "Minnow", "rarity": &"common", "weight": 38, "coins": 3, "zone": 0.32, "speed": 0.9},
	&"perch": {"name": "Pond Perch", "rarity": &"common", "weight": 28, "coins": 5, "zone": 0.29, "speed": 1.0},
	&"carp": {"name": "Fat Carp", "rarity": &"rare", "weight": 16, "coins": 9, "zone": 0.25, "speed": 1.15},
	&"pike": {"name": "Grumpy Pike", "rarity": &"epic", "weight": 8, "coins": 16, "zone": 0.21, "speed": 1.35},
	&"koi": {"name": "Golden Koi", "rarity": &"legendary", "weight": 2, "coins": 40, "zone": 0.17, "speed": 1.6},
	&"boot": {"name": "Old Boot", "rarity": &"junk", "weight": 5, "coins": 1, "zone": 0.4, "speed": 0.8},
	&"treasure": {"name": "Sunken Treasure", "rarity": &"treasure", "weight": 3, "coins": 30, "zone": 0.22, "speed": 1.25},
}
const FISH_NOT_FISH: Array[StringName] = [&"junk", &"treasure"]
## Arcade: points per coin of the catch, 1 XP per this many coins (at least FISH_XP_MIN).
const FISH_SCORE_PER_COIN := 10
const FISH_COINS_PER_XP := 2
const FISH_XP_MIN := 2

## FORAGING (scenes/day/forage). FORAGE_SPOTS_PER_DAY spots (x..y) appear at dawn on free
## grass inside FORAGE_AREA, at least FORAGE_MIN_SPACING apart and FORAGE_CLEARANCE away from
## anything solid or usable. They stay until picked or the next dawn.
const FORAGE_SPOTS_PER_DAY := Vector2i(6, 8)
const FORAGE_AREA := Rect2(-1370, 520, 2590, 350)
const FORAGE_MIN_SPACING := 170.0
const FORAGE_CLEARANCE := 34.0
const FORAGE_PICK_SEC := 0.3
## What grows. weight = how often; coins / wood / heal = what one pick gives on day 1 (coins
## grow FORAGE_COINS_PER_DAY per day; everything x the perk stat "forage_reward" and the
## basket upgrade). The truffle is the rare special find: at most FORAGE_MAX_TRUFFLES a day.
## No mushrooms: they are people here.
const FORAGE_KINDS := {
	&"berries": {"name": "Berries", "weight": 34, "coins": 4, "wood": 0, "heal": 5},
	&"herbs": {"name": "Wild Herbs", "weight": 28, "coins": 2, "wood": 0, "heal": 15},
	&"acorns": {"name": "Acorns", "weight": 30, "coins": 1, "wood": 3, "heal": 0},
	&"truffle": {"name": "Truffle", "weight": 8, "coins": 25, "wood": 0, "heal": 0},
}
const FORAGE_MAX_TRUFFLES := 1
const FORAGE_COINS_PER_DAY := 0.08
## Arcade: points and XP per pick (the truffle x FORAGE_TRUFFLE_SCORE_MULT).
const FORAGE_SCORE := 40
const FORAGE_XP := 4
const FORAGE_TRUFFLE_SCORE_MULT := 6

## New perks (data/perks/perk_effects.gd).
const FISH_FRY_HEAL := 12                 # Fish Fry: HP per fish caught, per stack
const GOLDEN_HOOK_BONUS := 0.5            # Golden Hook: extra coins for a BIG catch, per stack
const PACK_RAT_WOOD := 2                  # Pack Rat: wood per forage pick, per stack

# --- v0.10 [HOME] furniture, storage chest: add below ---
## The floor of the red house is a grid of cells (room-local px; the room is 960 x 540 and
## the grid is exactly its walk rect). Every furniture piece has a fixed spot on it
## (data/furniture/furniture_catalog.gd); solid pieces fill whole cells.
const HOME_GRID_ORIGIN := Vector2(30, 250)
const HOME_CELL := Vector2(60, 45)
const HOME_GRID_SIZE := Vector2i(15, 6)
## Floor cells of the fixtures (Rect2i(col, row, cols, rows)): the bed, the flower chest, the
## catalog table. Nothing can be put there.
const HOME_FIXTURE_CELLS: Array[Rect2i] = [Rect2i(0, 0, 4, 2), Rect2i(4, 0, 2, 1), Rect2i(10, 0, 3, 1)]
## Cells that stay free of SOLID furniture (rugs may lie there): in front of the bed, the chest,
## the fireplace and the catalog table, and the way in from the door.
const HOME_KEEP_CLEAR_CELLS: Array[Rect2i] = [Rect2i(0, 2, 4, 1), Rect2i(4, 1, 2, 1), Rect2i(6, 0, 3, 1),
	Rect2i(10, 1, 3, 1), Rect2i(6, 4, 3, 2)]
## The cell you arrive on: every free cell must stay reachable from it (no walled-off corners).
const HOME_ENTRY_CELL := Vector2i(7, 4)
## The wall above the floor is one row of narrow cells for shelves, clocks and pictures.
const HOME_WALL_ORIGIN_X := 30.0
const HOME_WALL_CELL_W := 30.0
const HOME_WALL_CELLS := 30
## Wall cells taken by the window + fireplace and by the bookcase (first..last, inclusive).
const HOME_WALL_BLOCKED: Array[Vector2i] = [Vector2i(5, 17), Vector2i(26, 29)]
## Room y of the wall's foot: wall pieces are sorted as if they stood there (behind the floor).
const HOME_WALL_LINE_Y := 228.0
## Room y where the free wall starts (under the ceiling beam): the top of a wall cell.
const HOME_WALL_TOP_Y := 70.0
## A solid piece's body inside its cells: side margin, and how far above the cells' bottom edge
## its feet stand / how deep the body is (a free row between two pieces stays walkable).
const HOME_BODY_SIDE_MARGIN := 6.0
const HOME_BODY_FEET_INSET := 4.0
const HOME_BODY_DEPTH := 30.0
## Somebody standing where a bought solid piece appears is moved this far (px) clear of it.
const HOME_CHARACTER_MARGIN := 13.0
## Selling a piece back gives this share of its price (coins and wood, rounded down).
const HOME_SELL_REFUND := 0.5
## Comfort = the comfort of every piece you own. Each point gives
## this much max health (GameState.get_player_max_hp())...
const HOME_COMFORT_HP_PER_POINT := 2
## ...and room in the flower chest: base + per point (GameState.get_chest_capacity()).
const HOME_CHEST_BASE_CAPACITY := 30
const HOME_CHEST_CAPACITY_PER_COMFORT := 5
## The chest menu's "STORE 10" / "TAKE 10" buttons.
const HOME_CHEST_STEP := 10

# --- v0.10 [RAID] field raids, trampling, his village as a target, blue camp art: add below ---
const _RAID_SECTION := true
## FIELD THIEVES (Main/Raid, scenes/raid/). From night RAID_THIEVES_FROM_NIGHT on, a few of
## his minions sneak out of his house to YOUR fields. A thief picks blooms
## (CropSpot.steal_bloom) and carries them home; a stomper tramples growing plants
## (CropSpot.trample). Knock one out and he drops what he carries (a flower bundle you
## can pick up). They only come when there is something to take.
## How many tonight (GameState.get_field_thief_count()): BASE, +1 every EVERY_NIGHTS nights
## after the first thief night, + the difficulty's offset (EASY..BRUTAL), 0..MAX.
const RAID_THIEVES_FROM_NIGHT := 2
const RAID_THIEVES_BASE := 1
const RAID_THIEVES_EVERY_NIGHTS := 3
const RAID_THIEVES_MAX := 4
const RAID_THIEVES_BY_DIFFICULTY: Array[int] = [-1, 0, 1, 1]
## Every Nth thief of a night tramples instead of stealing (0 = never). A thief who finds
## no blooms tramples too.
const RAID_STOMPER_EVERY := 3
## Seconds: the first thief after dusk, then one every GAP; none in the last END_MARGIN.
const RAID_THIEF_FIRST_DELAY_SEC := 7.0
const RAID_THIEF_GAP_SEC := 6.0
const RAID_THIEF_END_MARGIN_SEC := 12.0
## Walking speed (you run 240): sneaking in, and slower with a full sack.
const RAID_THIEF_SPEED := 165.0
const RAID_THIEF_CARRY_SPEED := 120.0
## Thieves are weaker than a fighting minion (x GameState.get_minion_max_hp()).
const RAID_THIEF_HP_MULT := 0.7
## Seconds to pick one bloom / to stomp one plant flat (the tell: he bends down / hops).
const RAID_THIEF_PICK_SEC := 1.1
const RAID_STOMP_SEC := 0.75
## Blooms a thief takes / plants a stomper flattens before he heads home.
const RAID_THIEF_BLOOMS := 2
const RAID_STOMPER_PLANTS := 3
## Where thieves come out and where they carry the loot: his front door (world px).
const RAID_THIEF_HOME := Vector2(962, 889)
## The dropped flower bundle: seconds it lies there (it blinks for the last 3).
const RAID_BUNDLE_LIFETIME_SEC := 20.0
## Score for stopping a thief / a field raider (on top of the KO score).
const RAID_THIEF_STOPPED_SCORE := 300

## FIELD RAIDERS: from night RAID_FIELD_RAIDERS_FROM_NIGHT a share of every raid wave
## (rounded up, at most MAX_PER_WAVE, only the kinds listed) heads for your fields first:
## each stomps up to RAID_FIELD_RAIDER_STOMPS plants, then joins the raid. Hit one, or stand
## within GIVE_UP_RANGE, and he forgets the plants and fights you.
const RAID_FIELD_RAIDERS_FROM_NIGHT := 3
const RAID_FIELD_RAIDER_SHARE := 0.25
const RAID_FIELD_RAIDERS_MAX_PER_WAVE := 2
const RAID_FIELD_RAIDER_KINDS: Array[StringName] = [&"grunt", &"shield"]
const RAID_FIELD_RAIDER_STOMPS := 3
const RAID_FIELD_RAIDER_GIVE_UP_RANGE := 100.0

## HIS VILLAGE AS A TARGET (scenes/village/blue_camp/blue_building.gd). His huts and the
## Spore Sentry have health at night. Kinds: &"hut", &"sentry".
## Max HP = base + per blue village level above 1 (x difficulty and grudge, in GameState).
const RAID_BLUE_BUILDING_HP := {&"hut": 110, &"sentry": 90}
const RAID_BLUE_BUILDING_HP_PER_LEVEL := {&"hut": 35, &"sentry": 30}
## Loot for wrecking one: coins (+ per blue village level above 1; x blood moon, difficulty
## and grudge like KO coins), wood, score.
const RAID_WRECK_COINS := {&"hut": 18, &"sentry": 22}
const RAID_WRECK_COINS_PER_LEVEL := 4
const RAID_WRECK_WOOD := {&"hut": 5, &"sentry": 4}
const RAID_WRECK_SCORE := {&"hut": 600, &"sentry": 700}
## A wrecked building stands again at the Nth dawn after the night it fell (2 = it is still
## a ruin the whole next day AND the next night).
const RAID_REBUILD_DAWNS := {&"hut": 2, &"sentry": 2}
## Every hut that is still down sends this many raiders fewer per night (taken from the
## biggest waves, never the last raider of a wave), at most MAX raiders in all.
const RAID_WRECK_WAVE_CUT := 1
const RAID_WRECK_WAVE_CUT_MAX := 3

## HIS DEFENSE: the Spore Sentry (blue village Lv 2+, BlueCamp/Lv2Sentry) shoots at you at
## night when you come close: SPOT_SEC to notice you, a laser tell for AIM_SEC (it locks
## AIM_LOCK_SEC before the shot), then BURST slow blue bullets (dodge-roll through them),
## then COOLDOWN. It only shoots while you stand inside his village: east of
## RAID_SENTRY_ZONE_MIN_X (his farm plot and his house stay outside, so stealing his
## flowers and the house raid are as before).
const RAID_SENTRY_ZONE_MIN_X := 1270.0
const RAID_SENTRY_RANGE := 240.0
const RAID_SENTRY_SPOT_SEC := 0.8
const RAID_SENTRY_AIM_SEC := 0.9
const RAID_SENTRY_AIM_LOCK_SEC := 0.25
const RAID_SENTRY_BURST := 2
const RAID_SENTRY_BURST_GAP_SEC := 0.18
const RAID_SENTRY_COOLDOWN := 2.2
## Damage of one bullet = base + per night after the first (x the enemy damage multipliers).
const RAID_SENTRY_DAMAGE := 5
const RAID_SENTRY_DAMAGE_PER_NIGHT := 1
const RAID_SENTRY_BULLET_SPEED := 400.0

# --- v0.10 [RIVAL] the neighbor's economy, indoor ambush, more bosses: add below ---
## Notes: docs/swarm/v10-rival.md. Director: Main/Rival (scenes/rival/rival_director.gd);
## his body's side of it: the Neighbor's "Schemes" child (neighbor_schemes.gd).
## Per-difficulty arrays are [EASY, NORMAL, HARD, BRUTAL] like the DUEL tables.

## HE TRAMPLES YOUR FLOWERS at night (the owner's toggle). A deliberate trip: he walks to
## one of your fields, hops over a plant (the tell, RIVAL_TRAMPLE_TELL_SEC, a red ring on
## the spot) and stomps it flat (CropSpot.trample). Any hit of yours calls the trip off.
const NEIGHBOR_TRAMPLES_FLOWERS := true
## Trips per night and plants per trip.
const RIVAL_TRAMPLE_TRIPS: Array[int] = [0, 1, 1, 2]
const RIVAL_TRAMPLE_SPOTS: Array[int] = [0, 3, 4, 5]
## From this night on, and when in the night (fraction of the night gone) a trip may start.
const RIVAL_TRAMPLE_FROM_NIGHT := 2
const RIVAL_TRAMPLE_AT: Array[float] = [0.3, 0.65]
const RIVAL_TRAMPLE_TELL_SEC := 0.75
## A breather between two stomps (he looks for the next plant).
const RIVAL_TRAMPLE_GAP_SEC := 0.25
const RIVAL_TRAMPLE_HOP := 30.0
## Hitting him out of a trip: his attack waits this long (your free hits).
const RIVAL_TRAMPLE_STAGGER_SEC := 0.5
## He gives up a trip when the walk to the next plant takes longer than this (jammed).
const RIVAL_TRAMPLE_WALK_TIMEOUT_SEC := 22.0

## HIS PURSE: coins he earns each night and spends at dawn (GameState.get_extra(&"rival")).
## Pocket money per night out (+ growth per night)...
const RIVAL_COINS_PER_NIGHT := 8
const RIVAL_COINS_PER_NIGHT_GROWTH := 1
## ...per flower he picks on his own plot, per flower his side steals from yours
## (Events.crop_stolen), per HP his side takes off you and your Town Hall at night...
const RIVAL_COINS_PER_FARM_FLOWER := 2
const RIVAL_COINS_PER_STOLEN_FLOWER := 4
const RIVAL_COINS_PER_DAMAGE := 0.2
## ...at most this much from damage a night, and this much in all a night (+ per night).
const RIVAL_DAMAGE_INCOME_CAP := 16
const RIVAL_INCOME_CAP := 36
const RIVAL_INCOME_CAP_PER_NIGHT := 3
## Knock him out at night and he drops this share of his purse (keep him poor!).
const RIVAL_KO_LOSS := 0.2
## The dawn message about his shopping waits this long (the dawn banner comes first).
const RIVAL_ANNOUNCE_DELAY_SEC := 4.0
## Upgrades he may buy per dawn (the cap that keeps it fair), from this day on.
const RIVAL_BUYS_PER_DAWN: Array[int] = [1, 1, 1, 2]
const RIVAL_SHOP_FROM_DAY := 2
## What he can buy. cost = cost + cost_step x (levels he has of it); value per level:
## toughness / strength / speed are fractions added to his health / damage / walk speed,
## minions = extra thugs at his side each night, trick = his next dirty trick
## (RIVAL_TRICKS in order). The numbers multiply with difficulty and grudge in GameState.
const RIVAL_UPGRADES := {
	&"toughness": {"name": "Thick Cap", "text": "+8% health", "max": 4, "cost": 30, "cost_step": 14, "value": 0.08},
	&"strength": {"name": "Heavy Fists", "text": "+6% damage", "max": 4, "cost": 32, "cost_step": 14, "value": 0.06},
	&"trick": {"name": "Dirty Trick", "text": "a new trick", "max": 2, "cost": 40, "cost_step": 26, "value": 1.0},
	&"speed": {"name": "Quick Feet", "text": "+5% speed", "max": 3, "cost": 28, "cost_step": 16, "value": 0.05},
	&"minions": {"name": "Hired Thugs", "text": "+1 thug at night", "max": 2, "cost": 44, "cost_step": 30, "value": 1.0},
}
## He shops in this order, starting after the last thing he bought (so you can guess).
const RIVAL_UPGRADE_ORDER: Array[StringName] = [&"toughness", &"strength", &"trick", &"speed", &"minions"]
## His tricks, in the order the "trick" upgrade unlocks them.
const RIVAL_TRICKS: Array[StringName] = [&"snack", &"twin_bombs"]
const RIVAL_TRICK_NAMES := {&"snack": "Flower Snack", &"twin_bombs": "Twin Bombs"}
const RIVAL_TRICK_TEXTS := {&"snack": "eats a flower to heal when he is hurt (hit him to stop it)",
	&"twin_bombs": "throws two spore bombs in a row"}
## FLOWER SNACK: once per life below RIVAL_SNACK_AT health he stops and munches for
## RIVAL_SNACK_SEC (the tell), then heals RIVAL_SNACK_HEAL of his health. A hit stops it.
const RIVAL_SNACK_AT := 0.35
const RIVAL_SNACK_SEC := 1.3
const RIVAL_SNACK_HEAL := 0.25
## TWIN BOMBS: the second bomb's wind-up, and how far from the first it lands at least.
const RIVAL_TWIN_BOMB_WINDUP_SEC := 0.24
const RIVAL_TWIN_BOMB_SPREAD := 110.0
## HIRED THUGS: where they show up around his home at nightfall.
const RIVAL_THUG_OFFSETS: Array[Vector2] = [Vector2(-46, 30), Vector2(46, 34), Vector2(0, 52)]

## INDOORS: he follows you into a room at night. If he was after you (chasing, or within
## RIVAL_DOOR_NOTICE_RANGE of the door) he comes at once; if you hide inside he comes after
## RIVAL_HIDE_PATIENCE_SEC. He bangs on the door for RIVAL_DOOR_KNOCK_SEC first (the tell;
## his own house: RIVAL_DOOR_KNOCK_HOME_SEC), waits RIVAL_DOOR_GRACE_SEC after bursting in,
## and follows you out RIVAL_DOOR_FOLLOW_OUT_SEC after you leave. No gun, bombs or lunges
## in a room (the ambush pounce is the one lunge).
const RIVAL_DOOR_NOTICE_RANGE := 340.0
const RIVAL_HIDE_PATIENCE_SEC: Array[float] = [14.0, 9.0, 7.0, 5.0]
const RIVAL_DOOR_KNOCK_SEC := 1.6
const RIVAL_DOOR_KNOCK_HOME_SEC := 0.8
const RIVAL_DOOR_GRACE_SEC := 0.7
const RIVAL_DOOR_FOLLOW_OUT_SEC := 0.9
## He shoves you this hard if you stand in the doorway when he bursts in.
const RIVAL_DOOR_SHOVE := 320.0
const RIVAL_INDOOR_SPEED_MULT := 0.9

## AMBUSH: some nights he slips into his own house at dusk and hides (you are told he
## went in, and his door's prompt says it is too quiet). Sneak in and he waits until you come close to his
## hiding place, loot the chest or RIVAL_AMBUSH_PATIENCE_SEC pass; then the table rattles
## for RIVAL_AMBUSH_TELL_SEC (the tell) and he pounces. Nobody came after
## RIVAL_AMBUSH_WAIT (fraction of the night)? He comes out and marches as usual.
const RIVAL_AMBUSH_FROM_NIGHT := 2
const RIVAL_AMBUSH_CHANCE: Array[float] = [0.0, 0.3, 0.4, 0.5]
const RIVAL_AMBUSH_WAIT := 0.4
const RIVAL_AMBUSH_TRIGGER_RANGE := 150.0
const RIVAL_AMBUSH_PATIENCE_SEC := 4.5
const RIVAL_AMBUSH_TELL_SEC := 0.9
## Coins for knocking him out in the fight his ambush started (x the KO reward rules).
const RIVAL_AMBUSH_WIN_COINS := 20
## Where he hides in his room if the scene has no "HidingSpot" marker (room pixels).
const RIVAL_AMBUSH_HIDING_SPOT := Vector2(330, 322)
## The pounce out of his hiding place: seconds in the air (a ring marks the landing),
## how high, how wide the landing hits.
const RIVAL_POUNCE_SEC := 0.55
const RIVAL_POUNCE_HEIGHT := 70.0
const RIVAL_POUNCE_RADIUS := 44.0
## He gives up walking to a door after this long (jammed somewhere).
const RIVAL_DOOR_WALK_TIMEOUT_SEC := 14.0

## BOSSES: every blood moon after the first adds one move to the boss's set, in this order
## (leap = jumps on you over a target ring, barrage = a volley of spore bombs with rings).
## From the second blood moon the boss may be a variant: RIVAL_BOSS_VARIANT_EVERY-th blood
## moons bring MEGA MOLD (never on the Final Night).
const RIVAL_BOSS_MOVES: Array[StringName] = [&"leap", &"barrage"]
## What the intro message says about tonight's new move.
const RIVAL_BOSS_MOVE_TEXTS := {&"leap": "MEGA LEAP (get out of the ring!)", &"barrage": "SPORE BARRAGE (keep moving!)"}
## How often a learned move replaces the slam / charge he would have picked.
const BOSS_EXTRA_MOVE_CHANCE := 0.45
const RIVAL_BOSS_KINDS: Array[StringName] = [&"mega_blue", &"mega_mold"]
const RIVAL_BOSS_NAMES := {&"mega_blue": "MEGA BLUE", &"mega_mold": "MEGA MOLD"}
const RIVAL_BOSS_VARIANT_EVERY := 2
## LEAP: the ring follows you for the first BOSS_LEAP_LOCK_AT of the tell, then locks; he
## jumps (BOSS_LEAP_AIR_SEC in the air) and lands on it.
const BOSS_LEAP_WINDUP_SEC := 1.1
const BOSS_LEAP_LOCK_AT := 0.55
const BOSS_LEAP_AIR_SEC := 0.5
const BOSS_LEAP_MIN_RANGE := 170.0
const BOSS_LEAP_MAX_RANGE := 560.0
const BOSS_LEAP_RADIUS := 105.0
const BOSS_LEAP_DAMAGE := 15
const BOSS_LEAP_KNOCKBACK := 460.0
const BOSS_LEAP_HEIGHT := 150.0
const BOSS_LEAP_RECOVER_SEC := 0.8
## BARRAGE: bombs in a volley, the wind-up before the first, the gap between throws,
## how far around you they scatter. Each bomb is a spore bomb (ring, flight, fuse).
const BOSS_BARRAGE_BOMBS := 4
const BOSS_BARRAGE_WINDUP_SEC := 0.7
const BOSS_BARRAGE_GAP_SEC := 0.22
const BOSS_BARRAGE_SCATTER := 130.0
const BOSS_BARRAGE_DAMAGE := 11
const BOSS_BARRAGE_RADIUS := 78.0
const BOSS_BARRAGE_RECOVER_SEC := 0.7
## He only throws from this far away.
const BOSS_BARRAGE_MIN_RANGE := 120.0
## MEGA MOLD (the variant, own sheet boss_mega_mold.png): slower on his feet than MEGA
## BLUE but his moves come quicker, and he knows the barrage from the start. Same health
## and reward. MOLD_TINT recolours MEGA BLUE's sheet if the mold sheet is missing.
const MOLD_SPEED_MULT := 0.85
const MOLD_MOVE_COOLDOWN_MULT := 0.8
const MOLD_TINT := Color(0.62, 1.0, 0.5)

# --- v0.10 [ARMS] traps, guard snail, free walls, arrows: add below ---
## Build mode (the `build_mode` action): pieces go only on your side of the valley (the
## east edge of a footprint stays west of this x).
const ARMS_BUILD_MAX_X := 1050.0
## The ghost follows the mouse up to this far from you (px); with keys / the left stick
## it floats this far ahead of you.
const ARMS_BUILD_REACH := 150.0
const ARMS_BUILD_AHEAD := 46.0
## Pieces snap to this grid (world px).
const ARMS_GRID := Vector2(8, 8)
## You stand still this long after putting a piece down (hammer in hand).
const ARMS_PLACE_SEC := 0.12
## Share of a piece's price you get back when you pick it up with E, times what is left
## of it (HP of a wall, charges of a trap).
const ARMS_REFUND := 1.0
## Free px around a piece's footprint (buildings, other pieces), and how far a piece
## keeps from things you use with E (their centres).
const ARMS_CLEARANCE := 4.0
const ARMS_INTERACT_CLEARANCE := 30.0
## Pieces you may have standing at once, by village level 1..5.
const ARMS_PIECE_CAP: Array[int] = [6, 9, 12, 16, 20]
## Build-mode order (keys 1..3).
const ARMS_KINDS: Array[StringName] = [&"wall", &"spike_trap", &"mine"]
## Per piece: price (coins / wood), the village level that unlocks it, the footprint
## (world px; walls can be turned), and its own numbers. Read through
## GameState.get_arms_stat() / get_arms_cost() / get_arms_problem().
##   wall        hp
##   spike_trap  uses (snaps before it is used up), radius (trigger, ground px), damage,
##               slow (speed factor) for slow_sec, cooldown between snaps
##   mine        radius (trigger), fuse (sec), damage / blast_radius / knockback
const ARMS_PIECES := {
	&"wall": {&"coins": 0, &"wood": 6, &"unlock": 1, &"size": Vector2(58, 14), &"size_turned": Vector2(14, 44),
		&"hp": 110},
	&"spike_trap": {&"coins": 12, &"wood": 4, &"unlock": 1, &"size": Vector2(38, 20), &"uses": 6,
		&"radius": 21.0, &"damage": 14, &"slow": 0.45, &"slow_sec": 2.5, &"cooldown": 0.8},
	&"mine": {&"coins": 30, &"wood": 0, &"unlock": 2, &"size": Vector2(26, 16), &"uses": 1,
		&"radius": 34.0, &"damage": 60, &"blast_radius": 96.0, &"knockback": 460.0, &"fuse": 0.4},
}
## Piece stats that go through the perk stat "trap_damage".
const ARMS_DAMAGE_STATS: Array[StringName] = [&"damage"]
## Blue walkers that are no raiders (the neighbor, his minions, a boss) hurt a wall they
## stand against at night: this much every tick within this distance of its footprint
## (so nothing can be walled off for good). A boss does ARMS_BOSS_SHOVE_MULT times that.
const ARMS_WALL_SHOVE_DIST := 20.0
const ARMS_WALL_SHOVE_DAMAGE := 9
const ARMS_WALL_SHOVE_TICK := 0.8
const ARMS_BOSS_SHOVE_MULT := 4.0
## The guard snail (the "arms_guard_snail" upgrade, bought once): slow and very tough.
## It guards a circle (ground px) around its post beside your house.
const SNAIL_HP := 260
const SNAIL_DAMAGE := 9
const SNAIL_SPEED := 34.0
const SNAIL_BITE_COOLDOWN := 1.1
const SNAIL_BITE_RANGE := 34.0
const SNAIL_BITE_KNOCKBACK := 110.0
const SNAIL_GUARD_RADIUS := 240.0
const SNAIL_POST_OFFSET := Vector2(96, 36)
## The bow's quiver: arrows in a full one, arrows whittled from one piece of wood (R),
## and how long whittling takes.
const ARROW_QUIVER := 12
const ARROWS_PER_WOOD := 4
const ARROW_CRAFT_SEC := 0.9

# --- v0.10 [TOWN] the town area, shops, quests: add below ---
## THE TOWN (scenes/town/, decision 0007: a room in the same world; notes docs/swarm/v10-town.md).
## The street: room size and where you can walk, relative to TOWN_AREA_ORIGIN. Keep in sync
## with tools/render_v10_town.py (ROOM_W / ROOM_H / HOUSE_BASE_Y: the backdrop is painted for them).
const TOWN_ROOM_SIZE := Vector2(1280, 540)
const TOWN_WALK_RECT := Rect2(36, 312, 1208, 206)
## Where you appear (room-local) and where the way home stands.
const TOWN_ENTRY_POS := Vector2(150, 420)
const TOWN_EXIT_POS := Vector2(64, 372)
## Where you stand after leaving if Overworld/Markers/TownOutside is missing (same spot).
const TOWN_OUTSIDE_POS := Vector2(1760, 884)
## The places along the street: room-local feet positions (the art is bottom-centre anchored).
const TOWN_PLACES := {
	&"tinker": Vector2(392, 318), &"market": Vector2(566, 316),
	&"quests": Vector2(806, 316), &"fortune": Vector2(984, 322),
}
## Seconds before dusk at which the gate keeper warns you (a short bell); at dusk the bell
## rings and you are walked back out.
const TOWN_CLOSING_WARN_SEC := 12.0
## Townsfolk strolling in the street, their speed (px/s) and how long they stand about (s).
const TOWN_FOLK_COUNT := 4
const TOWN_FOLK_SPEED := 46.0
const TOWN_FOLK_PAUSE_SEC := Vector2(1.5, 5.0)

## THE MARKET: the flower price changes every dawn (GameState.get_market_factor(), inside
## get_flower_price()). [factor, weight]: how likely each kind of day is. Day 1 is always a
## normal day and a poor day never follows a poor one. Per run (the seed is saved), so the
## board can show tomorrow's price. Off (x1.0) in scripted runs (tests): see is_market_active().
const MARKET_FACTORS := [[0.6, 1.0], [0.8, 3.0], [1.0, 5.0], [1.2, 3.0], [1.4, 2.0], [1.8, 0.7]]
## From here on the tracker and the board call the day GOOD / POOR.
const MARKET_GOOD_FACTOR := 1.15
const MARKET_POOR_FACTOR := 0.9

## QUESTS (data/quests/quest_catalog.gd, TownDirector). New offers every dawn; accepted
## quests stay until they are done or dropped.
const QUEST_OFFERS := 3
const QUEST_ACTIVE_MAX := 2
## A trinket quest asks for this much more, shows up from this day on, with this chance per dawn.
const QUEST_TRINKET_TARGET_MULT := 1.5
const QUEST_TRINKET_FROM_DAY := 2
const QUEST_TRINKET_CHANCE := 0.45
## Chance that a (non-trinket) offer pays wood instead of coins, and wood per coin of reward.
const QUEST_WOOD_CHANCE := 0.25
const QUEST_WOOD_PER_COIN := 0.16
## Arcade score for a finished quest.
const QUEST_SCORE := 250

## THE TINKERER: one of each per day. id -> [coins, coins per day after the first].
const TINKER_PRICES := {
	&"repair_kit": [45, 8], &"guard": [35, 7], &"fertilizer": [25, 5], &"stew": [30, 6],
}
## Repair kit: kept until your Town Hall drops below TRIGGER of its HP, then patches HEAL of it.
const TINKER_REPAIR_TRIGGER := 0.5
const TINKER_REPAIR_HEAL := 0.35
## Hired guard (tonight only): HP x this, and where he waits by your house.
const TINKER_GUARD_HP_MULT := 2.0
const TINKER_GUARD_OFFSET := Vector2(96, 44)
const TINKER_GUARD_GUN := &"pistol"
## Fertilizer: growth x this until dusk. Spore stew: damage x this for the coming night.
const TINKER_FERTILIZER_GROWTH := 1.5
const TINKER_STEW_DAMAGE := 1.2

## THE FORTUNE TELLER: coins for a reading (once a day; + per day after the first).
const FORTUNE_PRICE := 8
const FORTUNE_PRICE_PER_DAY := 2

# --- v0.10 [SAVE] save slots, mid-night saves: add below ---
## Save slots. Slot 1 is SAVE_PATH (the one file older versions wrote), the others are
## SAVE_SLOT_PATH % slot. Medals, records, legacy points and settings are shared by all.
const SAVE_SLOTS := 3
const SAVE_SLOT_PATH := "user://savegame_%d.json"
## Loading a save made in the middle of a raid wave: the raiders that were left run in
## again this long after the load (a moment to look around first).
const SAVE_WAVE_RESUME_DELAY_SEC := 2.5
## The neighbor goes back to where he stood only if that spot is inside the walk area
## grown by this much; from anywhere else he starts at home.
const SAVE_POSITION_MARGIN := 40.0

# --- v0.10 [PATH] pathfinding, terrain tiles: add below ---
## Nav grid (scripts/autoload/nav.gd): cell size in world px, laid over WALK_AREA.
const NAV_CELL := 16
## Solids are grown by a walker's feet circle: its radius, and how far the circle sits
## above the walker's origin (the neighbor's: the biggest of the normal walkers).
const NAV_AGENT_RADIUS := 12.0
const NAV_AGENT_LIFT := 8.0
## Physics layer bit of the solid footprints ("layer 4 buildings").
const NAV_SOLID_MASK := 8
## Breakable blockers (walls, barricades) stay passable for a path at this cost per cell.
const NAV_BREAKABLE_WEIGHT := 12.0
## A solid is breakable when its body or a parent is in this group, or is a lot holding
## one of these buildings.
const NAV_BREAKABLE_GROUP := &"nav_breakable"
const NAV_BREAKABLE_BUILDINGS: Array[StringName] = [&"barricade"]
## East of this x there is no grid (interiors, the town): Nav answers `to` there.
const NAV_OVERWORLD_END_X := 2160.0
## A requested rebuild runs this many physics frames later (the physics space needs one
## step to know new bodies); the poll finds solids that changed without telling anyone.
const NAV_REBUILD_DELAY_FRAMES := 2
const NAV_POLL_SEC := 0.5
## Path searches per physics frame, in units of 1 + (distance / 40 cells): about one
## cross-map search or a handful of short ones. Walkers over the budget wait a frame.
const NAV_SEARCH_BUDGET := 6.0
## A walker on a straight line checks that line again every so many physics frames.
const NAV_DIRECT_RECHECK_FRAMES := 12
## A walker on a path looks ahead (up to NAV_LOOK_AHEAD points) every so many frames.
const NAV_LOOK_FRAMES := 5
const NAV_LOOK_AHEAD := 12
## A path point counts as reached within this many px.
const NAV_REACH := 10.0
## Looks in a row without progress before Nav searches again; twice that: slide along
## the blocker for NAV_ESCAPE_FRAMES.
const NAV_STUCK_LOOKS := 4
const NAV_ESCAPE_FRAMES := 36
## The ground is drawn as tiles of this many mask texels (2 world px each), so a lamp
## only counts toward the 16-lights-per-item limit of the tiles it touches.
const TERRAIN_TILE := Vector2i(210, 190)


# --- v0.11 [CORE] (lead groundwork; docs/swarm/BRIEF_v11.md) ---------------------------
## A run's 12 days are 4 seasons of this many days each.
const SEASON_DAYS := 3
const SEASONS: Array[StringName] = [&"spring", &"summer", &"autumn", &"winter"]

# --- v0.11 [SEASON] numbers: add below ---
## Everything below only counts while GameState.is_season_live() (the real game, or a test's
## season_enabled_override): scripted runs keep clear weather and x1.0 everywhere.
##
## Growth speed per season and flower kind (x the growth clock; a missing kind = "default").
const SEASON_GROWTH := {
	&"spring": {"default": 1.15, &"moonbell": 1.0},
	&"summer": {"default": 1.0, &"sunflower": 1.3, &"marigold": 1.15, &"moonbell": 0.85},
	&"autumn": {"default": 0.95, &"thornrose": 1.25, &"marigold": 1.0, &"sunflower": 0.85, &"moonbell": 1.15},
	&"winter": {"default": 0.6, &"sunflower": 0.45, &"thornrose": 0.75, &"moonbell": 1.1},
}
## What flowers fetch per season (x the market price): plenty in spring, scarce in winter.
const SEASON_PRICE := {&"spring": 0.9, &"summer": 1.0, &"autumn": 1.1, &"winter": 1.35}
## One line per season for the banner at its first dawn.
const SEASON_BLURB := {
	&"spring": "Everything grows fast. Flowers are cheap.",
	&"summer": "Sunflowers love it. Watch the heat.",
	&"autumn": "Thornroses thrive. Prices climb.",
	&"winter": "Slow fields, short light, top prices. Moonbells don't mind.",
}
const SEASON_NAMES := {&"spring": "Spring", &"summer": "Summer", &"autumn": "Autumn", &"winter": "Winter"}
const SEASON_COLORS := {&"spring": Color(0.55, 0.95, 0.5), &"summer": Color(1.0, 0.85, 0.3),
	&"autumn": Color(1.0, 0.6, 0.25), &"winter": Color(0.7, 0.88, 1.0)}
## World look per season: [screen tint (multiplied over the world), grass tint, tree tint,
## veil (a thin colour laid over the world: its alpha is the strength)].
const SEASON_LOOK := {
	&"spring": [Color(1.0, 1.0, 1.0), Color(1.0, 1.04, 0.98), Color(1.0, 1.05, 1.0), Color(1, 1, 1, 0.0)],
	&"summer": [Color(1.0, 0.985, 0.94), Color(1.05, 1.03, 0.9), Color(0.98, 1.0, 0.92), Color(1.0, 0.9, 0.5, 0.03)],
	&"autumn": [Color(1.0, 0.92, 0.78), Color(1.14, 0.98, 0.72), Color(1.3, 0.86, 0.5), Color(1.0, 0.55, 0.15, 0.07)],
	&"winter": [Color(0.82, 0.89, 1.0), Color(1.5, 1.42, 1.7), Color(1.12, 1.2, 1.32), Color(0.86, 0.93, 1.0, 0.16)],
}
## Winter days are darker (the day length stays): x the screen tint's brightness at noon.
const WINTER_DAY_LIGHT := 0.9

const WEATHERS: Array[StringName] = [&"clear", &"rain", &"storm", &"heat", &"snow", &"fog"]
const WEATHER_NAMES := {&"clear": "Clear", &"rain": "Rain", &"storm": "Storm", &"heat": "Heat wave",
	&"snow": "Snow", &"fog": "Fog"}
## What the dawn message says about today's weather.
const WEATHER_TIPS := {
	&"clear": "",
	&"rain": "Rain: the fields water themselves and your can fills up.",
	&"storm": "Storm: free water, but keep away from the lightning marks! Fewer, tougher raiders tonight.",
	&"heat": "Heat wave: plants dry out fast. A thirsty mob comes tonight.",
	&"snow": "Snow: everyone is slow outdoors and the pond is frozen.",
	&"fog": "Fog: you can't see far and your turrets can't either.",
}
## Weather weights per season (rolled per day from the run's seed; day 1 is always clear).
const WEATHER_TABLE := {
	&"spring": {&"clear": 45, &"rain": 35, &"fog": 12, &"storm": 8},
	&"summer": {&"clear": 45, &"heat": 30, &"storm": 15, &"rain": 10},
	&"autumn": {&"clear": 35, &"rain": 25, &"fog": 25, &"storm": 15},
	&"winter": {&"clear": 30, &"snow": 50, &"fog": 20},
}
## How fast a watered spot dries (x; 0 = it never dries: rain keeps it wet).
const WEATHER_DRY := {&"rain": 0.0, &"storm": 0.0, &"heat": 1.7, &"snow": 0.8}
## Growth (x) on top of the season's.
const WEATHER_GROWTH := {&"rain": 1.1, &"snow": 0.9}
## Walk speed outdoors (x) for the player, the neighbor and the raiders.
const WEATHER_SPEED := {&"snow": 0.88}
## Turret range (x) and how far the fog lets you see (fraction of the screen's half height).
const WEATHER_TURRET_RANGE := {&"fog": 0.7}
const FOG_SIGHT := 0.62
## Night raids by weather: [x raiders per wave, x raider health].
const WEATHER_RAID := {&"storm": [0.7, 1.35], &"heat": [1.2, 0.85], &"snow": [0.85, 1.0]}
## Seconds between two rain passes over the fields (thirsty spots get water; the can one pour).
const RAIN_PASS_SEC := 4.0
## Lightning (storms): seconds between strikes, the tell before the bolt, its radius (ground px),
## damage to you and yours (+ per day) and x that against the blue side.
const LIGHTNING_EVERY_SEC := Vector2(4.5, 8.0)
const LIGHTNING_TELL_SEC := 1.2
const LIGHTNING_RADIUS := 58.0
const LIGHTNING_DAMAGE := 14
const LIGHTNING_DAMAGE_PER_DAY := 1.5
const LIGHTNING_ENEMY_MULT := 3.0
## Share of strikes aimed right at the player / at a random enemy (the rest: somewhere in view).
const LIGHTNING_AT_PLAYER := 0.3
const LIGHTNING_AT_ENEMY := 0.35
## The HUD chip (1920x1080 UI space).
const SEASON_CHIP_RECT := Rect2(1100, 20, 240, 50)
## Screen tint per weather (x the season's), and the fog's colour.
const WEATHER_TINT := {&"rain": Color(0.8, 0.85, 0.95), &"storm": Color(0.62, 0.67, 0.82),
	&"heat": Color(1.0, 0.92, 0.78), &"snow": Color(0.93, 0.96, 1.0), &"fog": Color(0.88, 0.9, 0.92)}
const FOG_COLOR := Color(0.2, 0.22, 0.26, 0.9)
## Ground decor: puddles (rain, storm) and snow patches (winter, more when it snows).
const PUDDLE_COUNT := 18
const SNOW_PATCH_COUNT := 120

# --- v0.11 [SKILL] numbers: add below ---
## Skills replace the perk cards: you get better at what you do (scenes/skills, data/skills).
const SKILL_MAX_LEVEL := 10
## XP needed to go from level n to n+1 (index n-1). 1095 in all.
const SKILL_XP_TABLE: Array[int] = [15, 30, 50, 75, 105, 140, 180, 225, 275]
## The levels that unlock a technique choice (two options each).
const SKILL_TECH_LEVELS: Array[int] = [3, 6, 10]
## Events.progress_made kind -> [skill, xp per unit, most xp one report can give].
const SKILL_XP_SOURCES := {
	&"plant": [&"farming", 1.0, 4], &"water": [&"farming", 1.0, 4], &"harvest": [&"farming", 1.0, 6],
	&"golden": [&"farming", 8.0, 8], &"weather_day": [&"farming", 10.0, 10],
	&"dodge": [&"combat", 2.0, 2], &"wave_cleared": [&"combat", 6.0, 6], &"defend_field": [&"combat", 5.0, 10],
	&"wreck_blue": [&"combat", 8.0, 16], &"creature": [&"combat", 6.0, 18], &"loot": [&"combat", 3.0, 6],
	&"equip": [&"combat", 2.0, 2],
	&"wood": [&"woodcraft", 2.0, 16], &"build": [&"woodcraft", 15.0, 15], &"craft": [&"woodcraft", 6.0, 18],
	&"trap": [&"woodcraft", 3.0, 9],
	&"fish": [&"fishing", 16.0, 16],
	&"mine": [&"mining", 6.0, 18], &"explore": [&"mining", 15.0, 30],
	&"cook": [&"cooking", 12.0, 36], &"eat": [&"cooking", 5.0, 10], &"forage": [&"cooking", 6.0, 12],
	&"ranch": [&"husbandry", 8.0, 24], &"pet": [&"husbandry", 3.0, 6],
	&"gift": [&"charm", 10.0, 20], &"friend": [&"charm", 30.0, 30], &"story": [&"charm", 25.0, 25],
	&"quest": [&"charm", 20.0, 20], &"sell": [&"charm", 0.1, 25],
}
## These kinds also come from helpers and villagers: they only count while the PLAYER is doing it.
const SKILL_PLAYER_ONLY: Array[StringName] = [&"plant", &"water", &"harvest", &"golden", &"wood"]
## Combat xp that does not come through progress_made: one of your hits, your KO, a boss KO, a BIG fish.
const SKILL_XP_HIT := 1
const SKILL_XP_KO := 8
const SKILL_XP_BOSS_KO := 50
const SKILL_XP_BIG_FISH := 8
## Your KO = an enemy you hit this many msec ago at most.
const SKILL_KO_WINDOW_MSEC := 3000
## What every level above 1 gives (the skills screen shows it with these numbers).
const SKILL_FARMING_GROWTH_PER_LEVEL := 0.02        # flowers grow faster
const SKILL_COMBAT_DAMAGE_PER_LEVEL := 0.02         # weapon damage
const SKILL_WOODCRAFT_BONUS_CHANCE_PER_LEVEL := 0.04  # chance of +1 wood per tree you fell
const SKILL_FISHING_ZONE_PER_LEVEL := 0.025         # wider catch zone, and fish bite sooner
const SKILL_MINING_BONUS_CHANCE_PER_LEVEL := 0.04   # chance of +1 stone per rock
const SKILL_COOKING_HEAL_PER_LEVEL := 2             # health when you eat
const SKILL_HUSBANDRY_COINS_PER_LEVEL := 1          # coins per product collected
const SKILL_CHARM_SALE_PER_LEVEL := 0.01            # tip on flower sales, and 3x that on quest rewards
const SKILL_CHARM_QUEST_FACTOR := 3.0
## Technique numbers (the ones that are not plain stat mods in SkillCatalog).
const SKILL_FAT_BLOOMS_CHANCE := 0.25
const SKILL_SECOND_WIND_HEAL := 6
const SKILL_LUMBERJACK_WOOD := 2
const SKILL_TIMBER_BARON_WOOD := 10
const SKILL_SCRAP_SAVER_SHARE := 0.25
const SKILL_FISH_MARKET_BONUS := 0.5
const SKILL_FISH_SUPPER_HEAL := 10
const SKILL_PROSPECTOR_CHANCE := 0.25
const SKILL_GEM_EYE_CHANCE := 0.06
const SKILL_MOTHER_LODE_EVERY := 10
const SKILL_MONSTER_HUNTER_COINS := 8
const SKILL_HEARTY_MEALS_HEAL := 15
const SKILL_SECOND_HELPING_CHANCE := 0.25
const SKILL_WELL_FED_SEC := 40.0
const SKILL_WELL_FED_BONUS := 0.10
const SKILL_FULL_BELLY_MAX_HP := 30
const SKILL_FULL_BASKETS_CHANCE := 0.20
const SKILL_PRIZE_ANIMALS_CHANCE := 0.35
const SKILL_ANIMAL_FRIEND_HEAL := 4
const SKILL_ANIMAL_FRIEND_COINS := 2
const SKILL_MARKET_STALL_COINS := 5
const SKILL_GOLDEN_FLEECE_COINS := 12
const SKILL_HAGGLER_BONUS := 0.10
const SKILL_SILVER_TONGUE_BONUS := 0.20
const SKILL_REGIFT_CHANCE := 0.30
const SKILL_TOWN_FAVORITE_COINS := 2
const SKILL_FOLK_HERO_COINS := 50
## The "new technique" chip (HUD canvas, 1920x1080): left edge, above CRAFT's meal chip.
const SKILL_CHIP_RECT := Rect2(20, 636, 300, 54)

# --- v0.11 [CRAFT] numbers: add below ---
## THE CRAFT YARD (v0.12 CRAFT): a workbench and a cooking pot south of the road by your house.
## Recipes: data/recipes/recipe_catalog.gd. Items: data/items/items_craft.gd.
const CRAFT_BENCH_POS := Vector2(272, 1004)
const CRAFT_POT_POS := Vector2(392, 1004)
## Station tiers (1..CRAFT_MAX_TIER) gate recipes; the tier upgrades are recipes themselves.
const CRAFT_MAX_TIER := 3
## CRAFT MAX never makes more than this at once.
const CRAFT_MAX_BATCH := 20
## Meals: one at a time; `mods` in the Arcade state-mod format {stat: [add, mult]}, `sec` it
## lasts (day and night seconds both count), `heal` HP at the first bite.
const CRAFT_MEALS := {
	&"meal_skewer": {"sec": 120.0, "heal": 20, "mods": {&"reload": [0.0, 0.85], &"knockback": [0.0, 1.2]}},
	&"meal_salad": {"sec": 150.0, "heal": 10, "mods": {&"move_speed": [0.0, 1.12], &"dodge_cooldown": [0.0, 0.85]}},
	&"meal_stew": {"sec": 200.0, "heal": 30, "mods": {&"max_hp": [25.0, 1.0]}},
	&"meal_pie": {"sec": 200.0, "heal": 10, "mods": {&"growth": [0.0, 1.3], &"golden_chance": [0.05, 1.0]}},
	&"meal_tea": {"sec": 200.0, "heal": 10, "mods": {&"attack_cooldown": [0.0, 0.85], &"dodge_cooldown": [0.0, 0.75]}},
	&"meal_cake": {"sec": 220.0, "heal": 15, "mods": {&"crit_chance": [0.15, 1.0], &"damage": [0.0, 1.1]}},
	&"meal_feast": {"sec": 260.0, "heal": 50, "mods": {&"damage": [0.0, 1.25], &"max_hp": [40.0, 1.0], &"move_speed": [0.0, 1.1]}},
}
## Each cooking skill level (SKILL stream, if it is there) makes a meal last this much longer.
const CRAFT_MEAL_SEC_PER_COOKING_LEVEL := 0.05
const CRAFT_BANDAGE_HEAL := 40
## Fertilizer: every field grows this much faster until the next dawn.
const CRAFT_FERTILIZER_GROWTH := 1.5
## The thrown bomb: lands this far ahead after this long, then blows up (your side is safe).
const CRAFT_BOMB_THROW := 170.0
const CRAFT_BOMB_FLY_SEC := 0.55
const CRAFT_BOMB_DAMAGE := 45
const CRAFT_BOMB_DAMAGE_PER_NIGHT := 4
const CRAFT_BOMB_RADIUS := 105.0
const CRAFT_BOMB_KNOCKBACK := 620.0
## Scarecrow kit / seed pouch: you must stand this close to the middle of one of your fields.
const CRAFT_FIELD_REACH := 190.0
## A scarecrow guards its field for this many nights (it goes at the dawn after the last one).
const CRAFT_SCARECROW_NIGHTS := 1
## Where it stands, from the field's bottom-centre (just in front of the soil, north of the road).
const CRAFT_SCARECROW_OFFSET := Vector2(0, 16)
## Fishing and foraging also fill the bag: {fish kind / forage kind: [item id, count]}.
const CRAFT_FISH_ITEMS := {&"minnow": 1, &"perch": 1, &"carp": 2, &"pike": 2, &"koi": 3}
const CRAFT_FORAGE_ITEMS := {&"berries": [&"berry", 2], &"herbs": [&"herb", 2], &"truffle": [&"herb", 1]}
## The meal chip on the HUD (1920x1080 UI space).
const CRAFT_CHIP_RECT := Rect2(20, 700, 300, 60)

# --- v0.11 [WILD] numbers: add below ---

## The east meadow: where creatures roam and spawn.
const WILD_MEADOW_RECT := Rect2(320, 990, 1540, 480)
## Things you mine or cut. swings = E presses (hold E) with no pickaxe; yield = [min, max] of
## `item`; bonus = {item: chance of one extra}; respawn_days = dawns until it is back.
const WILD_NODE_KINDS := {
	&"stone": {"name": "Rock", "item": &"stone", "swings": 4, "yield": [2, 3], "bonus": {&"ore": 0.15}, "respawn_days": 2,
		"footprint": Vector2(46, 16), "rock": true},
	&"ore": {"name": "Ore vein", "item": &"ore", "swings": 6, "yield": [1, 2], "bonus": {&"stone": 1.0, &"crystal": 0.08},
		"respawn_days": 3, "footprint": Vector2(44, 16), "rock": true},
	&"crystal": {"name": "Crystal cluster", "item": &"crystal", "swings": 8, "yield": [1, 1], "bonus": {&"stone": 0.5},
		"respawn_days": 4, "footprint": Vector2(40, 14), "rock": true},
	&"fiber": {"name": "Fiber reeds", "item": &"fiber", "swings": 2, "yield": [2, 3], "bonus": {}, "respawn_days": 1,
		"footprint": Vector2.ZERO, "rock": false},
}
## The meadow's rocks, veins and reeds: [kind, position]. The node names (Node0..) are save keys.
const WILD_MEADOW_NODES: Array = [
	[&"stone", Vector2(640, 1090)], [&"stone", Vector2(1040, 1020)], [&"stone", Vector2(1265, 1180)],
	[&"stone", Vector2(1500, 1430)], [&"stone", Vector2(1800, 1040)], [&"stone", Vector2(880, 1380)],
	[&"stone", Vector2(410, 1230)],
	[&"ore", Vector2(1150, 1420)], [&"ore", Vector2(1640, 1380)], [&"ore", Vector2(1860, 1250)], [&"ore", Vector2(730, 1210)],
	[&"crystal", Vector2(1880, 1470)],
	[&"fiber", Vector2(520, 1130)], [&"fiber", Vector2(960, 1230)], [&"fiber", Vector2(1380, 1150)],
	[&"fiber", Vector2(1100, 1140)], [&"fiber", Vector2(1700, 1450)], [&"fiber", Vector2(360, 1400)],
]
const WILD_MINE_SWING_SEC := 0.32
const WILD_CUT_SEC := 0.3
## Shop upgrade (data/upgrades/wild_pickaxe.tres): swings = base / (1 + value); at its top level +1 of the main item.
const WILD_PICKAXE_UPGRADE := &"wild_pickaxe"
const WILD_PICKAXE_TOP_BONUS := 1
const WILD_MINE_SCORE := 30
const WILD_MINE_XP := 3
## Creatures. hp/damage grow by WILD_CREATURE_*_PER_DAY a day and with the mine floor; the
## difficulty comes in through GameState. drop = {item: [min, max]}.
const WILD_CREATURES := {
	&"puff": {"name": "Puffmoth", "hp": 14, "damage": 0, "speed": 150.0, "coins": 2, "radius": 9.0, "height": 34.0,
		"drop": {&"fiber": [1, 2]}},
	&"beetle": {"name": "Horn Beetle", "hp": 40, "damage": 9, "speed": 70.0, "coins": 5, "radius": 11.0, "height": 30.0,
		"drop": {&"bug_shell": [1, 1]}},
	&"slug": {"name": "Crop Slug", "hp": 30, "damage": 0, "speed": 46.0, "coins": 4, "radius": 10.0, "height": 26.0,
		"drop": {&"fiber": [1, 2], &"bug_shell": [0, 1]}},
	&"stalker": {"name": "Night Stalker", "hp": 70, "damage": 18, "speed": 150.0, "coins": 12, "radius": 11.0, "height": 46.0,
		"drop": {&"bug_shell": [1, 2], &"ore": [0, 1]}},
	&"guardian": {"name": "Crystal Guardian", "hp": 420, "damage": 24, "speed": 62.0, "coins": 80, "radius": 26.0,
		"height": 110.0, "drop": {&"crystal": [5, 5], &"ore": [3, 3]}},
}
const WILD_CREATURE_HP_PER_DAY := 0.08
const WILD_CREATURE_DAMAGE_PER_DAY := 0.05
const WILD_CREATURE_HP_PER_FLOOR := 0.25
const WILD_CREATURE_DAMAGE_PER_FLOOR := 0.15
const WILD_CREATURE_KNOCKBACK := 220.0
## Puffmoth: runs from you inside this range.
const WILD_PUFF_FLEE_RANGE := 130.0
## Horn Beetle (and the guardian's rush): sees you, winds up, charges in a straight line, rests.
const WILD_BEETLE_AGGRO_RANGE := 170.0
const WILD_BEETLE_WINDUP_SEC := 0.6
const WILD_BEETLE_CHARGE_SEC := 0.7
const WILD_BEETLE_CHARGE_SPEED := 330.0
const WILD_BEETLE_REST_SEC := 1.3
const WILD_CHARGE_HIT_RANGE := 26.0
## Crop Slug: seconds at a plant before it is eaten; one warning a day.
const WILD_SLUG_EAT_SEC := 2.6
const WILD_SLUG_FIRST_DAY := 2
const WILD_SLUG_DELAY_SEC := 18.0
## Night Stalker: hunts you inside this range, bites after a short tell.
const WILD_STALKER_RANGE := 420.0
const WILD_STALKER_REACH := 46.0
const WILD_STALKER_WINDUP_SEC := 0.35
const WILD_STALKER_COOLDOWN_SEC := 1.1
const WILD_STALKER_FIRST_NIGHT := 2
## Crystal Guardian: a slam (a ring on the ground, then everything inside is hit) and the beetle's rush.
const WILD_GUARDIAN_SLAM_RANGE := 84.0
const WILD_GUARDIAN_SLAM_RADIUS := 100.0
const WILD_GUARDIAN_SLAM_SEC := 0.8
const WILD_GUARDIAN_COOLDOWN_SEC := 1.6
const WILD_GUARDIAN_RUSH_EVERY_SEC := 6.0
## How many roam the meadow: [base, +1 every N days, max].
const WILD_DAY_PUFFS := [3, 6, 4]
const WILD_DAY_BEETLES := [1, 4, 3]
const WILD_DAY_SLUGS := [1, 5, 3]
const WILD_NIGHT_STALKERS := [1, 4, 3]
## The mine: a room in the same world (decision 0007), one room re-dressed per floor.
const WILD_MINE_ORIGIN := Vector2(8000, 0)
const WILD_MINE_ENTRANCE_POS := Vector2(1560, 1180)
const WILD_MINE_OUTSIDE_POS := Vector2(1560, 1232)
const WILD_MINE_ROOM_SIZE := Vector2(960, 540)
const WILD_MINE_WALK_RECT := Rect2(40, 256, 880, 258)
const WILD_MINE_ENTRY_POS := Vector2(140, 320)
const WILD_MINE_LADDER_POS := Vector2(84, 268)
const WILD_MINE_CART_POS := Vector2(236, 276)
const WILD_MINE_STAIRS_POS := Vector2(858, 440)
const WILD_MINE_FLOOR_COUNT := 5
## Per floor: rocks by kind and creatures by kind (the guardian only until he is beaten).
const WILD_MINE_FLOORS: Array = [
	{"rocks": {&"stone": 5, &"ore": 2}, "creatures": {&"beetle": 1}},
	{"rocks": {&"stone": 5, &"ore": 3}, "creatures": {&"beetle": 2}},
	{"rocks": {&"stone": 4, &"ore": 4, &"crystal": 1}, "creatures": {&"beetle": 2, &"stalker": 1}},
	{"rocks": {&"stone": 3, &"ore": 5, &"crystal": 1}, "creatures": {&"beetle": 2, &"stalker": 2}},
	{"rocks": {&"stone": 2, &"ore": 3, &"crystal": 3}, "creatures": {&"guardian": 1}},
]
const WILD_MINE_FLOOR_SCORE := 300
const WILD_GUARDIAN_RELIC := &"relic_crown"
## The ruins: every day WILD_DIG_SPOTS_PER_DAY dig spots out of WILD_DIG_SPOTS; WILD_DIG_SWINGS
## digs each. A relic lies in one of today's spots once the day number reaches RELIC_DAYS[found].
const WILD_RUINS_POS := Vector2(560, 1440)
const WILD_DIG_SPOTS: Array[Vector2] = [Vector2(-128, 12), Vector2(-74, 34), Vector2(-22, 8), Vector2(34, 36),
	Vector2(88, 10), Vector2(140, 34), Vector2(-150, -24), Vector2(170, -10)]
const WILD_DIG_SPOTS_PER_DAY := 3
const WILD_DIG_SWINGS := 3
const WILD_RUINS_RELICS: Array[StringName] = [&"relic_idol", &"relic_tablet", &"relic_mask"]
const WILD_RUINS_RELIC_DAYS: Array[int] = [2, 5, 9]
## A dig with no relic: one of these, by weight: [weight, kind, min, max].
const WILD_DIG_LOOT: Array = [[4, &"stone", 1, 2], [3, &"coins", 6, 14], [2, &"ore", 1, 1], [1, &"fiber", 1, 2]]
const WILD_RELIC_SCORE := 600

# --- v0.11 [GEAR] numbers: add below ---
## The four equipment slots, in bag-screen order, and the rarities from worst to best.
const GEAR_SLOTS: Array[StringName] = [&"head", &"body", &"hand", &"charm"]
const GEAR_RARITIES: Array[StringName] = [&"common", &"rare", &"epic", &"legendary"]
const GEAR_RARITY_NAMES := {&"common": "COMMON", &"rare": "RARE", &"epic": "EPIC", &"legendary": "LEGENDARY"}
const GEAR_SLOT_NAMES := {&"head": "HEAD", &"body": "BODY", &"hand": "HAND", &"charm": "CHARM"}
const GEAR_RARITY_COLORS := {&"common": Color(0.82, 0.84, 0.8), &"rare": Color(0.35, 0.68, 1.0),
	&"epic": Color(0.78, 0.45, 1.0), &"legendary": Color(1.0, 0.72, 0.2)}
## Chance that a knocked-out enemy (Events.enemy_knocked_out kind) or an opened crate drops a piece.
## &"creature" = WILD's creatures (group wild_creature), whatever kind name they use.
const GEAR_DROP_CHANCE := {&"minion": 0.05, &"raider": 0.07, &"neighbor": 0.3, &"boss": 1.0, &"goblin": 0.6,
	&"creature": 0.06, &"crate": 0.25}
## Rarity weights (common, rare, epic, legendary) on night 1, and what each later night adds.
const GEAR_RARITY_WEIGHTS: Array[float] = [72.0, 22.0, 5.0, 1.0]
const GEAR_RARITY_WEIGHTS_PER_NIGHT: Array[float] = [-3.0, 1.5, 1.0, 0.5]
## Harder difficulties find better pieces: the non-common weights are multiplied by this.
const GEAR_LUCK_BY_DIFFICULTY: Array[float] = [0.8, 1.0, 1.3, 1.6]
## The worst rarity a boss / the loot goblin may drop (index into GEAR_RARITIES).
const GEAR_BOSS_MIN_RARITY := 1
const GEAR_GOBLIN_MIN_RARITY := 1
## At most this many pieces drop per night from ordinary enemies (bosses, goblin, crates don't count).
const GEAR_DROPS_PER_NIGHT := 3
const GEAR_PICKUP_LIFETIME_SEC := 60.0
const GEAR_PICKUP_RADIUS := 26.0
## Upgrading a piece: +1..+3. Each level adds this share of the piece's bonuses.
const GEAR_MAX_LEVEL := 3
const GEAR_LEVEL_BONUS := 0.25
## Cost of the NEXT level (index = current level): ore, crystal, coins; coins x the rarity factor.
const GEAR_UPGRADE_ORE: Array[int] = [2, 4, 6]
const GEAR_UPGRADE_CRYSTAL: Array[int] = [0, 1, 2]
const GEAR_UPGRADE_COINS: Array[int] = [30, 70, 140]
const GEAR_UPGRADE_RARITY_COST: Array[float] = [1.0, 1.5, 2.2, 3.0]
## The tinkerer works cheaper than you do on your own (coins only).
const GEAR_TINKER_DISCOUNT := 0.7
## Ore from salvaging a piece, by rarity (plus 1 per upgrade level).
const GEAR_SALVAGE_ORE: Array[int] = [1, 2, 4, 8]
## Selling from the bag: this share of an item's price anywhere, the full price inside the shop.
const BAG_SELL_FACTOR := 0.5
## Armor (a gear stat): the largest share of a hit a full set may shrug off.
const GEAR_ARMOR_CAP := 0.6
## Legendary effects.
const GEAR_CROWN_HEAL := 4            # Sporeking Crown: HP back per knock-out
const GEAR_THORN_DAMAGE := 14         # Bramble Mail: burst around you when hit...
const GEAR_THORN_RADIUS := 110.0
const GEAR_THORN_KNOCKBACK := 260.0
const GEAR_THORN_COOLDOWN_SEC := 3.0  # ...at most this often
const GEAR_MOON_DAMAGE_MULT := 1.3    # Moonfang: damage at night
const GEAR_CLOVER_COINS := 3          # Lucky Clover: extra coins per knock-out

# --- v0.11 [FOLK] numbers: add below ---

## FOLK (scenes/folk; who they are and what they say: data/folk). Friendship is counted in
## points; FOLK_HEART_POINTS[h] = the points heart h needs (0..5 hearts).
const FOLK_HEART_POINTS: Array[int] = [0, 10, 26, 46, 70, 100]
## The first chat of a day, a gift by how they like it (one gift per person and day), a
## finished request, a chat at a festival (on top of the day's chat).
const FOLK_TALK_POINTS := 2
const FOLK_GIFT_POINTS := {&"loved": 12, &"liked": 7, &"neutral": 3, &"disliked": -4}
const FOLK_REQUEST_POINTS := 14
const FOLK_FESTIVAL_POINTS := 3
## Flowers in one "bunch of flowers" gift (the pseudo item &"flowers").
const FOLK_FLOWER_GIFT := 3
## Hearts from which someone counts as a friend (medal stat friends_made, progress "friend").
const FOLK_FRIEND_HEARTS := 3
const FOLK_WALK_SPEED := 52.0
## Where the day turns from "morning" to "afternoon" for their routines (phase progress 0..1).
const FOLK_AFTERNOON_AT := 0.45
## Sarge beside you at night (3 hearts; tougher and armed at 5), and Granny on the Final Night.
const FOLK_ALLY_HP_MULT := 1.6
const FOLK_ALLY_BEST_HP_MULT := 2.4
const FOLK_ALLY_GUN := &"pistol"
const FOLK_ALLY_OFFSET := Vector2(-90, 46)
const FOLK_FINAL_ALLY_HP_MULT := 3.0
const FOLK_FINAL_ALLY_OFFSET := Vector2(40, 60)
## Doc Enoki's house call at dusk (hp healed) at 3 / 5 hearts.
const FOLK_DUSK_HEAL := 25
const FOLK_DUSK_HEAL_BEST := 50
## World places.
const FOLK_MAILBOX_POS := Vector2(545, 912)
const FOLK_FESTIVAL_POS := Vector2(120, 1150)
const FOLK_TRADER_POS := Vector2(1700, 650)
## Perry (the blue-side trader) shows up by day from this day on.
const FOLK_TRADER_FROM_DAY := 6
## His wares: [id, what you pay {"flowers"/"coins"/item id: n}, what you get {..}, per day].
const FOLK_TRADER_WARES: Array = [
	[&"jam", {"flowers": 8}, {"gift_blue_jam": 1}, 2],
	[&"crystal", {"coins": 45}, {"crystal": 1}, 1],
	[&"scarf", {"gift_scarf": 1}, {"coins": 25}, 3],
]
## Festival = the last day of a season, by day. Score needed for bronze / silver / gold by
## contest, and what each tier pays (coins; gold also pays a ribbon).
const FESTIVAL_TIERS := {
	&"spring": [8, 16, 28],
	&"summer": [1, 3, 5],
	&"autumn": [2, 4, 6],
	&"winter": [12, 24, 40],
}
const FESTIVAL_PRIZE_COINS: Array[int] = [0, 20, 45, 80]
## The winter cup counts everything: points per flower harvested / fish caught / gift given.
const FESTIVAL_WINTER_WEIGHTS := {&"harvest": 1, &"fish": 4, &"gift": 4}
## Story: the day a chapter may open at the earliest (chapter 1..6); see data/folk/folk_story.gd.
const FOLK_STORY_DAYS: Array[int] = [0, 2, 3, 5, 6, 8, 11]

# --- v0.11 [RANCH] numbers: add below ---

## The pen stands in the west meadow (Overworld/YSort/Ranch builds it there). Centre of
## the fenced ground; half size and gate half width in world px (keep in sync with
## tools/render_v11_ranch.py). The gate is in the middle of the front (south) rail.
const RANCH_PEN_CENTER := Vector2(-520, 1140)
const RANCH_PEN_HALF := Vector2(150, 62)
const RANCH_GATE_HALF := 26.0
## The sign you buy the pen at (and open the ranch menu), right of the gate.
const RANCH_SIGN_OFFSET := Vector2(64, 82)
const RANCH_PEN_COST := Vector2i(70, 10)  # coins, wood
## Animals the pen holds: base + per level of the "ranch_pen" upgrade.
const RANCH_CAPACITY := 3
## Animal kinds: what they cost, what they make, the treat they love (an item id, or
## &"flowers" = your flower counter), how fast they wander (px/s). Looks: RanchCatalog.
const RANCH_KINDS := {
	&"bee": {"cost": 50, "product": &"honey", "treat": &"flowers", "treat_amount": 3, "speed": 0.0},
	&"ladybug": {"cost": 70, "product": &"ladybug_egg", "treat": &"herb", "treat_amount": 1, "speed": 26.0},
	&"snail": {"cost": 90, "product": &"snail_silk", "treat": &"fiber", "treat_amount": 1, "speed": 9.0},
	&"beetle": {"cost": 130, "product": &"beetle_milk", "treat": &"berry", "treat_amount": 1, "speed": 18.0},
}
const RANCH_KIND_ORDER: Array[StringName] = [&"bee", &"ladybug", &"snail", &"beetle"]
## Every animal of a kind you already own makes the next one this much dearer.
const RANCH_COST_GROWTH := 0.25
## Coins a product sells for (ItemCatalog "price" repeats these for the bag).
const RANCH_PRODUCT_PRICES := {&"honey": 12, &"ladybug_egg": 14, &"snail_silk": 16, &"beetle_milk": 22}
## Mood 0..100. A new animal starts at START; every dawn it moves by what happened the
## day before, then the mood decides the products of the morning.
const RANCH_MOOD_START := 55
const RANCH_MOOD_FED := 10
const RANCH_MOOD_HUNGRY := -18
const RANCH_MOOD_PET := 12       # at once, when you pet it (once a day)
const RANCH_MOOD_LONELY := -6    # at dawn, if nobody petted it yesterday
const RANCH_MOOD_TREAT := 15     # at once, its favourite treat (once a day)
## No favourite in the bag? It takes this many flowers instead, for a smaller cheer.
const RANCH_SNACK_FLOWERS := 3
const RANCH_MOOD_SNACK := 8

const RANCH_MOOD_WEATHER := -15  # at dawn, bad weather and no shed
const RANCH_MOOD_SCARED := -25   # a rustler got into the pen
const RANCH_BAD_WEATHER: Array[StringName] = [&"rain", &"storm", &"snow", &"heat"]
## Products of a morning by mood: below SAD none, then 1, from HAPPY 2, from PRIME 3.
const RANCH_MOOD_SAD := 30
const RANCH_MOOD_HAPPY := 65
const RANCH_MOOD_PRIME := 90
## The "ranch_breeds" upgrade counts as this much extra mood per level when the products are counted.
const RANCH_BREED_MOOD := 10
## Bees: +1 honey per this many blooming flowers on your fields at dawn (at most BEE_BLOOM_MAX extra).
const RANCH_BEE_BLOOMS_PER_HONEY := 6
const RANCH_BEE_BLOOM_MAX := 2
## Products an animal can hold before you collect (they wait for you, up to this).
const RANCH_READY_MAX := 4
## The trough: portions it holds; what one portion costs (the first you have is used:
## fiber, berry, herb, then flowers). Every animal eats one portion at dawn.
const RANCH_TROUGH_SIZE := 8
const RANCH_FEED_ITEMS: Array[StringName] = [&"fiber", &"berry", &"herb"]
const RANCH_FEED_FLOWERS := 2
## The "ranch_feeder" upgrade fills this many portions by itself every dawn.
const RANCH_AUTO_FEED := 4
## Babies: a grown animal at this mood or better has one baby per season if the pen has
## room (one birth per dawn at most). A baby grows up after BABY_DAYS dawns; until then no products.
const RANCH_BABY_MOOD := 85
const RANCH_BABY_DAYS := 1
## The watch beetle (bought once at the ranch sign): rustlers run from it.
const RANCH_WATCH_COST := 120
## Rustlers: from this night on, one comes for an animal each night unless the pen is
## guarded (the watch beetle, or fence level 2). Fence level 1 doubles the time he needs
## to break in. He arrives this long after dusk, from the west edge of the meadow.
const RANCH_RUSTLER_FROM_NIGHT := 2
const RANCH_RUSTLER_DELAY_SEC := 9.0
const RANCH_RUSTLER_BREAK_SEC := 5.0
const RANCH_RUSTLER_SPEED := 120.0
const RANCH_RUSTLER_CARRY_SPEED := 82.0
const RANCH_RUSTLER_SPAWN := Vector2(-1390, 1250)
const RANCH_FENCE_GUARD_LEVEL := 2
## Score / xp for a product collected.
const RANCH_COLLECT_SCORE := 15
const RANCH_COLLECT_XP := 2
## Names a new animal gets (you can change it at the sign: the next one of the list).
const RANCH_NAMES: Array[String] = ["Biscuit", "Pickle", "Mochi", "Dumpling", "Clover", "Pebble", "Truffle", "Noodle",
	"Sprout", "Button", "Waffle", "Peanut", "Nugget", "Bean", "Toffee", "Pudding", "Tater", "Muffin", "Gizmo", "Olive"]


# --- v0.13 [GUIDE] (scenes/guide/guide.gd) -------------------------------------------------
## The day each v0.12 place opens (slot path under Main). Before that it is hidden and off.
const GUIDE_OPEN_DAY := {
	"Overworld/YSort/FolkPlaces": 2,
	"Overworld/YSort/CraftYard": 3,
	"Overworld/YSort/Wild": 4,
	"Overworld/YSort/Ranch": 5,
}
## v0.13 calm screen: no small callouts (CRIT!, SPLAT!, combo and multiplier shouts), no
## score numbers over every action, no big combo counter. Big moments (level up, bosses,
## high score) still show. Set false for the loud arcade look.
const CALM_SCREEN := true
