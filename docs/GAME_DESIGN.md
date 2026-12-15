# Shroom Feud: Game Design Document

(Working title since v0.9; until v0.8 the game was called "Mushroom Wars".)

*Living document. Update it whenever the design changes, and note the change in `DEVLOG.md`.*

## Pitch
You are a little **red mushroom**, mayor of a little red mushroom **village**. Your
neighbor is an **evil blue mushroom** with a village of his own. By day you farm, chop,
build and upgrade your village (Clash-of-Clans-ish); by night his raiders attack in
**waves** and you defend with **guns**, turrets, walls and armed villagers, then sneak
over to smash his house. An old Miniclip top-down shooter meets a base builder (v0.7).

## Core loop
```
         ┌──────────────────────── DAY (70 s) ──────────────────────────┐
         │  plant seeds one by one -> WATER them -> harvest -> sell     │
         │  chop trees for wood, open supply crates, chase the goblin   │
         │  spend coins + wood: TOWN HALL level, buildings, defenses,   │
         │  guns, HOUSE / FARM / MUSHROOM upgrades                      │
         └──────────────────────────────┬───────────────────────────────┘
                                        v
         ┌─────────────────────── NIGHT (50 s) ─────────────────────────┐
         │  2-4 RAID WAVES of blue raiders + the neighbor + his minions │
         │  DEFEND: shoot (mouse + click), turrets, walls, militia      │
         │  ATTACK: run to his house and smash it (+60 coins)           │
         │  your Town Hall reaches 0 HP  ->  GAME OVER                  │
         └──────────────────────────────┬───────────────────────────────┘
                                        v
                 DAWN: night report (stars -> coins), villagers pay tax,
                 buildings repaired, Town Hall repairs 25%, you heal and
                 reload, neighbor + his village grow, new daily goals,
                 day counter +1, game autosaves. Repeat.
```

## Controls
| Key | What |
|-----|------|
| WASD / arrows | Move |
| Mouse | Aim a gun (without the mouse: along your walk direction, with a little aim assist) |
| Left click / Space (J) | Attack / fire (hold for automatic guns) |
| R | Reload (an empty gun reloads by itself) |
| 1-6 | Pistol, Boomstick, SMG, Rifle, Boom Tube, Shroom Shredder (if owned); the same key again = back to your last weapon |
| Q | Next owned weapon (melee and bow too) |
| Shift / K | Dodge roll |
| E | Interact: plant, water, harvest, chop, doors, build/upgrade on a lot or built building, open crates, start the range (hold E to repeat farm/chop) |
| T | Town Hall menu |
| Esc | Pause (settings: volume, fullscreen) |
| M / F11 / F5 | Mute / fullscreen / quick save |

Keys can be rebound in Settings > CONTROLS (v0.9). **Gamepad** (v0.9, Xbox names): left stick
move, right stick aim, RT / X attack, A use (hold to repeat), B / LT roll, Y reload, RB / LB
next / previous weapon, BACK Town Hall menu, START pause. In menus: D-pad / stick move the
focus, A select, B back, LB / RB tabs. Button prompts follow the device you use.

## Hooks (v0.5): why you play "one more day"
- **Daily goals**: every morning 2 day goals (plant, water, harvest, sell, chop,
  golden flowers) + 1 night goal (KO him, raid damage, crits, combo, dodges,
  minion KOs). Each pays coins; finishing all three pays a growing **sweep bonus**.
