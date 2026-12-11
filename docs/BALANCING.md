# Balancing notes

All numbers: `data/game_config.gd` (general) and `data/upgrades/*.tres` (upgrades).
Write down **why** you change a number here, so you don't undo a fix later.

## Current values (v0.3.0) and reasons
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
| Nap (bed) | full heal, once per day + once per night | Reason to go home between fights, costs walking time |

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
