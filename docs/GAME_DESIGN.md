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
                 DAWN: night report (stars -> coins), house repairs 25%,
                 you heal, neighbor rebuilds stronger, new daily goals,
                 day counter +1, game autosaves. Repeat.
```

## Hooks (v0.5): why you play "one more day"
- **Daily goals**: every morning 2 day goals (plant, water, harvest, sell, chop,
  golden flowers) + 1 night goal (KO him, raid damage, crits, combo, dodges,
  minion KOs). Each pays coins; finishing all three pays a growing **sweep bonus**.
- **Night report**: at dawn you get up to 3 stars: *survived*, *house held*
  (lost < 40% HP), *fought back* (KO'd him or raided). Each star pays coins.
- **Golden flowers**: 12% of your blooms glow gold and pay +15 coins.
- **Combos**: chain hits within 2.5 s; every 5 hits = +2 coins. Best combo is a record.
- **Blood moon**: every 5th night the sky turns red, enemies are tougher
  and hit harder, and every fight reward is doubled.

## Combat feel (v0.5)
- **Dodge roll** (Shift/K) with invincibility frames. Enemies **wind up**
  (lean back + glow) before they hit, so you can roll through or step away.
- **Crits** (15%, double damage, big knockback), knockback on every hit, damage
  numbers, screen shake, a few frames of hit-stop, particles and sounds.
- You wake up at full health every morning.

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
| **Homestead** (west of the shop) | far left, new in v0.4 | 4 fields for sale, trees, your village (6 lots) |
| Neighbor's camp | right of his farm | His minion huts appear as he hires |
| Trees | all over | Chop for wood; they grow back the next morning |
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

## Fields, watering and wood (v0.4)
- **More fields:** the 4 fields west of the shop are FOR SALE. Buy them in order
  at their sign (E) or with More Farmland in the shop (40 / 60 / 90 / 135 coins).
- **Watering you can see:** near your field every growing plant shows a blue
  water meter (red outline = thirsty). The plant E will use has a yellow ring and
  a tag: stage, growth bar, water bar. Watering takes a short moment: the can
  tips, drops fall, the meter fills. You can top up below 60%.
- **Hold E:** E picks a plant that needs something first, so holding E plants,
  waters and harvests everything in reach.
- **Big Watering Can** (shop): watering splashes the thirsty plants around it.
- **Wood:** chop a tree with E (4 chops, hold E) for 4 wood. Stumps grow back at dawn.

## Village and helpers (v0.4)
Six build lots west of your fields. E on a lot opens the build menu:

| Building | Cost | What you get |
|----------|------|--------------|
| Woodcutter Hut | 20 coins + 6 wood | A woodcutter who chops trees all day (wood goes to you) |
| Farmhand Hut | 35 coins + 12 wood | A farmhand who plants (with your coins), waters and harvests your fields |
| Guard Hut | 45 coins + 16 wood | A guard who defends your house at night |
| Market Stall (max 1) | 30 coins + 10 wood | Sell flowers in the village; sells your leftovers at dusk |

Workers go home at dusk and sleep in their hut. Helpers that get knocked out
come back after 20 s.

**The neighbor hires too.** Every dawn he hires blue minions: one for each
helper you have, and at least one every 3 days anyway (max 3). A blue hut
appears in his camp for each. By day they farm his plot; at night they raid your
house and attack you or your helpers if you come close. Knock one out: +3 coins.
So helpers make your days easier and your nights harder: build guards too.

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
| Farm | More Farmland | +1 field (8 spots) | 4 |
| Farm | Big Watering Can | Watering splashes plants within 38 px per level | 2 |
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
- Should watering need water from a well (refill the can)?
- Should minions also trample or steal from your fields?
- What is in TOWN? More shops, quests, a second neighbor?
- Should there be a real "win"?