- **Night report**: at dawn you get up to 3 stars: *survived*, *house held*
  (lost < 40% HP), *fought back* (KO'd him or raided). Each star pays coins.
- **Golden flowers**: 12% of your blooms glow gold and pay +25 coins.
- **Combos**: chain hits within 2.5 s; every 5 hits = +2 coins. Best combo is a record.
- **Blood moon**: every 5th night the sky turns red, enemies are tougher
  and hit harder, waves are 30% bigger, and every fight reward is doubled.
- v0.7: **something to unlock every day or two** (Town Hall levels, guns, buildings,
  building levels), supply crates and the loot goblin by day, the Target Range record,
  new goals (crates, goblin, range, building, Town Hall, gun hits/KOs, waves) and 17 more medals.

## Arcade layer (v0.6): why you play "one more run"
The feel of an old Flash/Miniclip game: something pops, dings or levels up every few seconds.
- **Score x multiplier**: everything you do scores (hits, KOs, raids, farming, selling,
  goals, stars, golden flowers, dodges). The multiplier (x1..x8) grows with what you
  do, drains after 4 s of nothing, halves its bonus when you get hurt and resets when
  you are knocked out. x3 / x5 / x8 shout ON FIRE! / UNSTOPPABLE! / GODLIKE!.
- **XP and level-ups**: XP fills levels. Each level-up stops the game for a
  **LEVEL UP!** screen: pick 1 of 3 perk cards (mouse or 1-3). 51 perks in 4 rarities;
  stat perks (+damage, +HP, faster attacks...) and special ones (knock-outs explode,
  hits chain sparks, lifesteal, a sprinkler hat that waters for you, interest at dawn).
  Rarer cards get likelier the higher your level.
- **Callouts**: big comic text for crits, KOs, raids and fails ("SPLAT!", "BONKED!",
  "GET OFF MY LAWN!", "FACEPLANT!"), plus floating score pops.
- **Medals**: 57 medals since v0.7 (bronze, silver, gold, platinum; 10 secret) for lifetime feats:
  1,000 flowers, 100 KOs, a flawless night, beating MEGA BLUE, poking the title logo...
  They are global (all runs count) with a "MEDAL GET!" toast and a medals screen.
- **High score**: global records (high score, best level, best day) on the title screen,
  "NEW HIGH SCORE!" when you pass it mid-run.
- **Results screen** at game over: score tally, high score, medals from this run, the
  2 medals you are closest to ("SO CLOSE!"), then PLAY AGAIN / NEW GAME / TITLE.

## Combat feel (v0.5, v0.6)
- **Dodge roll** (Shift/K) with invincibility frames. Enemies **wind up**
  (lean back + glow) before they hit, so you can roll through or step away.
- **Crits** (15%, double damage, big knockback), knockback on every hit, damage
  numbers, screen shake, a few frames of hit-stop, particles and sounds.
- **KO launches** (v0.6): knocked-out enemies fly off spinning along the hit,
  bounce and poof; slow-mo + a white flash when the neighbor goes down.
  Coins fly from the world into your coin counter.
- **Power-ups** (v0.6, night only): enemies may drop one (neighbor 45%, minion 20%);
  it flies to you when you are close. **Rage Shroom**: +50% damage, faster attacks
  for 8 s. **Spore Bomb**: a blast that flings everything around you. **Speedy
  Spores**: faster running and rolling for 10 s. **Heal Cap**: 40% HP back.
- You wake up at full health every morning.

## MEGA BLUE (v0.6): the blood-moon boss
On a blood-moon night the neighbor hulks out into MEGA BLUE: 2.2x bigger, a boss
health bar at the top of the screen, and four telegraphed moves:
- **Swipe** up close.
- **Ground slam**: a glowing ring fills, he leaps and slams, a shockwave ring rolls
  outward. Dodge-roll through it or outrun it.
- **Charge**: a lane lights up, then he dashes down it. If he rams a building he is
  dazed for a moment: free hits.
- **Summon**: at 70% and 40% HP he calls 2 minions (they vanish at dawn).
- **Enrage** below 30%: red, faster, shorter tells, double shockwaves.

He goes for you when you are close, else he pounds your house. Beating him pays
60 coins (x2 under the blood moon), drops 3 power-ups and a huge score. At dawn he
shrinks back into the normal neighbor.

## Village and Town Hall (v0.7)
Your house is the **Town Hall**. Its level is the **village level** (1-5), upgraded in the
**town menu** (T, or E on the Town Hall board next to the house) for coins + wood. Each
level unlocks guns, buildings, new lots and the next building level, and gives the hall
more HP and a grander look (flag, towers, gold trim, sign, crown).

| Level | Unlocks |
|-------|---------|
| 1 | Spore Pistol; huts, Mushroom Home, Market Stall, Spore Turret; 6 village lots, 2 defense lots |
| 2 | Boomstick; Armory, Target Range, Spike Barricade; 1 village lot, 1 defense lot; building Lv 2 |
| 3 | SMG, Cap Rifle; Puffball Mortar; 1 village lot; building Lv 3 |
| 4 | Boom Tube; Tesla Shroom; 1 defense lot |
| 5 | Shroom Shredder |

**Villagers.** Every bed gets a villager: the Town Hall has 2-4 beds, each Mushroom Home 2
per level. Villagers have names and different looks, wander, chat in speech bubbles,
cheer at good news, sleep at night and **pay tax at dawn** (2-4 coins each). With an
**Armory** 2 / 4 / 6 of them grab pistols / SMGs / rifles at night and hold the line
around the Town Hall (the militia).

**Building levels.** Every building has 3 levels (the Target Range 2): E on it opens its
upgrade panel. Huts get a second worker and then work faster, guard huts arm their
guards (pistol, then SMG), the market stall pays coins at dawn, homes get more beds.
A building can't be a higher level than the Town Hall. Raiders damage buildings (cracks,
smoke, fire); at 0 HP a building is **wrecked** and stops working until dawn, when every
building is repaired for free.

