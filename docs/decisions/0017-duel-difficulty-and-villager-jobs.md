# 0017. A dueling neighbor, a global difficulty, villagers with day jobs
Date: 2026-12-13    Status: accepted
## Context
The owner asked for harder PvP (the night fights against the blue neighbor) and for
villagers who help with the work. In v0.7 guns made the neighbor easy to kite and melt,
and villagers only wandered, chatted and paid tax.
## Decision
- **Tricks, not just numbers.** The neighbor gets telegraphed moves (dodge roll, combos,
  lunge, strafe, spore bomb, gun lead, rage) in a child node `NeighborDuel`, the same way
  MEGA BLUE's `BossBrain` drives him on blood-moon nights. Every move has a tell, and he
  never dodges during his own wind-ups, so a skilled player always has an opening. His base
  stats go up too (HP, damage, speed, aggro, respawn).
- **Difficulty is a global setting**, EASY / NORMAL / HARD / BRUTAL, in `user://settings.cfg`
  next to the volumes. It is not part of the save (no format change, works for any run, can
  be changed from the pause menu). It reaches enemies only through GameState's derived stats.
  Harder pays more coins. EASY turns the tricks off (about v0.7). Scripted runs always play
  NORMAL so a player's setting can't change test results.
- **Villagers get day jobs** (farm / wood / free) chosen in the Town Hall menu, saved as
  numbers in `game_state.villager_jobs` (format v8). They reuse the hut workers' rules
  (`CropSpot.work_as_helper()`, `claimed_by`), are slower than hut workers so huts keep their
  value, and prefer work near the player so they visibly help. Newcomers get a job by
  default; freeing villagers is the player's choice.
## Consequences
- The neighbor fight is harder and more readable; balance needs a pass from real play
  (dodge chance vs slow guns, lunge and bomb damage).
- Tests pin the dodge chance (0 while `Arcade.paused`) and switch villager jobs off unless a
  section turns them on, like the wave and fun directors.
- Villagers' farming spends your coins on seeds and fills your flowers; with every villager
  farming, coins come faster: watch the economy in the balance pass.
