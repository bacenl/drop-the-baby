# Main menu

Target: `menu.svg` (preview `menu-preview.jpg`), same canvas and render command as `hud.md`.
Before and after captures are in `evidence/` (`menu-before.jpg`, `menu-engine.jpg`).

**Direction.** Same language as the in-game HUD: Boogaloo, cream keycaps, navy plates. The
planet stays centred and unobstructed, since it is the game.

**Layout**
- **Left:** the logo, about 300 px wide, vertically centred.
- **Right:** a "HOW TO PLAY" card with the two keys as keycaps and one line for the goal.
- **Bottom centre:** the start prompt (`Space` to start) in an outlined pill that slowly pulses,
  with `Best n` under it once there is a high score.
- **Bottom right:** the credit, small and muted. The settings gear keeps its corner.

**Changes from the old menu**
- The camera no longer shifts down 80 px for the menu. That made room for the logo above the
  planet; with the logo on the left it is not needed, so starting a run no longer pans.
- The menu fades out in 0.3 s (was 1 s), so it is gone before the HUD's key hints appear.
- The altitude rings are hidden on the menu and fade in when a run starts.

**Review log**
1. Old menu: the logo was small and sat on the outer ring, instructions were a right-aligned
   text block with `<Space>` notation, and the start line had no emphasis.
2. Engine vs mockup: matches. The mockup background was a gameplay frame, so it shows the duck
   low and the rings; the real menu has the duck idling above the planet and no rings.