**The blue village** grows too: one level every 3 days, never more than one level behind
yours. More huts, more minions, more decor and blue villagers, and bigger raid waves.

## The duel and difficulty (v0.8)
The neighbor is a rival, not a punching bag. He reads your attacks and dodge-rolls out of
shots and swings, chains combos, lunges at you when you kite, zig-zags when you hold a gun,
lobs spore bombs where you're going, leads his shots and enrages when he's almost down.
Hard but fair: every trick has a tell (glow, lane, ring, laser), and he never dodges during
his own wind-ups, so there's always a punish window. The difficulty setting (EASY / NORMAL /
HARD / BRUTAL) scales every enemy, turns the tricks up or off, and pays more coins when
it's harder.

## A run with an ending (v0.9)
A run is **12 nights** (~30 minutes on NORMAL). Blood moons on nights 5 and 10 are the
mid-run exams; night 12 is the **Final Night**: a blood moon with MEGA BLUE plus one more
raid wave, announced the day before and at dusk. A run badge under the clock shows
"NIGHT 4 / 12", the grudge level and three little houses that get crossed out as you
**strike** (flatten his house on a new night). Three strikes win early.

**Legacy** (between runs): every run pays legacy points (nights, KOs, strikes, MEGA BLUEs, a
win, all scaled by difficulty). The LEGACY screen on the title spends them on 15 unlocks:
starting gear (coins, wood, a pistol, a Mushroom Home, a perk pick, Town Hall Lv 2), small
stat boosts, rules (a tougher Town Hall, a cheaper first upgrade) and cosmetics (golden or
purple cap, dawn fireworks). A run keeps the unlocks it started with.

**Grudge levels 0-10** (chosen in the new-run panel; a win at level N opens N+1) stack one
modifier each: tougher enemies, his blaster from night 1, cheaper flowers, extra waves,
harder hits, stingy KO coins, angrier mobs, a meaner MEGA BLUE, a weaker Town Hall and,
at 10, a blood moon every third night. Difficulty (EASY..BRUTAL) stays the accessibility
setting; grudge is the replay ladder.

## Two players (v0.9)
Pick SOLO / CO-OP / VERSUS in the new-run panel or the pause menu, then player 2 presses A
on a second pad (or Enter for the shared keyboard). The screen splits in two.
- **Co-op:** player 2 is the **Buddy**, a yellow-cap mushroom who farms, chops, opens doors,
  shoots and rolls, and gets back up at the Town Hall after a knockout.
- **Versus:** player 2 **is the blue neighbor** at night: walk, swing (with his glowing tell),
  roll, lob spore bombs, and fire his blaster once he has it. Points for knockouts, wrecked
  buildings and the Town Hall ("BLUE WINS!"); player 1 scores by knocking him out.
- Steam Remote Play Together works because the friend's controller arrives as a local pad.

## The first ten minutes (v0.9)
A guided tutorial walks a new player through day 1, night 1 and day 2 (walk, plant, water,
harvest, sell, buy, defend, the Town Hall and day jobs), driven by real actions. The world
waits during the farm steps. The HUD starts small and adds each part when it first matters.
Banners, toasts and messages queue instead of piling up. One-time hints explain the big
"firsts" (first gun, first blood moon, first perk, first wrecked building). Everything can
be skipped, and the tutorial can be replayed from the settings.

## Villagers at work (v0.8)
Your villagers aren't just tax payers: by day they farm your fields and chop trees, and they
come help where you are. The Town Hall menu's DAY JOBS panel says how many farm, how many
chop and how many are free (free villagers wander and chat). They're slower than hut workers,
get faster as the Town Hall grows, and go home at night (or grab guns, if the Armory arms them).

