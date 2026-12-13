# A1 Characters (v0.6): notes for the lead

Every mushroom character now looks like a pre-rendered 3D model (ray-marched SDF,
soft shadows, AO, subsurface cap glow, bumpy cap with raised spots, fibrous stem,
rubbery limbs, ink outline) with an original rage-comic "troll" face that changes
with what the character is doing. Gameplay, collision shapes and character
scripts are unchanged.

## What was built
| Piece | Where |
|---|---|
| Renderer (numpy/scipy/PIL, deterministic) | `tools/render_characters.py` |
| Sprite sheets (2x art, shown at scale 0.5) | `assets/sprites/characters/hd/{player,neighbor,helper_red,helper_blue,shopkeeper}.png` |
| MEGA BLUE boss sheet for B3 (not wired) | `assets/sprites/characters/hd/boss_mega_blue.png` |
| Big menu renders (title / results screens, B2) | `assets/sprites/characters/hd/portrait_{player,neighbor,player_strike,neighbor_windup}.png` |
| `CharacterLook` component (polls the parent, picks frame + face) | `scripts/components/character_look.gd` |
| Wiring | `player.tscn`, `neighbor.tscn`, `helper.tscn`, `shop_interior.tscn` (Shopkeeper only) |
| Tuning numbers | `data/game_config.gd`, A1 section |
| Tests | `tests/sections/10_characters.gd` |
| Screenshot script | `tests/shots/a1_characters.gd` |

