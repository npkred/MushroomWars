# 0012. Progress: daily goals, night stars, golden flowers, blood moon
Date: 2026-12-13    Status: accepted

## Context
The core loop is solid but every day felt the same. We want short-term goals
("one more day"), reasons to fight well instead of just surviving, and spikes
that make some nights memorable.

## Decision
- New `Progress` autoload owns goals, combo, records and the night report.
  Gameplay only reports facts: `Events.progress_made(kind, amount)` and
  `Events.player_hit_landed(...)`. Goal templates are data
  (`data/goals/goal_catalog.gd`); numbers in `GameConfig`.
- Rewards are computed in `GameState` (derived stats): crit damage, golden
  coins, star coins, sweep bonus, blood-moon multipliers.
- Goals and records are saved (save v5). The current combo and the night tally
  are not (a mid-night save scores the night from the load on).
- Every 5th night is a blood moon: tougher enemies, double fight rewards.

## Consequences
- New goals need only a template and a `progress_made` emit.
- Randomness (crits, golden flowers, goal rolls) is pinned in tests with
  overrides and `Progress.paused`.
- Coins from goals and stars speed the economy up a little; watch
  BALANCING.md if upgrades start feeling too cheap.