## Guns (v0.7)
Bought in the shop's GUNS tab once the Town Hall is high enough. Aim with the mouse,
click (or Space) to fire, hold for automatic guns. Each gun has its own magazine (kept
while you swap); R reloads, an empty gun reloads by itself, dawn refills everything. Big
guns kick you back and slow you down. Guns only hurt enemies at night (by day: the goblin,
crates and range targets).

| Gun | Key | Town Hall | Cost | What it does |
|-----|-----|-----------|------|--------------|
| Spore Pistol | 1 | 1 | 40 | 16 damage, 9 shots, snappy and accurate |
| Boomstick | 2 | 2 | 110 | 7 pellets x 9, short range, 5 shells |
| Spore-Matic SMG | 3 | 3 | 220 | 8 damage, automatic, 32 rounds |
| Cap Rifle | 4 | 3 | 320 | 50 damage, pierces 3 enemies, very long range |
| Boom Tube | 5 | 4 | 480 | Rocket: 70 damage in a 130 px blast, launches mushrooms, 2 rockets |
| Shroom Shredder | 6 | 5 | 850 | Minigun: spins up, 7 damage 20x a second, 200 rounds, you walk at 60% |

Mushroom Muscles adds +10% gun damage per level (on every bullet and pellet).

## Raid waves (v0.7)
Every night the blue village attacks in **2-4 waves** (more every 2 nights; bigger with the
nights, his village level and the blood moon). A war horn and "WAVE n!" announce each wave;
the raiders run in from the east edge and go for your villagers, buildings, defenses, the
Town Hall, and you when you come close. Clearing a wave pays coins; clearing every wave of
the night pays a "VILLAGE DEFENDED!" bonus. Raiders left at dawn run home.

| Raider | From night | How to beat it |
|--------|------------|----------------|
| Grunt | 1 | Club brawler: glows before it swings (roll away) |
| Gunner | 2 | Shows a laser where it will shoot, then fires slow glowing blue bolts: step aside or roll through |
| Bomber | 3 | Runs at a building and blows up. Knock it out first: its dropped bomb hurts the raiders around it |
| Shield | 4 | Blocks bullets from the front until the shield breaks: hit it up close or from behind |

The neighbor still marches on your Town Hall, and from night 3 he carries a blaster: he
stops, aims a laser and fires a 3-shot burst between melee attacks.

## Defenses (v0.7)
Built on **defense lots** around the Town Hall (2 at first, 4 at Town Hall Lv 4). They only
work at night, show their range ring when you stand near them, and stop while wrecked.

| Defense | Town Hall | What it does |
|---------|-----------|--------------|
| Spore Turret | 1 | Turning machine-gun head, bursts of bullets; Lv 3 adds a spore cannon shell |
| Spike Barricade | 2 | A wall in the raiders' way; spikes and pricks back; rubble you can walk through when wrecked |
| Puffball Mortar | 3 | Lobs shells (a red ring shows where) that splash and knock back; Lv 3 fires two |
| Tesla Shroom | 4 | Chain lightning that jumps between enemies |

## Day fun (v0.7)
- **Supply drops** (1-2 a day): a plane's shadow sweeps over, a crate parachutes down near
  you. E or shoot it: coins, wood, a power-up, an ammo crate (bigger magazines, faster
  reloads for 45 s) or, rarely, a free gun.
- **The loot goblin** (day 2 and most days after): a golden thief mushroom that runs,
  dodges and taunts. Every hit drops coins, catching him pays a jackpot; he escapes after
  20 s.
- **Target Range** (building, Town Hall Lv 2): E by day starts a 20 s round of pop-up
  targets. Bullseyes, blue neighbor cut-outs, fast gold stars; don't hit the red friend.
  Streaks multiply the score; the first round of a day pays coins, the record is kept.

## The world (from the sketch video)
One screen, side-on view, 1920x1080. Left to right:

