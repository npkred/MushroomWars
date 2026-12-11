# 0003. UpgradeCatalog lazy-loads with load(), not preload()
Date: 2026-12-11    Status: accepted
## Context
With `const ALL = [preload("...tres")]`, the real game printed
"Trying to assign value of type 'Resource' to a variable of type 'upgrade_data.gd'":
the resources were loaded while `upgrade_data.gd` was still compiling (the
autoload GameState pulls the catalog in during startup).
## Decision
`UpgradeCatalog.PATHS` holds strings; `all()` loads them on first use and caches them.
## Consequences
Works reliably. A typo in a path shows up as a `push_error` at runtime, not at
compile time; the smoke test checks every upgrade loads.