### Characters and faces
| Sheet | Cap | Face style |
|---|---|---|
| `player` | red #D8201F, cream spots | hero troll grin: smug squint, raised brow, wide crescent grin |
| `neighbor` | blue #2A5BE0, slightly bigger cap | extra-evil: hard slanted brows, narrow eyes, sharp-toothed grin |
| `helper_red` | orange-red (farmhands/woodcutters/guards) | goofy: big round eyes, buck teeth, gap |
| `helper_blue` | light blue (neighbor's minions) | minion: one-eye wink-squint, jagged grin |
| `shopkeeper` | purple + gold bow tie | smug salesman: moustache, gold tooth |
| `boss_mega_blue` | deep blue, 2.2x, pecs + shoulders | glowing red irises, huge fanged grin, vein |

Expressions per frame: `smug` (idle/walk), `smug_b` (idle eyebrow waggle), `rage`
(windup/strike: yelling mouth, anger vein), `pain` (hurt: squeezed eyes, gritted
teeth, sweat drop), `ko` (X / spiral eyes, tongue out), `roll` (squeezed grin).

## Frame layout
All sheets are ONE row of frames, left to right. Anchor = feet (bottom-centre).

**Regular sheets** (`player`, `neighbor`, `helper_red`, `helper_blue`, `shopkeeper`):
1760 x 144 px, 11 frames of **160 x 144**, anchor **(80, 140)** inside a frame.

| # | Name | Pose | Face |
|---|---|---|---|
| 0 | idle_a | standing | smug |
| 1 | idle_b | standing | smug_b (eyebrow waggle) |
| 2-5 | walk_0..3 | walk cycle (contact/pass/contact/pass, bob 0/1/0/1 px) | smug |
| 6 | windup | arm cocked back | rage |
| 7 | strike | punch forward | rage |
| 8 | hurt | flinch back | pain |
| 9 | ko | toppled, cap askew | ko |
| 10 | roll | curled ball (player dodge); visual centre row 68 | roll |

Shown in game at scale 0.5 (helpers 0.375 = 0.5 x 0.75), offset (-80, -140),
`centered = false`, so a character is about 80 x 72 world px (cap ~ 55 px wide), the
same footprint as before.

**Boss sheet** (`boss_mega_blue`): 3520 x 320 px, 10 frames of **352 x 320**,
anchor **(176, 314)**. At scale 0.5 it is 2.2x the neighbor.

| # | Name | Notes |
|---|---|---|
| 0-1 | idle_a, idle_b | idle_b = eyebrow waggle |
| 2-5 | walk_0..3 | heavy stomp |
| 6 | windup | both fists raised beside the head, rage |
| 7 | slam | leaning in, fists down (ground slam impact) |
| 8 | hurt | pain |
| 9 | ko | ko |
(no roll frame)

**Portraits** (menus): single images 480 x 432, feet at (240, 420); 3x the sheet
resolution (so 6x the in-game size at scale 1.0). `portrait_player`,
`portrait_neighbor` (idle smug), `portrait_player_strike` (rage punch),
`portrait_neighbor_windup` (rage). Transparent background.

## How CharacterLook works
A plain `Node` child of the character (next to `Sprite2D`, `HealthComponent`,
`BodyAnimator`). Every `_physics_process` (it runs after its parent's, same tick)
it reads the parent and picks a pose, priority:

`KO > force_pose() > HURT > ROLL > WINDUP > STRIKE > WALK > IDLE`

| Pose | Read from |
|---|---|
| KO | `is_knocked_out()` or `HealthComponent.is_dead()` |
| HURT | `HealthComponent.damaged` signal, for `CHARACTER_HURT_POSE_SEC` |
| ROLL | `is_rolling()` (player) |
| WINDUP | `_windup > 0` (neighbor, minions) |
| STRIKE | `_attack_cooldown` (player/neighbor) or `_cooldown` (helpers) jumping up = an attack just happened, for `CHARACTER_STRIKE_POSE_SEC`; or helper `ToolPivot.rotation` beyond 0.4 rad (chop / guard swing) |
| WALK | `velocity.length() > CHARACTER_MOVING_SPEED` and not `is_busy()`; the frame follows `BodyAnimator._t` so feet land with the bob |
| IDLE | idle_a, with idle_b for the last `CHARACTER_IDLE_WAGGLE_SEC` of every `CHARACTER_IDLE_CYCLE_SEC` |

Which sheet: export `character` (`&"player"` etc.), or empty = automatic from the
parent's class (`Player`, `Neighbor`, `Helper` + its `team`). Helpers are one
scene for both teams, so their CharacterLook has `character` empty.

It owns on the Sprite2D: `texture` (an `AtlasTexture` per frame, cached and shared),
`offset` (= -anchor), `scale` (0.5 x `display_scale`), `centered = false`,
`hframes/vframes = 1`, and the `base_scale` meta for `Fx.pop()`. It never touches
`position`, `rotation`, `skew`, `flip_h`, `modulate` or `self_modulate`, so
BodyAnimator bob/tilt, facing flip, wind-up glow tween, hit flash (`self_modulate`)
and KO hiding keep working.

**Dodge roll:** `player.gd` shifts the sprite for 1x art while rolling
(`offset.y += 32`, `position.y = -32`). CharacterLook adds another 40 px to
`offset.y` while `is_rolling()` so the spin pivots on the roll frame's centre
(row 68), removes it afterwards, and patches `Fx.afterimage` ghosts made in the
first roll tick (shift + roll frame).

**HealthComponent order:** CharacterLook connects to `damaged`/`died` in its
`_ready()`, which runs before the parent's `_ready()`, so the KO frame is already on
the sprite when the character's own `died` handler emits
`Events.enemy_knocked_out` (a KO launch effect that copies the sprite gets the KO
face).

**Foreign textures:** if someone sets the sprite texture (e.g. `Helper._ready()`
still assigns the old 1x `TEXTURES[team]`), CharacterLook takes it back next tick
(it also re-runs setup on the parent's `ready`). If the texture is a frame/sheet
from `assets/sprites/characters/hd/`, it switches to that character instead.

### API (for B3 and anyone else)
```gdscript
var look := character.get_node("CharacterLook") as CharacterLook
look.set_character(CharacterLook.BOSS)        # MEGA BLUE sheet, offset/anchor handled
look.force_pose(CharacterLook.Pose.WINDUP, 0.8) # hold a pose for scripted moments (KO still wins)
look.get_pose(); look.get_expression()        # &"smug", &"smug_b", &"rage", &"pain", &"ko", &"roll"
look.get_frame_index(); look.get_frame_texture(i); look.get_frame_count()
look.get_anchor(); look.get_frame_size()      # sheet pixels (2x)
CharacterLook.load_frames(&"neighbor")        # Array of AtlasTextures (static, cached)
```
For a KO launch/ragdoll copy: duplicate `sprite.texture`, `offset`, `scale`,
`flip_h` (it is a normal AtlasTexture; don't set hframes). The KO frame is index 9.
For MEGA BLUE: `set_character(CharacterLook.BOSS)` and the STRIKE pose shows the
slam frame; WINDUP shows the fists-up frame while `_windup > 0` (or use
`force_pose`). The boss sheet already contains the 2.2x size, so don't scale the
sprite (scale the collision/hitboxes instead).

## Numbers (`data/game_config.gd`, A1 section)
| Const | Value | Meaning |
|---|---|---|
| `CHARACTER_STRIKE_POSE_SEC` | 0.24 | strike frame after an attack starts |
| `CHARACTER_HURT_POSE_SEC` | 0.32 | pain face after damage |
| `CHARACTER_IDLE_CYCLE_SEC` | 2.6 | idle loop length |
| `CHARACTER_IDLE_WAGGLE_SEC` | 0.5 | eyebrow waggle at the end of each idle loop |
| `CHARACTER_MOVING_SPEED` | 12.0 | px/s above which walk frames play |

No new signals, no new stats, no save format change.

## Scene edits (only sprite-related nodes)
- `player.tscn`: Sprite2D texture = frame 0 AtlasTexture of `hd/player.png`,
  scale 0.5, offset (-80, -140); new `CharacterLook` node (`character = &"player"`);
  **WeaponPivot (0,-30) -> (0,-17)** so weapons sit at hand height, not over the face.
- `neighbor.tscn`: same with `hd/neighbor.png`, `character = &"neighbor"`.
- `helper.tscn`: `hd/helper_red.png` placeholder frame, scale 0.375; `CharacterLook`
  with `display_scale = 0.75`, character automatic by team;
  **ToolPivot (4,-22) -> (4,-12)** (hand height).
- `shop_interior.tscn` (an A3-owned file; I touched only the Shopkeeper): ext_resource
  `6_r` -> `hd/shopkeeper.png`, new ext_resource `9_look` (character_look.gd),
  sub_resource `AtlasTexture_shopkeeper`, `load_steps` 12 -> 14,
  `Shopkeeper/Sprite2D` position (0,-24), scale 0.5, offset (-80,-140), new child
  `Shopkeeper/CharacterLook` (`character = &"shopkeeper"`).

## Merge notes for the lead
1. **shop_interior.tscn conflicts with A3** (they own `scenes/interiors/**`).
   Keep A3's version and re-apply the Shopkeeper bits above. The sprite is raised
   24 px so the grin shows above the old counter; if A3's new counter is lower or
   higher, adjust `Shopkeeper/Sprite2D.position.y` (head should clear the counter top).
2. **B3 owns `neighbor.gd` / `helper.gd`.** CharacterLook polls these members by
   name: `_windup`, `_attack_cooldown`, `_cooldown`, `velocity`, `is_busy()`,
   `is_knocked_out()`, `ToolPivot` rotation, plus `BodyAnimator._t` and
   `player.is_rolling()`. If B3 renames them, the pose falls back to idle/walk
   (no errors), so please keep the names or update `character_look.gd`.
   `Helper.TEXTURES` / the texture assignment in `Helper._ready()` is now
   harmless but dead; B3 may remove it.
3. If B3 swaps the neighbor's sprite texture to `hd/boss_mega_blue.png` directly
   instead of calling `set_character()`, CharacterLook detects it and switches
   sheets itself (anchor/offset adjusted).
4. The old 1x PNGs in `assets/sprites/characters/` are still used by the HUD
   icons and the title screen. Not touched. B2 may use the `portrait_*.png` renders.
5. ARCHITECTURE: add `CharacterLook` (`scripts/components/character_look.gd`) to the
   components list: "picks sprite-sheet frame + troll face by polling the parent".
   CLAUDE.md gotchas worth adding:
   - Character art is `assets/sprites/characters/hd/*.png` from
     `tools/render_characters.py` (~1 min on 4 cores, deterministic); 160x144
     frames at 2x, anchor (80,140), shown at 0.5. Don't set `hframes` on character
     sprites: CharacterLook owns texture/offset/scale.
   - Weapon/tool pivots were lowered to hand height for the new faces.
6. Rerunning the renderer overwrites only files in `assets/sprites/characters/hd/`.

## Tests and checks
- `tests/sections/10_characters.gd`: sheet sizes and frame counts (all 6 sheets);
  wiring/scale/offset of player, neighbor, shopkeeper, both helper teams; idle =
  smug; walking cycles through >= 3 walk frames; attack -> strike frame + rage;
  hurt -> pain + hit flash still on `self_modulate`, pain wears off; `Fx.pop`
  restores scale 0.5; dodge -> roll frame, pivot on the frame centre, afterimages
  aligned, offset restored afterwards; neighbor wind-up -> rage + modulate glow;
  KO face already set inside the `Events.enemy_knocked_out` handler; red helper /
  blue minion sheets, helper scale 0.375, helper flinch; `force_pose`;
  `set_character(BOSS)` -> 10 frames and the boss anchor.
- `tools/run_checks.sh`: passes.
- Screenshots: `xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --rendering-driver opengl3 --path . -s res://tests/shots/a1_characters.gd -- <outdir>`
  (13 shots: day/night game view, close-ups, every frame of every sheet, boss
  sheet next to the neighbor, wind-up glow, hurt, dodge roll, walk, sword
  strike, shopkeeper).

## Renderer notes
- `python3 tools/render_characters.py [--only player ...] [--preview DIR] [--jobs N]`;
  `--frames idle_a walk_0` renders just those frames for a quick look (with
  `--preview`; no sheets are written).
- Needs numpy, scipy, pillow. 3x supersampling (boss 2x). BLAS threads are pinned
  to 1 per worker. Byte-identical output on rerun.
- Light rig = the shared v0.6 sun from the brief (key upper-left warm, cool sky
  fill, rim back-right). Face is painted with PIL in face space and wrapped on the
  head (follows its curvature and light, slightly flatter so it reads at 1x).
- Character recipes live in the `CHARACTERS` dict (cap/stem colours, face style,
  cap scale, extras like the bow tie); expressions in `paint_face(style, expr)`.