| Thing | Where | What it does |
|-------|-------|--------------|
| SHOP tower (tall red mushroom) | far left | Walk in (day only): the shopkeeper sells upgrades + weapons and buys flowers |
| Your farm plot | left, in front of your house | 8 spots: plant (1 coin each), water, harvest 2+ flowers each |
| Red house = **Town Hall** (yours) | left-centre | Defend it. 0 HP = game over. Walk in to nap. Board next to it: town menu |
| Defense lots | around the Town Hall | Turrets, barricades, mortars, Tesla Shrooms (v0.7) |
| Blue house (neighbor) | centre | Raid it at night for coins, or sneak in and loot his chest |
| Neighbor's farm plot (mirrored) | right of his house | He farms it by day; you can steal his blooms at night |
| Blue mushroom (neighbor) | by his farm | The enemy AI |
| TOWN sign | far right | Future area (not built yet) |
| **Homestead** (west of the shop) | far left, new in v0.4 | 4 fields for sale, trees, your village (6 lots, 8 since v0.7), your villagers |
| Neighbor's camp = the blue village | right of his farm | His minion huts appear as he hires; it grows with his village level. Raiders come from the east edge |
| Trees | all over | Chop for wood; they grow back the next morning |
| Road | along the bottom | A dirt road with a cobbled street through the village. Decoration (no speed bonus) |

## Characters
**Red mushroom (player).** 100 HP. Moves in 8 directions. Fights with the equipped weapon (fists, sword, bow or a gun); melee and the bow aim the way it last walked, guns aim at the mouse.
When knocked out: disappears for 3 s, respawns at the start spot, full HP.

**Blue mushroom (neighbor).** State machine:
`HOME` / `FARM` (day: tends his plot spot by spot) -> `MARCH` (night) -> `ATTACK_HOUSE`, switching to
`CHASE_PLAYER` when you get within 200 px or hit his house, then
`RETREAT` at dawn. When knocked out he is gone for 9 s.
He gets more HP and damage every night. From night 3 he also shoots (see Raid waves).
On blood-moon nights he becomes MEGA BLUE (see above).

## Weapons
Bought in the shop (MELEE and GUNS tabs), switched with **Q** (all) or **1-6** (guns), or
equipped in the shop. Attacking only hurts enemies at night (by day: any-time targets).

| Weapon | Cost | Damage | Cooldown | How it hits |
|--------|------|--------|----------|-------------|
| Fists | start | 10 | 0.4 s | Short punch in front of you |
| Sword | 20 | 20 | 0.5 s | Wider swing, hits everything in front |
| Bow | 30 | 12 | 0.7 s | Arrow flies up to 560 px, stops at the first enemy or building |
| Guns | 40-850 | see Guns above | | Bullets (ammo, reloads) |

Mushroom Muscles adds +5 damage per level to melee weapons and the bow, +10% to guns.
Data: `data/weapons/*.tres`.

## Interiors
Walk up to a door and press **E**; the screen fades and you are inside.
The world keeps going outside (the night timer runs, the neighbor keeps attacking your house!).

| Room | Open | Inside |
|------|------|--------|
| Shop | day | Shopkeeper behind the counter: E opens the shop menu |
| Your house | always | Bed: nap to heal to full, once per day and once per night |
| Neighbor's house | night | His chest: coins once per night (25 + 10 per night after the first) |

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
- **Wood:** chop a tree with E (3 chops, hold E) for 6 wood. Stumps grow back at dawn.

## Village and helpers (v0.4, costs and levels from v0.7)
Village lots west of your fields (6, plus 2 that open with the Town Hall). E on a lot opens
the build menu (cards by category, locks show the Town Hall level they need):

| Building | Cost | What you get |
|----------|------|--------------|
| Woodcutter Hut | 15 coins + 4 wood | A woodcutter who chops trees all day (wood goes to you); 2 from Lv 2 |
| Farmhand Hut | 25 coins + 8 wood | A farmhand who plants (with your coins), waters and harvests your fields; 2 from Lv 2 |
| Guard Hut | 35 coins + 10 wood | A guard who defends your house at night (pistol from Lv 2, SMG + a second guard at Lv 3) |
| Market Stall (max 1) | 25 coins + 8 wood | Sell flowers in the village; sells your leftovers at dusk; pays 12 / 30 coins at dawn at Lv 2 / 3 |
| Mushroom Home | 30 coins + 10 wood | 2 beds per level: more villagers, more tax |
| Armory (max 1, Town Hall 2) | 90 coins + 25 wood | Arms 2 / 4 / 6 villagers at night |
| Target Range (max 1, Town Hall 2) | 90 coins + 20 wood | The shooting mini-game |

Workers go home at dusk and sleep in their hut. Helpers that get knocked out
come back after 12 s.

