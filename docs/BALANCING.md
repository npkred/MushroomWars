# Balancing notes

All numbers: `data/game_config.gd` (general) and `data/upgrades/*.tres` (upgrades).
Write down **why** you change a number here, so you don't undo a fix later.

## Current values (v0.1.0) and reasons
| Setting | Value | Why |
|---------|-------|-----|
| Day / night length | 120 s / 75 s | Day long enough for 1 harvest + shopping; night short and intense |
| Growth | 10 s x 4 stages = 40 s | ~2 harvests per day without upgrades |
| Seed cost / flower price / harvest | 2 / 3 / 6 | One harvest = +16 coins profit: one cheap upgrade per day early on |
| House HP | 200, +25% repair at dawn | Night 1 neighbor deals ~6 dmg/0.9 s, so an undefended night hurts but doesn't kill |
| Neighbor | 60 HP +15/night, 6 dmg +2/night | Forces upgrades by roughly night 4-5 |
| Raid reward | 25 coins | Worth the risk of leaving your house |
| Player | 100 HP, 10 dmg, 0.4 s cooldown | Night 1 neighbor needs 6 hits |

## Quick math
- Unguarded night 1: 75 s / 0.9 s x 6 dmg ≈ **500 damage** if he never stops.
  That kills a 200 HP house, so you **must** defend at least part of the night. Intended.
- Profit per harvest = harvest x price - seed cost.

## Change log of balance tweaks
| Date | Change | Reason |
|------|--------|--------|
| 2026-12-11 | Initial values | First playable |
