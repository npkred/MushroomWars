# 0011. Juice and feel: shaders, particles and synthesized sound, all in code
Date: 2026-12-13    Status: accepted

## Context
The game worked but felt flat: flat sky colour, no feedback on hits, no sound.
We have no artist assets for effects, no sound library, and the network only
allows package registries.

## Decision
- Everything atmospheric is procedural: shaders (`assets/shaders/`) for sky,
  ground, grass and vignette, one generated noise texture, small particle
  sprites from `tools/make_placeholder_art.py`, CPUParticles2D bursts via `Fx.burst()`.
- Sounds and music are synthesized by `tools/make_sounds.py` (numpy + scipy)
  into plain WAVs. Gameplay code never plays sounds directly; the `Audio`
  autoload listens to `Events`.
- Feedback lives in reusable bits: `Fx` (static, autoload-free so tests can use
  it), `BodyAnimator` (shadow + waddle), `ShakeCamera`, `NightLight`.
- Two conventions keep effects from fighting each other: flashes use
  `self_modulate`, states use `modulate`; `Fx.pop()` remembers the base scale.
- Fonts: two OFL fonts from npm (`@fontsource`), committed with their licences.

## Consequences
- No binary assets to license or download; rerun the tools to regenerate.
- Real art/sounds can replace any file by name later.
- Effects are cheap but not free: max 16 lights per canvas item (Compatibility),
  so lights stay few. Hit-stop changes `Engine.time_scale` briefly; tests turn it off.