**The neighbor hires too.** Every dawn he hires blue minions: one for each
helper you have, and at least one every 3 days anyway (max 3 at his village level 1,
up to 7 at level 5). A blue hut appears in his camp for each. By day they farm his plot;
at night they raid your house and attack you or your helpers if you come close. Knock one
out: +6 coins. So helpers make your days easier and your nights harder: build guards too.

## Farming
Each plot has **8 spots** (2 per furrow), planted **one seed at a time**: walk up,
the nearest spot gets a yellow ring, press E.

5 growth stages (from the sketch animation; pre-rendered since v0.6, 3 looks per stage):
empty -> seeded -> sprout -> growing -> budding -> **blooming**.
Each stage takes 5 s of growth (faster with Fertilizer).

**Watering:** a plant only grows while it has water. One watering lasts 10 s of
growth, so a plant needs about 2 waterings. Thirsty plants show a bobbing blue
drop; watered soil is darker. Plants only grow in daylight (you can still water at night).

E on a spot does the obvious thing: plant if empty, water if thirsty, harvest if blooming.

**The neighbor's farm** works the same with blue flowers. His spots are off limits
by day; at night you can **steal** his blooming flowers (2 each).

## Economy
- Start: 60 coins
- Seeds: 1 coin per spot
- Each harvested spot: 2 flowers (Bigger Harvest: chance of +1)
- Flowers sell for 5 coins each (more with Prettier Flowers)
- Stealing a blooming neighbor spot at night: 2 flowers
- Knock out the neighbor: +12 coins (MEGA BLUE: +60); a minion +6; a raider +4..7
- Clear a raid wave: +4 (+2 per night); every wave of the night: +20 (+8 per night)
- Flatten his house: +60 coins
- Loot his chest at night: 25 coins (+10 per night)
- Villagers' tax at dawn: 2-4 coins each; market stall income at Lv 2-3
- Supply crates, the loot goblin, the Target Range's daily round
- Wood: trees (6 per tree), woodcutters, crates. Spent on the Town Hall and buildings
- Weapons: sword 20, bow 30, guns 40-850 coins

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
| Mushroom | Mushroom Muscles | +5 damage with melee and the bow, +10% with guns | 5 |
| Mushroom | Mushroom Boots | +30 move speed | 3 |

Exact numbers: `data/upgrades/*.tres`. Cost curve: `base_cost * multiplier ^ level`.
Since v0.7 the shop shows them in HERO / FARM / TOWN tabs (TOWN also has the Town Hall card).

## Win / lose
- **Lose:** your house (the Town Hall) reaches 0 HP. The results screen shows your score and medals;
  PLAY AGAIN reloads the last dawn autosave, NEW GAME starts fresh.
- **Win (v0.9):** survive the **Final Night** (night 12) with the Town Hall standing, or flatten his
  house on **3 different nights**. Either way he moves out ("HE MOVED OUT!"). Then KEEP PLAYING
  (endless), start a new run, or go to the title. See "A run with an ending" below.

## Camera
The camera follows you, zoomed in 2x, and the game runs fullscreen (F11 toggles).
Buildings are solid: you walk around them or behind them.

## Tone and art
v0.1-v0.5: hand-drawn, thick black outlines, flat saturated colours (see `reference/`).
Since v0.6: **pre-rendered 3D** sprites (like late-90s pre-rendered games): lit, textured,
detailed, with a thin dark outline, all lit by one sun from the upper left (decision 0014).
The mushrooms have exaggerated cartoon faces (smug, rage, pain, KO, cheer) in our own style
(v0.9, decision 0018): big eyes, thick brows that carry the emotion, small mouths; the hero
smirks, the neighbor hides a smug smirk under a bushy mustache. The joke is the contrast: a
realistic body with a cartoon face. No meme faces or meme catchphrases.
Silly, not scary. Loud and bouncy like an old Miniclip game.

## Open questions
- Should the neighbor also trample your flowers at night (revenge for stealing)?
- Arrow ammo for the bow, now that guns have magazines? (The neighbor got a gun in v0.7.)
- Should raiders also go for your fields?
- Should the blue village be raidable (his huts, his defenses), not only his house?
- Should watering need water from a well (refill the can)?
- Should minions also trample or steal from your fields?
- What is in TOWN? More shops, quests, a second neighbor?
- Should there be a real "win"?
- Should anything carry over between runs besides medals and records (unlockable
  starting perks, cosmetics)?
- More bosses (a different one each blood moon)?
