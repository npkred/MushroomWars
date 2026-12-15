# 0020: A deeper game (v0.12)

**Context.** The owner asked for a massive update that makes the game in-depth, after calling the perk cards
"AI slop" (v0.11 switched them off).

**Decision.** Depth comes from systems that feed each other, not from more random pickups:
materials (wild meadow, ranch, fishing, foraging) -> crafting and cooking -> gear, meals and gifts -> skills,
friendships and the story, all inside the 12-day run, with seasons and weather changing the plan every few days.
Progression is skills earned by doing, with a few real either/or choices, instead of random cards.

**How.** One shared bag (`GameState.extras["bag"]`, `ItemCatalog` fed by one items file per stream), the calendar
(`GameState.get_season()`), and one scene slot per stream. No save format bump. Everything on a timer or with
randomness is off in scripted runs unless its override is set, so older tests stay as they were.

**Consequences.** Many more things to balance by play. Three new keys (I, L, N) have no pad buttons yet.
Perk code stays in the project behind `GameConfig.PERK_CARDS`.
