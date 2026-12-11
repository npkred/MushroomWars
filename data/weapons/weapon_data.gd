class_name WeaponData
extends Resource
## Definition of one weapon. Each weapon is a .tres file in data/weapons/
## and MUST also be listed in weapon_catalog.gd.
##
## MELEE  = hits everything in a circle in front of you (fists, sword).
## RANGED = fires an arrow that flies `reach` pixels (bow).
## Damage gets + the "Mushroom Muscles" upgrade (GameState.get_weapon_damage).

enum Kind { MELEE, RANGED }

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
