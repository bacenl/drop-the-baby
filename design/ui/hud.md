# In-game HUD ("sticker" style)

Target: `hud.svg` (preview `hud-preview.jpg`). Canvas is the 1152×648 game viewport, previewed
at 1920×1080. Render with `python -c "import cairosvg; cairosvg.svg2png(url='hud.svg',
write_to='hud.png', output_width=1920, output_height=1080)"` (needs the Boogaloo font installed).
This is the game's only HUD; the old text HUD (`classic`) was removed after playtesting.

**Direction.** Uses what the game already has: Boogaloo type, cream outlines in the duck and
baby sticker style (#FFF3D6), dark navy plates (#0E1430 at 72%) over the night sky. Zone colours
carry the information. Keep copy to a minimum.

**Layout**
- **Left: capacity bar.** Five 34×50 slots, radius 10, 7px gap. They fill from the bottom up
  in drop order, each in its baby's zone colour. The bottom slot drops next: navy border plus a
  white glow, with a `D` keycap beside it. Above the bar is a count pill (baby art, `n/5`) that
  turns yellow (#FFD24A) when full.
- **Top right.** Three hearts (lost ones dimmed, not hidden), the `DELIVERED` caption, and the
  score at 50px.
- **Bottom centre.** Key hints (`Space` hold to dive · `D` drop next baby). They fade out after
  the first delivery of each run.

- **Game over (`gameover.svg`):** a card at right centre with `GAME OVER`, the score at 64px,
  `Best n` (or yellow `New best!`), then `Space` play again and `Esc` main menu. It replaces
  the top-right score for that screen. It sits right of the duck's orbit (x 311–841 on the
  canvas), so the jailed duck is never covered.

**Deliberate deviations from the SVG.** Hearts use the game's `heart.png`, not the mockup's
vector hearts. The next-slot ring is a navy border plus white glow rather than a white ring;
the in-engine check showed a white ring vanishes on white (zone 6) babies.

**Review log** (`evidence/`)
1. Mockup v1: the `D` key sat beside slot 3, not the bottom slot. Moved it to the next-drop slot.
2. Engine v1: a white baby in the next slot made slot and ring merge. Switched to navy border +
   glow. The score also sat too far below its caption; tightened the spacing.
3. Game over v1 put the card bottom-centre, where it covered the jailed duck (the orbit spans
   almost the full height). Moved it right of the orbit. In engine the content was top-heavy;
   centred it. Space restart and Esc → menu (settings stays closed) checked through real input.
4. Settings: with 8 A/B rows the card overflowed 648px and hid Done. The A/B rows now scroll
   (capped at about 4 rows) with an explicit focus chain. Checked with real `ui_up`/`ui_down`
   input through every row and back.
