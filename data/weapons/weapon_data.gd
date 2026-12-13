class_name WeaponData
extends Resource
## Definition of one weapon. Each weapon is a .tres file in data/weapons/
## and MUST also be listed in weapon_catalog.gd.
##
## MELEE  = hits everything in a circle in front of you (fists, sword).
## RANGED = fires an arrow that flies `reach` pixels (bow).
## GUN    = fires `pellets` Bullets (scenes/combat/bullet) that fly `reach` px,
##          from a magazine that needs reloading (v0.7).
## Damage gets + the "Mushroom Muscles" upgrade (GameState.get_weapon_damage).

enum Kind { MELEE, RANGED, GUN }

## Unique id used in code and in save files. Never rename after release!
@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var kind: Kind = Kind.MELEE
@export var damage: int = 10
## Seconds between attacks.
@export var cooldown: float = 0.4
## MELEE: radius of the hit circle (px). RANGED: max arrow distance (px).
@export var reach: float = 48.0
## RANGED only: arrow speed (px/s).
@export var projectile_speed: float = 700.0
## Shop price. 0 = you start with it.
@export var cost: int = 0
## Drawn in the player's hand, pointing RIGHT, handle at the left edge. Can be empty (fists).
@export var held_texture: Texture2D
## Shown in the HUD and the shop.
@export var icon: Texture2D

# --- v0.7 guns (kind GUN) ---------------------------------------------------------
## Shop tab / grouping: &"melee", &"ranged", &"gun", &"heavy".
@export var category: StringName = &"melee"
## Village level (Town Hall) needed before the shop sells it.
@export var unlock_village_level: int = 1
## Shots before a reload (0 = never reloads).
@export var magazine: int = 0
@export var reload_sec: float = 1.0
## Hold the attack button to keep firing.
@export var automatic: bool = false
## Bullets per shot (shotgun > 1), spread over spread_deg (total cone).
@export var pellets: int = 1
@export var spread_deg: float = 0.0
## Enemies one bullet passes through before it stops (0 = stops at the first).
@export var pierce: int = 0
## > 0: the bullet explodes on impact (rocket): Combat.blast radius in px.
@export var explosion_radius: float = 0.0
## Push on YOU per shot (px/s, backwards) and screen shake per shot (0..1).
@export var recoil: float = 0.0
@export var shake: float = 0.0
## Seconds of spin-up before an automatic gun fires (minigun).
@export var spin_up_sec: float = 0.0
## Move speed while it's in your hand (heavy guns slow you down).
@export var move_speed_mult: float = 1.0
## Bullet look: &"bullet", &"pellet", &"slug", &"rocket" (G1 draws them).
@export var bullet_kind: StringName = &"bullet"

# --- v0.7 G1: gun feel + art rig (scenes/characters/player/player.gd reads these) ---
## Push per bullet on whatever it hits (px/s; < 0 = the usual GameState.get_knockback()).
@export var knockback: float = -1.0
## Rig of held_texture (2x texture px): the point on the bore line that sits in
## your hand (the weapon pivot), the muzzle (flash + bullets) and the ejection
## port (shell casings). Written by tools/render_guns.py: don't edit by hand.
@export var grip: Vector2 = Vector2.ZERO
@export var muzzle: Vector2 = Vector2.ZERO
@export var eject: Vector2 = Vector2.ZERO
## Shell casing that flies out per shot: &"casing" (brass), &"shell" (shotgun),
## &"" (none, e.g. the rocket launcher).
@export var casing: StringName = &"casing"
## Muzzle flash look: &"small", &"big" (shotgun), &"rocket" (+ back blast). Size factor.
@export var flash: StringName = &"small"
@export var flash_scale: float = 1.0
