# 0007. Interiors are rooms in the same world, not separate scenes
Date: 2026-12-11    Status: accepted
## Context
The shop and both houses needed insides. Switching scenes (`change_scene_to_file`)
would unload the overworld: the night timer, the neighbor attacking your house and
growing plants would all stop or need to be simulated off-screen and saved/restored.
## Decision
Each room (`scenes/interiors/*.tscn`, script `Interior`) is instanced under
`Overworld/YSort`, far to the right of the 1920x1080 map (x 2400, 3800, 5200).
A `Door` interactable emits `Events.travel_requested`; `Main` fades to black and
calls `player.enter_area(room, spot)`, which teleports the player, sets the camera
limits to the room and uses the room's walk rect.
## Consequences
Everything outside keeps running for free, and saving needs no change (the player
always loads outside). The neighbor loses track of you when you go in (he is far
away). Rooms must never overlap the map or each other: keep them 1400 px apart.
Arrows/AI could in theory wander into a room, but they're stopped by range and walk areas.
