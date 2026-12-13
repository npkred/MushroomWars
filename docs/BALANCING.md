# Balancing notes

All numbers: `data/game_config.gd` (general) and `data/upgrades/*.tres` (upgrades).
Write down **why** you change a number here, so you don't undo a fix later.

## Current values (v0.5.0) and reasons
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
