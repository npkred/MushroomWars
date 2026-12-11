# Mushroom Wars: Game Design Document

*Living document. Update it whenever the design changes, and note the change in `DEVLOG.md`.*

## Pitch
You are a little **red mushroom**. Your neighbor is an **evil blue mushroom**.
By day you grow flowers and sell them for coins. By night you defend your
house from him, and sneak over to smash his.

## Core loop
```
         ┌──────────────────────── DAY (2 min) ─────────────────────────┐
         │  plant seeds one by one -> WATER them -> harvest -> sell     │
         │  spend coins on HOUSE / FARM / MUSHROOM upgrades             │
         └──────────────────────────────┬───────────────────────────────┘
                                        v
         ┌─────────────────────── NIGHT (75 s) ─────────────────────────┐
         │  blue neighbor marches to your house and attacks it          │
         │  DEFEND: hit him (Space) to knock him out (+coins)           │
         │  ATTACK: run to his house and smash it (+25 coins)           │
         │  your house reaches 0 HP  ->  GAME OVER                      │
         └──────────────────────────────┬───────────────────────────────┘
                                        v
                 DAWN: house repairs 25%, neighbor rebuilds stronger,
                 day counter +1, game autosaves. Repeat.
```

## The world (from the sketch video)
One screen, side-on view, 1920x1080. Left to right:

| Thing | Where | What it does |
|-------|-------|--------------|
| SHOP tower (tall red mushroom) | far left | Walk in (day only): the shopkeeper sells upgrades + weapons and buys flowers |
| Your farm plot | left, in front of your house | 8 spots: plant (1 coin each), water, harvest 2+ flowers each |
| Red house (yours) | left-centre | Defend it. 0 HP = game over. Walk in to nap |
| Blue house (neighbor) | centre | Raid it at night for coins, or sneak in and loot his chest |
| Neighbor's farm plot (mirrored) | right of his house | He farms it by day; you can steal his blooms at night |
| Blue mushroom (neighbor) | by his farm | The enemy AI |
| TOWN sign | far right | Future area (not built yet) |
| Road | along the bottom | Decoration for now |

## Characters
**Red mushroom (player).** 100 HP. Moves in 8 directions. Fights with the equipped weapon (fists, sword or bow), aimed the way it last walked.
When knocked out: disappears for 4 s, respawns at the start spot, full HP.

**Blue mushroom (neighbor).** State machine:
`HOME` / `FARM` (day: tends his plot spot by spot) -> `MARCH` (night) -> `ATTACK_HOUSE`, switching to
`CHASE_PLAYER` when you get within 200 px or hit his house, then
`RETREAT` at dawn. When knocked out he is gone for 12 s.
He gets more HP and damage every night.

## Weapons
Bought in the shop's **Weapons** tab, switched with **Q** (or Equip in the shop).
Attacking only works at night.

| Weapon | Cost | Damage | Cooldown | How it hits |
|--------|------|--------|----------|-------------|
| Fists | start | 10 | 0.4 s | Short punch in front of you |
| Sword | 30 | 20 | 0.5 s | Wider swing, hits everything in front |
| Bow | 45 | 12 | 0.7 s | Arrow flies up to 560 px, stops at the first enemy or building |

Mushroom Muscles adds +5 damage per level to every weapon. Data: `data/weapons/*.tres`.

## Interiors
Walk up to a door and press **E**; the screen fades and you are inside.
The world keeps going outside (the night timer runs, the neighbor keeps attacking your house!).

| Room | Open | Inside |
|------|------|--------|
| Shop | day | Shopkeeper behind the counter: E opens the shop menu |
| Your house | always | Bed: nap to heal to full, once per day and once per night |
| Neighbor's house | night | His chest: coins once per night (10 + 5 per night after the first) |

## Farming
Each plot has **8 spots** (2 per furrow), planted **one seed at a time**: walk up,
the nearest spot gets a yellow ring, press E.

5 growth stages, taken straight from the sketch animation:
empty -> seeded -> sprout -> growing -> budding -> **blooming**.
Each stage takes 10 s of growth (faster with Fertilizer).

**Watering:** a plant only grows while it has water. One watering lasts 20 s of
growth, so a plant needs about 2 waterings. Thirsty plants show a bobbing blue
drop; watered soil is darker. Plants only grow in daylight (you can still water at night).

E on a spot does the obvious thing: plant if empty, water if thirsty, harvest if blooming.

**The neighbor's farm** works the same with blue flowers. His spots are off limits
by day; at night you can **steal** his blooming flowers (2 each).

## Economy
- Seeds: 1 coin per spot
- Each harvested spot: 2 flowers (Bigger Harvest: chance of +1)
- Flowers sell for 3 coins each (more with Prettier Flowers)
- Stealing a blooming neighbor spot at night: 2 flowers
- Knock out the neighbor: +5 coins
- Flatten his house: +25 coins
- Loot his chest at night: 10 coins (+5 per night)
- Weapons: sword 30, bow 45 coins

## Upgrades
| Category | Upgrade | Effect per level | Max |
|----------|---------|------------------|-----|
| House | Sturdy Walls | +50 house max HP | 5 |
| House | Thorny Fence | Neighbor takes 3 damage each time he hits your house | 3 |
| Farm | Fertilizer | +25% growth speed | 5 |
| Farm | Bigger Harvest | +25% chance of 1 extra flower per spot | 4 |
| Farm | Prettier Flowers | +1 coin per flower | 4 |
| Mushroom | Mushroom Muscles | +5 damage with every weapon | 5 |
| Mushroom | Mushroom Boots | +30 move speed | 3 |

Exact numbers: `data/upgrades/*.tres`. Cost curve: `base_cost * multiplier ^ level`.

## Win / lose
- **Lose:** your house reaches 0 HP. You can reload the last dawn autosave.
- **Win:** none yet. Ideas are in `ROADMAP.md`: survive N nights, or the
  neighbor moves out after his house is flattened X times.

## Camera
The camera follows you, zoomed in 2x, and the game runs fullscreen (F11 toggles).
Buildings are solid: you walk around them or behind them.

## Tone and art
Hand-drawn, thick black outlines, flat saturated colours (see `reference/`).
Silly, not scary.

## Open questions
- Should the neighbor also trample your flowers at night (revenge for stealing)?
- Arrow ammo (bought in the shop)? Should the neighbor get weapons too?
- Should watering need a watering can that you refill at a well?
- More farm plots as an upgrade (needs room on screen, or a scrolling map)?
- What is in TOWN? More shops, quests, a second neighbor?
- Should there be a real "win"?
