# 0008. Weapons are data resources; one hit rule for all attacks
Date: 2026-12-11    Status: accepted
## Context
Adding a sword and a bow. Hard-coding each in the player script would make every
new weapon a code change, and melee and arrows could easily drift apart in rules
(day/night, who can be hurt).
## Decision
- `WeaponData` resources in `data/weapons/` (kind MELEE or RANGED + numbers + art),
  listed in `WeaponCatalog` (lazy `load()`, same as upgrades, decision 0003).
- Damage math (weapon + Mushroom Muscles) lives in GameState's Derived stats.
- `Combat.try_hit()` is the only place that decides if a hit counts; the melee
  query and arrows both call it.
- Melee uses a one-off physics shape query in `_physics_process` instead of an
  always-on Area2D (the area's overlaps lagged a frame after moving it).
## Consequences
A new weapon of an existing kind is just a `.tres` + art. A new kind (spear,
bombs...) needs a new `Kind` value and a branch in `Player._perform_attack()`.
Owned/equipped weapons are saved (save v3).
