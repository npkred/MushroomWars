# Balancing notes

All numbers: `data/game_config.gd` (general) and `data/upgrades/*.tres` (upgrades).
Write down **why** you change a number here, so you don't undo a fix later.

## Current values (v0.5.0, unchanged in v0.6) and reasons
| Setting | Value | Why |
|---------|-------|-----|
| Day / night length | 120 s / 75 s | Day long enough for 1 harvest + shopping; night short and intense |
| Growth | 10 s x 4 stages = 40 s, only while watered | ~2 harvests per day if you keep up with watering |
| Water lasts | 20 s of growth | ~2 waterings per plant: enough chores to matter, not enough to annoy |
| Seed cost / flowers per spot / price | 1 / 2 / 3 | Full plot (8 spots) = 16 flowers = 48 coins for 8 coins of seeds (+40). More work than v0.1 (plant + 2 waters + harvest per spot), so a bigger payout |
| House HP | 200, +25% repair at dawn | Night 1 neighbor deals ~6 dmg/0.9 s, so an undefended night hurts but doesn't kill |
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
| XP per level | 100 x 1.35^(level - 1): 100, 135, 182, 246, 332, 448 ... | Early level-ups come fast, later ones slow down |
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

## Quick math
- Unguarded night 1: 75 s / 0.9 s x 6 dmg ≈ **500 damage** if he never stops.
  That kills a 200 HP house, so you **must** defend at least part of the night. Intended.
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
