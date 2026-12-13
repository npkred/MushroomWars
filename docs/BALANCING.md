# Balancing notes

All numbers: `data/game_config.gd` (general) and `data/upgrades/*.tres` (upgrades).
Write down **why** you change a number here, so you don't undo a fix later.

## Values from v0.5.0 (unchanged in v0.6) and reasons
v0.7 made the loop faster and changed many of these (day/night length, growth, water,
prices, rewards, hut and weapon costs): the v0.7 section below has the current values.
| Setting | Value | Why |
|---------|-------|-----|
| Day / night length | 120 s / 75 s | Day long enough for 1 harvest + shopping; night short and intense |
| Growth | 10 s x 4 stages = 40 s, only while watered | ~2 harvests per day if you keep up with watering |
| Water lasts | 20 s of growth | ~2 waterings per plant: enough chores to matter, not enough to annoy |
| Seed cost / flowers per spot / price | 1 / 2 / 3 | Full plot (8 spots) = 16 flowers = 48 coins for 8 coins of seeds (+40). More work than v0.1 (plant + 2 waters + harvest per spot), so a bigger payout |
| House (Town Hall) HP | 300 (v0.7; was 200), +25% repair at dawn | Night 1 neighbor deals ~6 dmg/0.9 s and 5 grunts join him: an undefended night 1 is lost in ~30 s (measured, idle player) |
| Neighbor | 60 HP +15/night, 6 dmg +2/night | Forces upgrades by roughly night 4-5 |
| Raid reward | 25 coins | Worth the risk of leaving your house |
| Player | 100 HP | |
| Fists | 10 dmg, 0.4 s, reach 48 | Night 1 neighbor needs 6 hits (25 DPS) |
| Sword | 30 coins, 20 dmg, 0.5 s, reach 64 | 40 DPS: the "I'm defending tonight" buy, one harvest's worth |
| Bow | 45 coins, 12 dmg, 0.7 s, 560 px at 750 px/s | ~17 DPS but hits from safety, can hit his house from the road. Lower DPS keeps the sword relevant |
| Mushroom Muscles | +5 dmg per level, to every weapon | Flat bonus helps fast weapons most |
| Neighbor's chest | 10 coins + 5 per night after the first, once per night | A smaller, sneakier alternative to the 25-coin raid |
| More Farmland | 40 / 60 / 90 / 135 coins, 4 fields | A field pays back in ~1 harvest; the 4th costs a few days of farming |
| Big Watering Can | 20 / 40 coins, splash radius 38 / 76 px | Lv1 = the 2-3 nearest plants, Lv2 = most of a field |
| Top up water | below 60% | Lets you water ahead without spamming E on full plants |
| Trees | 4 chops -> 4 wood, regrow next dawn, 8 trees | ~32 wood/day if you chop them all |
| Woodcutter / Farmhand / Guard / Stall | 20c+6w / 35c+12w / 45c+16w / 30c+10w | Woodcutter first is cheapest so wood snowballs; guard is the night investment |
| Helper speed / work | 150 px/s, 1.2 s per spot, 1 s per chop | Slower than you: helps, doesn't replace you |
| Guard | 70 HP, 8 dmg / 1 s, 260 px around your house | Holds one minion, not the neighbor + 3 minions |
| Minion | 40 HP +8/night, 3 dmg +1/night, +3 coins when KO'd | Weaker than the neighbor, but there can be 3 |
| Neighbor hires | one per helper you have, at least one per 3 days, max 3, decided at dawn | Arms race: helpers make your days easier but your nights harder |
| Nap (bed) | full heal, once per day + once per night | Reason to go home between fights, costs walking time |
| Wake up | full heal at every dawn | Every night starts fair; the bed is for mid-night top-ups |
| Dodge roll | 640 px/s for 0.22 s, i-frames 0.32 s, cooldown 0.55 s | Can roll through a wind-up if you read it; cooldown stops roll-spam |
| Enemy wind-ups | neighbor 0.32 s, minion 0.4 s, reach x1.35 to land | Telegraphed hits = something to react to (roll or back off) |
| Crits | 15% chance, x2 damage, double knockback | A crit every ~7 hits: frequent enough to feel, rare enough to cheer |
| Knockback | 260 px/s (crit 520), decays x9/s; player gets 200 | Hits feel heavy; a crit interrupts a wind-up |
| Combo | 2.5 s window, +2 coins every 5 hits | Rewards staying aggressive; small enough not to beat farming |
| Golden flowers | 12% of your blooms, +15 coins on harvest | About 1 per field per harvest: a little jackpot to look for |
| Daily goals | 2 day + 1 night goal, ~6-20 coins each, sweep bonus 15 +5/day | A short to-do list every morning; the sweep bonus is the "one more day" hook |
| Night stars | 3 stars (survived, house lost < 40%, KO'd him or raided), 5 +2/night coins each | Pays for playing well at night, not only for surviving |
| Blood moon | every 5th night: enemies x1.4 HP, x1.3 damage, rewards x2 | A spike to prepare for; double pay makes it exciting, not just punishing |

## v0.6: arcade, power-ups and the boss
Where: `data/game_config.gd`, the v0.6 core block (`XP_BASE`, `XP_GROWTH`, `MAGNET_RADIUS`,
`MIN_ATTACK_COOLDOWN`) and the sections `[B1 ARCADE]` (score, XP, multiplier, perks,
callouts), `[B3 MAYHEM]` (KO launch, power-ups, boss), `[A2 BUILDINGS]` (house looks).
Perks: `data/perks/perk_catalog.gd`. Power-up drop weights: `scenes/mayhem/powerups/powerup_catalog.gd`.
Score and XP never pay coins, so the economy above still holds. Perks can change any
derived stat (through `Arcade.modify()`), so the numbers above are the no-perk values.

### Score and XP (score is x the multiplier and x `score_gain` perks)
| Event | Score | XP | Heat | Why |
|-------|-------|----|------|-----|
| Your hit | 5 per damage (crit x2) | 2 (+2 crit) | +0.1 (crit +0.25) | Fighting is the main score source |
| KO: neighbor / minion / boss | 1000 / 400 / 10000 | 40 / 20 / 300 | +1 / +0.5 / +3 | A KO is the big pop; not your KO (no hit in the last 4 s) = 25% assist, no XP |
| Each extra KO within 3 s | +500 | - | +0.5 | Multi-KOs (DOUBLE KO!...) |
| Every 5 combo hits | 100 x (combo / 5) | - | +0.4 | Rewards staying aggressive |
| Raid (his house falls) | 2500 | 80 | +1.5 | Worth the trip |
| Plant / water / harvest / wood | 10 / 5 / 15 per flower / 10 per piece | 4 / 3 / 3 per flower / 2 per piece | +0.05 | Days score too, slowly; helpers' work = 50% score, no XP |
| Golden flower / steal / sell / dodge | 250 / 30 per flower / 5 per coin / 60 | 25 / 4 per flower / 1 per 3 coins / 6 | +0.5 / +0.1 / +0.3 / +0.3 | |
| Goal / all goals | 500 / 2000 | 30 / 75 | +0.5 | |
| Night report | 750 per star, +1500 for 3 stars | 12 per star | - | |
| Boss defeated / power-up | 5000 / 200 | 150 / 8 | - | On top of the boss KO |
| 15 s fighting at night unhurt | 300 ("UNTOUCHABLE!") | - | +0.5 | Rewards dodging |

### Multiplier
| Setting | Value | Why |
|---------|-------|-----|
| Range | x1 .. x8 | High enough to chase, low enough that one great night doesn't dwarf a run |
| Hold | 4 s without heat, then it drains 0.3/s (+12% per point above x1) | Keep doing things; a quiet moment costs a bit, not everything |
| Hurt | keep 50% of the bonus | Getting hit hurts the score, not only the HP |
| Knocked out | back to x1 | The big penalty |
| Callouts | x3 ON FIRE!, x5 UNSTOPPABLE!, x8 GODLIKE! | Milestones to aim for |

### Levels and perk cards
| Setting | Value | Why |
|---------|-------|-----|
| XP per level | v0.7: 60 x 1.25^(level - 1): 60, 75, 94, 117, 146, 183 ... (v0.6: 100 x 1.35^(level - 1)) | Early level-ups come fast, later ones slow down |
| Cards | 3 per level-up (Lucky Clover: 4) | Pick 1 of 3, the Miniclip classic |
| Rarity weight | common 100, rare 42 (+2 per level), epic 14 (+1.5), legendary 3 (+0.6), counted from level 2 | Rarer cards get likelier later in a run |
| Perks | 37: 15 common, 12 rare, 7 epic, 3 legendary; 20 with special effects | Enough variety that runs differ |
| All perks maxed | +3000 score per level-up | Nothing left to offer |
| Attack cooldown floor | 0.12 s | Stacked speed perks can't make attacks instant |

Key perk numbers: Kaboom Spores blast 130 px (+25 per stack), 80% of weapon damage x stacks,
knockback 700; Spore Lord 15% of hits; Zap Cap 40% damage to an enemy within 190 px;
Vampire Cap heals 8% of damage; Cha-Ching 2 coins per crit per stack; Spiky Cap returns
60% of weapon damage within 110 px; Snack Break +8 HP per KO; Piggy Bank 10% interest at
dawn (max 25 per stack); Haggler +15% selling coins; Sprinkler Hat 110 px (+40) every 0.6 s;
Rolling Thunder 70% damage; Adrenaline 3 s; Berserker below 40% HP; Rage Quit 260 px;
Hype Man +2 s hold and 35% slower drain; Plot Armor keeps 75%; Clout floor +0.5 per stack.

### Power-ups (night only)
| Setting | Value | Why |
|---------|-------|-----|
| Drop chance | neighbor 45%, minion 20%; the boss drops 3 different ones | Something to grab after most fights |
| Weights | Rage 3, Speedy 3, Heal 2.5 x (0.3 + 2.5 x missing HP fraction), Spore Bomb 2 | Heals show up when you need them |
| Lifetime | 16 s, picked up at 22 px, fly to you within the magnet radius (90 px base) at 560 px/s | Grab it now or lose it |
| Rage Shroom | 8 s: damage x1.5, attack cooldown x0.6 | Short frenzy |
| Speedy Spores | 10 s: move speed x1.4, dodge cooldown x0.5 | Roll-spam fun |
| Heal Cap | 40% of max HP | A mid-fight save, not a full reset |
| Spore Bomb | 230 px blast, 30 + 4 per night damage, knockback 950 | Clears a crowd |

### MEGA BLUE (blood-moon boss)
Formulas live in GameState derived stats (`get_boss_max_hp()`, `get_boss_move_damage(base)`,
`get_boss_reward()`); he only appears under a blood moon, so the blood-moon multipliers
always apply.

| Setting | Value | Why |
|---------|-------|-----|
| HP | (260 + 30 per night after the first) x 1.4: 532 on night 5, 742 on night 10 | A real fight, but one blood moon long |
| Moves | slam 16, charge 12, swipe 10 damage, +2 per night, x1.3 (night 5: 31 / 26 / 23) | Telegraphed: the slam's tell is 1 s, the charge's 0.8 s |
| Reward | 60 coins x reward multiplier (x2 under the blood moon = 120) | Pays like a good raid or two |
| Shockwave | grows to 340 px in 0.8 s, hurts in a 36 px band | Dodge-roll through it or outrun it |
| Charge | up to 520 px at 980 px/s; dazed 1.4 s after hitting a building | Bait him into a wall for free hits |
| Summons | 2 minions at 70% and 40% HP (they vanish at dawn) | Phases |
| Enrage | below 30% HP: speed x1.35, move cooldown x0.6, tells x0.75, double shockwave | A frantic finish |
| Knockback taken | x0.2 | He's huge |

### Houses look damaged
Cracked below 66% HP, wrecked below 33%, a ruin when destroyed (`HOUSE_CRACKED_BELOW`,
`HOUSE_WRECKED_BELOW`). Purely visual.

## v0.7: faster loop, villages, guns, waves, defenses, fun
Where: `data/game_config.gd` (top of the file for the loop; `[CORE]`, `[G1 GUNS]`,
`[G2 WAVES]`, `[V1 VILLAGE]`, `[V2 DEFENSES]`, `[F1 FUN]` sections), guns in
`data/weapons/*.tres`, buildings and defenses (costs, HP, levels) in `data/buildings/*.tres`,
per-level defense numbers in `GameConfig.DEFENSE_STATS`. The user asked for faster
progression and shorter days and nights: "something new to unlock every day or two".

### Faster loop (groundwork)
| Setting | v0.6 | v0.7 | Why |
|---------|------|------|-----|
| Day / night / twilight | 120 / 75 / 8 s | 70 / 50 / 6 s | Shorter days and nights, as asked |
| Growth per stage / water lasts | 10 s / 20 s | 5 s / 10 s | Halved with the day: still ~2 waterings per plant, 2+ harvests a day |
| Start coins | 10 | 60 | A pistol (40) or a first hut on day 1 |
| Flower price | 3 | 5 | Farming keeps up with the bigger prices |
| Raid / neighbor KO / minion KO | 25 / 5 / 3 | 60 / 12 / 6 | Fighting pays more |
| Chest | 10 + 5 per night | 25 + 10 per night | |
| Golden flower | +15 | +25 | |
| Goal sweep bonus | 15 + 5 per day | 30 + 10 per day | |
| Night stars | 5 + 2 per night each | 10 + 4 per night each | |
| Trees | 4 chops -> 4 wood | 3 chops -> 6 wood | Wood is a main currency now (Town Hall, buildings) |
| Respawns: you / neighbor / helpers | 4 / 12 / 20 s | 3 / 9 / 12 s | Scaled to the shorter night |
| XP | 100 x 1.35^(level - 1) | 60 x 1.25^(level - 1) | More level-ups per (shorter) run |
| Sword / bow | 30 / 45 | 20 / 30 | Cheap melee/ranged before the first gun |
| Huts: woodcutter / farmhand / guard / stall | 20c+6w / 35c+12w / 45c+16w / 30c+10w | 15c+4w / 25c+8w / 35c+10w / 25c+8w | First buildings on day 1-2 |

Upgrade cost curves (`cost = base_cost x cost_multiplier ^ level`), base costs unchanged:
| Upgrade | Multiplier v0.6 -> v0.7 |
|---------|-------------------------|
| Sturdy Walls, Fertilizer, Bigger Harvest, Mushroom Muscles | 1.6 -> 1.4 |
| Prettier Flowers, Thorny Fence | 1.8 -> 1.55 |
| More Farmland | 1.5 -> 1.35 |
| Big Watering Can | 2.0 -> 1.7 |
| Mushroom Boots | 1.7 -> 1.45 |

### Village level (Town Hall)
| Level | Cost to reach | Unlocks | Town Hall HP | Beds in the hall | Tax per villager |
|-------|---------------|---------|--------------|------------------|------------------|
| 1 | start | Spore Pistol; woodcutter / farmhand / guard huts, Mushroom Home, market stall, Spore Turret; `VillageSite1..6`, `DefenseSite1..2` | base | 2 | 2 |
| 2 | 120 coins + 25 wood | Boomstick; Armory, Target Range, Spike Barricade; `VillageSite7`, `DefenseSite3`; buildings to Lv 2 | +120 | 2 | 2 |
| 3 | 300 + 60 | SMG, Cap Rifle; Puffball Mortar; `VillageSite8`; buildings to Lv 3 | +240 | 3 | 3 |
| 4 | 600 + 100 | Boom Tube; Tesla Shroom; `DefenseSite4` | +360 | 3 | 3 |
| 5 | 1000 + 160 | Shroom Shredder | +480 | 4 | 4 |
Why: each level is a goal a day or two away and always brings a new gun or building.
A building can't be raised above the Town Hall level.

### Village buildings
| Building | Town Hall | Build | To Lv 2 | To Lv 3 | HP (+ per level) | Per level 1 / 2 / 3 |
|----------|-----------|-------|---------|---------|------------------|---------------------|
| Woodcutter Hut | 1 | 15c + 4w | 50 + 10 | 120 + 25 | 120 (+60) | workers 1 / 2 / 2, speed x1 / x1 / x1.6 |
| Farmhand Hut | 1 | 25 + 8 | 60 + 15 | 140 + 35 | 120 (+60) | workers 1 / 2 / 2, speed x1 / x1 / x1.6 |
| Guard Hut | 1 | 35 + 10 | 80 + 20 | 180 + 40 | 160 (+80) | guards 1 / 1 / 2, gun - / pistol / SMG |
| Market Stall (max 1) | 1 | 25 + 8 | 70 + 15 | 160 + 30 | 100 (+50) | dawn income 0 / 12 / 30 |
| Mushroom Home | 1 | 30 + 10 | 60 + 15 | 150 + 35 | 110 (+50) | beds 2 / 4 / 6 |
| Armory (max 1) | 2 | 90 + 25 | 150 + 30 | 300 + 60 | 200 (+90) | militia 2 / 4 / 6 with pistols / SMGs / rifles |
| Target Range (max 1, 2 levels) | 2 | 90 + 20 | 140 + 30 | - | 160 (+60) | round 20 / 25 s |
Wrecked buildings stop working until dawn; every building is repaired to full at dawn for free.

**Villagers and tax.** Population = beds (Town Hall + homes x level), at most `VILLAGER_MAX` 22
per side. At dawn each villager pays `TAX_PER_VILLAGER` (2 / 2 / 3 / 3 / 4 by village level), plus
building income. Example: Town Hall Lv 1 (2 beds) + two Lv 1 homes = 6 villagers = 12 coins a dawn.
Homes pay for themselves in a few days and feed the Armory's militia.

**Armed villagers** (`VILLAGER_GUNS`; they start shooting within 300 px and keep 90 px away):
| Gun | Damage | Cooldown | Range | Burst |
|-----|--------|----------|-------|-------|
| pistol | 6 | 0.8 s | 340 | 1 |
| smg | 3 | 0.13 s | 300 | 5, then 1.1 s pause |
| rifle | 15 | 1.5 s | 470 | 1 |
Weaker than your guns on purpose: they help hold the line, you do the killing.

**The blue village**: level 1 + 1 every 3 days, never more than one level behind yours (max 5).
Minion cap per blue level 3 / 4 / 5 / 6 / 7 (he still hires one per helper you have, and one
every 3 days, plus one per blue level above 1); unarmed blue villagers 2..6. Each blue level
adds 0.75 raiders to every wave.

### Guns (`data/weapons/*.tres`)
| Gun (id) | Key | Town Hall | Cost | Damage | Cooldown | Mag / reload | Reach / bullet speed | Notes | Burst / sustained DPS |
|----------|-----|-----------|------|--------|----------|--------------|----------------------|-------|-----------------------|
| Spore Pistol (`pistol`) | 1 | 1 | 40 | 16 | 0.22 s | 9 / 0.85 s | 640 / 1700 | spread 3 deg | 73 / 51 |
| Boomstick (`shotgun`) | 2 | 2 | 110 | 9 x 7 pellets | 0.72 s | 5 / 1.35 s | 380 / 1350 | spread 24 deg, speed x0.95 | 88 / 64 (all pellets) |
| Spore-Matic SMG (`smg`) | 3 | 3 | 220 | 8 | 0.075 s, auto | 32 / 1.35 s | 540 / 1650 | spread 10 deg | 107 / 68 |
| Cap Rifle (`rifle`) | 4 | 3 | 320 | 50 | 0.7 s | 5 / 1.6 s | 1100 / 2600 | pierces 3, speed x0.95 | 71 / 49 per target |
| Boom Tube (`rocket`) | 5 | 4 | 480 | 70, blast r 130 | 0.9 s | 2 / 1.8 s | 820 / 720 | knockback 950, speed x0.85 | 78 / 39 per target, area |
| Shroom Shredder (`minigun`) | 6 | 5 | 850 | 7 | 0.05 s, auto | 200 / 3.0 s | 620 / 1800 | 0.55 s spin-up, spread 12 deg, speed x0.6 | 140 / 108 |
Sustained = a full magazine plus its reload, every bullet hitting. Compare fists 25 and sword 40 DPS.
- **Mushroom Muscles on guns**: +2% per strength point (`GUN_STRENGTH_PCT_PER_POINT`) = +10% per
  level, on each bullet/pellet. A flat +5 would give the shotgun +35 per shot and the minigun +100%.
- Infinite reserve ammo: only the magazine matters; dawn refills every gun. Ammo crates: magazines
  x1.5 and reloads x0.5 for 45 s.
- Feel numbers (`GUN_*`): swap 0.2 s, input buffer 0.18 s, mouse aim for 2.5 s after the mouse
  moved, aim assist 22 deg cone x 0.9 reach, bloom from 30% to full spread over 6 shots, hit
  shake 0.2 and hit-stop 0.03 s for semi-autos only, bullets catch characters within 10 px (enemy
  bullets 5 px).
Why: a clear step up per Town Hall level; the pistol is cheap enough for night 1, the minigun is
the end-game toy. Night-1 grunts have 28 HP: two pistol shots.

### Raid waves (`[G2 WAVES]`)
- Waves tonight = `WAVES_BASE` 2 + 1 every 2 nights, max 4.
- Raiders in wave w of night n = floor(2 + 0.6 (n - 1) + 1.0 (w - 1) + 0.75 (blue level - 1)),
  x1.3 under the blood moon, 1..10.
- At most 8 raiders alive at once (3 while MEGA BLUE stands); the rest wait.
- Timing: first wave 2.5 s after dusk (5.5 s on boss nights), war horn 1.5 s before each wave,
  0.55 s between raiders running in, 3.5 s breather after a cleared wave. Each wave gets an equal
  share of the night (at least 8 s), and none starts in the last 6 s.
- Rewards: wave cleared 4 + 2 per night, all waves 20 + 8 per night (both x2 under the blood moon).

With the blue level growing by days only:
| Night | Blue level | Raiders per wave | Wave coins | All-waves bonus |
|-------|------------|------------------|------------|-----------------|
| 1 | 1 | 2, 3 | 4 | 20 |
| 2 | 1 | 2, 3 | 6 | 28 |
| 3 | 1 | 3, 4, 5 | 8 | 36 |
| 4 | 2 | 4, 5, 6 | 10 | 44 |
| 5 (blood moon) | 2 | 6, 7, 9, 10 | 24 | 104 |
| 7 | 3 | 7, 8, 9, 10 | 16 | 68 |

Raiders (HP and damage + per night after the first, x1.4 / x1.3 under the blood moon):
| Kind | From night | Weight | Max per wave | HP | Damage | Speed | KO coins |
|------|------------|--------|--------------|----|--------|-------|----------|
| grunt | 1 | 5 | - | 28 (+5) | 6 (+1) | 150 | 4 |
| gunner | 2 | 3 | 4 | 20 (+4) | 5 (+1) per bullet | 120 | 5 |
| bomber | 3 | 1.6 | 2 | 14 (+3) | 34 (+5) to buildings, x0.5 to characters | 205 | 5 |
| shield | 4 | 1.4 | 2 | 40 (+7) | 7 (+1) | 105 | 7 |
- Melee: 0.45 s wind-up, reach 46, 1 s between swings; they come for you within 190 px (gunners 380).
- Gunners keep 140-320 px, aim 0.8 s (the aim locks 0.25 s before the shot), 1.7 s cooldown,
  1 bullet per burst + 1 every 3 nights (max 3), 380 px/s bullets that fly 520 px. Slow on purpose:
  your bullets fly ~1500 px/s, theirs can be side-stepped or rolled through.
- Bombers: 1 s fuse, radius 95, knockback 520. A knocked-out bomber's bomb goes off after 0.7 s for
  YOUR side: 30 + 4 per night in 110 px.
- Shields block 6 bullets (+1 every 2 nights) from the front.
- Score / XP / heat per raider KO 350 / 15 / +0.4 (goblin 800 / 30 / +1.0).
- **The neighbor's gun** (from night 3, not as MEGA BLUE): 100-380 px, 0.65 s aim, 3-bullet burst
  0.12 s apart, 9 deg spread, 5 damage + 1 per night after night 3 (x1.3 blood moon), 460 px/s,
  3 s cooldown.

### Defenses (`DEFENSE_STATS`, costs in the `.tres`)
| Defense | Town Hall | Build | To Lv 2 / Lv 3 | HP (+/level) | Lv 1 / 2 / 3 |
|---------|-----------|-------|----------------|--------------|--------------|
| Spore Turret | 1 | 50c + 12w | 90 + 20 / 170 + 35 | 160 (+80) | range 300 / 335 / 370; 5 / 6 / 7 damage x bursts of 4 / 5 / 6 every 1.15 / 0.95 / 0.8 s; Lv 3: a 24-damage spore shell (radius 60) every 3rd burst |
| Spike Barricade | 2 | 30 + 25 | 60 + 30 / 120 + 45 | 320 (+160) | spikes 4 / 6 / 8 every 0.7 / 0.65 / 0.6 s to enemies touching it; thorns 5 / 8 / 12 to the nearest enemy within 70 px when it is hit |
| Puffball Mortar | 3 | 150 + 35 | 210 + 45 / 320 + 60 | 180 (+90) | range 470 / 530 / 590 (dead zone 90); 28 / 36 / 46 damage, radius 72 / 82 / 94, reload 3.4 / 3.0 / 2.6 s; Lv 3 twin shells |
| Tesla Shroom | 4 | 260 + 40 | 330 + 50 / 480 + 70 | 200 (+100) | range 240 / 270 / 300; 20 / 26 / 34 damage, chains to 2 / 3 / 4 more within 150-170 px keeping 80 / 80 / 85% per jump; reload 1.9 / 1.6 / 1.3 s |
Ranges are ground distances (y counts 1 / 0.6). Night only. Damage goes through the Arcade stat
`defense_damage` (no perk uses it yet). Splash falls off from 100% at the centre to 50% at the edge.
Why (first guess, tuned against minions before the waves existed): the turret is the cheap
all-rounder, the mortar beats clumps, the Tesla beats swarms, the barricade buys time.
**Retune with real waves.**

### Fun (`[F1 FUN]`)
| Setting | Value | Why |
|---------|-------|-----|
| Supply drops | 1-2 a day (day 1: 1) at ~16% and ~55% of the day (+-6%), 150-360 px from you on open grass, 5 s fall | A surprise to run to, not a farm |
| Crate loot weights | coins 36, wood 22, power-up 20, ammo 14, gun 8 (a gun only if one is unlocked and not owned, else coins; no gun left = double coins) | Mostly small, sometimes a jackpot |
| Crate coins / wood | 18 + 6 per day / 6 + 2 per day | Grows with the run |
| Loot goblin | from day 2 (always on day 2), 60% of later days, at ~30% of the day (+-8%), stays 20 s | Something to chase every other day |
| Goblin | HP 70 + 10 per day; sneak 120, flee 205, dash 560 px/s for 0.2 s; runs within 280 px; dodges 35% of nearby shots (1.4 s cooldown) | Faster than walking (240) only when dashing: catchable with guns |
| Goblin coins | 3 + 0.5 per day per hit, jackpot 40 + 10 per day | Every hit feels good, the catch feels great |
| Target Range round | 20 s (+5 at Lv 2) after a 2.4 s countdown; first round of a day paid, then 3 practice rounds | A daily mini-game, not a coin farm |
| Range points | bullseye 10 (centre 25), blue cut-out 15 (head 30), gold star 50, friend -20 (breaks the streak); x1 / x2 / x3 every 4 good hits in a row | Accuracy and restraint |
| Range targets | max 4 up, a new one every 0.45-0.85 s, up for 1.8-3.4 s; weights bullseye 52, blue 26, friend 13, gold 9 | |
| Range coins | score x 0.15, max 90 | ~a good harvest for a great round |

### v0.7 quick math
- Day 1: 60 coins buy a pistol (40) + seeds; a first Mushroom Home (30c + 10w) pays 4 coins a dawn.
- Night 1: two waves of 2 and 3 grunts (28 HP): 2 pistol shots each.
- Town Hall Lv 2 (120c + 25w) is a day-2 or day-3 goal; Lv 5 (1000c + 160w) a late-game one.

## v0.8: a tougher neighbor, difficulty, villager jobs
Where: `data/game_config.gd` (the neighbor block for base stats, `[DUEL]` and `[JOBS]` sections
at the end). Every per-difficulty array is [EASY, NORMAL, HARD, BRUTAL]. The full list of DUEL
numbers is in `docs/swarm/v08-duel.md`.

### Neighbor base stats (NORMAL)
| Setting | v0.7 | v0.8 | Why |
|---------|------|------|-----|
| HP | 60 + 15/night | 80 + 20/night | The user asked for harder PvP; guns made him melt |
| Damage | 6 + 2/night | 7 + 2/night | |
| Speed / attack cooldown | 160 / 0.9 s | 172 / 0.8 s | Kiting with a gun was too safe |
| Aggro range | 200 | 260 | |
| Respawn | 9 s | 7 s | |
| KO coins | 12 | 15 | Harder fight, better pay |
| Gun from night | 3 | 2 (EASY 3) | |
| Minion aggro | 160 | 200 | His minions join the duel |

### Difficulty
| | EASY | NORMAL | HARD | BRUTAL |
|---|---|---|---|---|
| Enemy HP / damage | x0.8 / x0.75 | x1 / x1 | x1.25 / x1.2 | x1.5 / x1.4 |
| KO + boss coins | x0.8 | x1 | x1.25 | x1.5 |
| Dodge chance | 0 | 30% | 45% | 60% |
| Combo hits | 1 | 2 | 3 | 3 |
| Lunge cooldown | never | 4.5 s | 3.6 s | 2.8 s |
| Spore bomb from night | never | 2 | 2 | 1 |
| Wind-up time | x1.3 | x1 | x0.85 | x0.72 |
| Gun aim lead | 0 | 0.5 | 0.8 | 1.0 |
| Rage at 40% HP | no | yes | yes | yes |
EASY is roughly v0.7 (no tricks), a little softer.

### Villager jobs
| Setting | Value | Why |
|---------|-------|-----|
| Farm / chop time | 1.6 s / 1.4 s per action (hut workers 1.2 / 1.0) | Huts stay worth building |
| Walk to work | 108 px/s (hut workers 150) | |
| Work speed per Town Hall level | +15% | The village gets better at it as it grows |
| Help radius / bias | 420 px, x0.35 | Work near you feels 3x closer: they come help you |
| Newcomers | all get a job (`VILLAGER_NEWCOMER_FREE_SHARE` 0) | Free villagers are your choice in the DAY JOBS panel |
Seeds still cost you 1 coin each; harvests go to your flowers (you still sell them).

## Quick math
- Unguarded night 1 (v0.7: 50 s): 50 s / 0.9 s x 6 dmg ≈ **330 damage** from the neighbor alone
  if he never stops, plus the raiders. That kills the 300 HP Town Hall (an idle player lost it
  after ~30 s in a headless test; v0.6's 200 HP house fell after ~33 s to the neighbor alone),
  so you **must** defend at least part of the night. Intended. (v0.6: 75 s ≈ 500 damage.)
- Profit per harvest = harvest x price - seed cost.

## Change log of balance tweaks
| Date | Change | Reason |
|------|--------|--------|
| 2026-12-11 | Initial values | First playable |
| 2026-12-11 | v0.2: per-spot planting + watering; seed 2->1, harvest 6/plot -> 2/spot; Bigger Harvest +2 flat -> +25% chance (max 4) | +2 flat per spot would be +16 per plot per level, far too strong |
| 2026-12-11 | v0.3: weapons (sword 20, bow 12 ranged), chest loot, bed heals; Muscles now applies to every weapon | Give coins more to buy; ranged must not out-DPS melee |
| 2026-12-12 | v0.4: fields, wood, village, helpers, minions (values above) | First pass; watch the night difficulty with 3 minions |
| 2026-12-13 | v0.5: dodge, crits, combos, golden flowers, goals, stars, blood moon (values above) | Moment-to-moment feel and daily hooks |
| 2026-12-13 | v0.6: score, multiplier, XP + perks, power-ups, MEGA BLUE (values above). No v0.5 number changed | First pass; watch perk stacking (Glass Cannon + Mushroom Royalty) and boss difficulty on night 5 |
| 2026-12-13 | v0.8: neighbor HP/damage/speed/aggro/respawn up, gun from night 2, duel tricks; difficulty multipliers; villager day jobs (v0.8 section) | User asked for harder PvP and villagers who help with the work. First guesses: watch the 30% dodge with slow guns and the economy with every villager farming |
| 2026-12-13 | v0.7: faster loop (days 70 s, nights 50 s, growth/water halved, more coins, cheaper curves, XP 60 x 1.25), village levels, guns, raid waves, defenses, villagers + tax, supply drops, goblin, Target Range (v0.7 section) | User asked for faster progression and shorter days/nights. Defense and raider numbers are first guesses: balance pass with real waves + defenses + armed villagers next |
