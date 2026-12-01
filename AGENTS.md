# Drop the Baby: agent guide

Godot 4.7, GDScript, PC with keyboard controls. An infinite runner: a duck orbits Earth, catches
falling babies and drops each one onto the continent (zone) matching its colour. **UX is the
priority.** Most work is polish, so judge changes by how they feel to play.

## Layout
- `singletons/`: autoloads. `Global` owns the game state machine, every cross-scene event (as
  signals) and zone colours (`Global.zone_color(zone)`). `Experiments` is the A/B registry.
  `baby_factory.gd` is *not* an autoload; it's a node in `main.tscn`.
- `objects/`: duck (player), baby, zone, effects.
- `scenes/`: `main.tscn` (game root), HUD and menu overlays, settings menu, `Audio` autoload.
- `resources/`: art, fonts, shaders, sounds. `tests/`: headless smoke test.
- Zones are numbered 1–6; 0 is the sea. Viewport is 1152×648, stretch mode `viewport`.

## A/B tests (required for design decisions)
If a UX or gameplay decision has more than one strong candidate, build **all** of them:
1. Register it in `Experiments.DEFINITIONS` (id, label, variants, default, description).
2. Branch on `Experiments.get_variant(&"id")` or `is_variant()`. Connect `Experiments.changed` so
   switching applies live, without a restart.
3. Settings (Esc) lists it automatically. To force a variant for a playtest:
   `godot -- --ab=<id>=<variant>`.

Don't delete a losing variant without asking the user.

## UI work
Follow the `game-ui-design` skill (`.claude/skills/game-ui-design/SKILL.md`, vendored from
LuBolin/game-development-skills @ 4ae7f29): SVG mockup → render and inspect → native Controls →
compare in-engine screenshots. Mockups and notes go in `design/ui/` (contains `.gdignore`).

## Spawning and the fairness guarantee
`SpawnPlanner` (objects/) only lets `BabyFactory` spawn a baby it can prove winnable, by
simulating a bot through the game's rules. That simulation must match the game frame for frame.
If you change duck movement (`DuckMotion`), baby fall or catch shapes, drop timing, zone wedges
or capacity, re-run `spawn_guarantee_test` (add `-- --seconds=1000` for a long run); a lost baby
there means the model and the game have drifted apart.

## Conventions
- Cross-scene communication goes through `Global` signals, not long node paths.
- Static types in new code. Follow gdlint's member order and naming (consts UPPER_CASE).
- UI that must work while paused needs `process_mode = Always` (`Global.pause_game()` pauses the
  tree).
- `feature/mobile-baby-stack` is a mobile rewrite. Port ideas from it (UI, settings), not the
  mobile parts (touch input, portrait layout, GL Compatibility renderer).
- Hand-written `.tscn` files are fine (`format=3`, `ext_resource` by path). Commit the `.gd.uid`
  of every new script; a headless import generates them.

## Before committing
```sh
pip install -r requirements-dev.txt && pre-commit install   # once per clone
gdformat . && gdlint .                                      # CI enforces both
godot --headless --import --quit                            # after adding files
godot --headless res://tests/smoke_test.tscn                # must print "SMOKE OK", no "SCRIPT ERROR"
godot --headless res://tests/spawn_guarantee_test.tscn      # must print "GUARANTEE OK" (see below)
```
Commits are atomic: one logical change each, with an imperative subject and a body that says why.
Keep formatting and refactors in separate commits from behaviour changes. Work on a feature branch.
