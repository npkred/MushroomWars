# Mushroom Wars: Game Design Document

*Living document. Update it whenever the design changes, and note the change in `DEVLOG.md`.*

## Pitch
You are a little **red mushroom**. Your neighbor is an **evil blue mushroom**.
By day you grow flowers and sell them for coins. By night you defend your
house from him, and sneak over to smash his.

## Core loop
```
         ┌──────────────────────── DAY (2 min) ─────────────────────────┐
         │  plant seeds -> flowers grow -> harvest -> sell at SHOP      │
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
| SHOP tower (tall red mushroom) | far left | Sell flowers, buy upgrades. Day only. |
| Farm plot | left, in front of your house | Plant (2 coins), wait, harvest 6+ flowers |
| Red house (yours) | left-centre | Defend it. 0 HP = game over |
| Blue house (neighbor) | centre | Raid it at night for coins |
| Blue mushroom (neighbor) | right of his house | The enemy AI |
| TOWN sign | far right | Future area (not built yet) |
| Road | along the bottom | Decoration for now |

## Characters
**Red mushroom (player).** 100 HP. Moves in 8 directions. Melee "spore punch".
When knocked out: disappears for 4 s, respawns at the start spot, full HP.

**Blue mushroom (neighbor).** State machine:
`HOME` (day, wanders) -> `MARCH` (night) -> `ATTACK_HOUSE`, switching to
`CHASE_PLAYER` when you get within 200 px or hit his house, then
`RETREAT` at dawn. When knocked out he is gone for 12 s.
He gets more HP and damage every night.

## Farming
5 growth stages, taken straight from the sketch animation:
empty soil -> seeded -> sprout -> growing -> budding -> **blooming**.
Each stage takes 10 s (faster with Fertilizer). Plants only grow in daylight.

## Economy
- Seeds: 2 coins per planting
- Flowers sell for 3 coins each (more with Prettier Flowers)
- Knock out the neighbor: +5 coins
- Flatten his house: +25 coins

## Upgrades
| Category | Upgrade | Effect per level | Max |
|----------|---------|------------------|-----|
| House | Sturdy Walls | +50 house max HP | 5 |
| House | Thorny Fence | Neighbor takes 3 damage each time he hits your house | 3 |
| Farm | Fertilizer | +25% growth speed | 5 |
| Farm | Bigger Harvest | +2 flowers per harvest | 5 |
| Farm | Prettier Flowers | +1 coin per flower | 4 |
| Mushroom | Spore Punch | +5 attack damage | 5 |
| Mushroom | Mushroom Boots | +30 move speed | 3 |

Exact numbers: `data/upgrades/*.tres`. Cost curve: `base_cost * multiplier ^ level`.

## Win / lose
- **Lose:** your house reaches 0 HP. You can reload the last dawn autosave.
- **Win:** none yet. Ideas are in `ROADMAP.md`: survive N nights, or the
  neighbor moves out after his house is flattened X times.

## Tone and art
Hand-drawn, thick black outlines, flat saturated colours (see `reference/`).
Silly, not scary.

## Open questions
- Should the neighbor also trample your flowers at night?
- More farm plots as an upgrade (needs room on screen, or a scrolling map)?
- What is in TOWN? More shops, quests, a second neighbor?
- Should there be a real "win"?
