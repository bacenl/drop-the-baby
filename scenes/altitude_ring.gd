extends Node2D

## Dashed ring at the duck's lowest orbit: diving stops here.

const RADIUS: float = DuckMotion.MIN_RADIUS
const DASHES: int = 72
## Fraction of each dash step that is drawn.
const DASH_FILL: float = 0.55
const COLOR := Color(1.0, 0.953, 0.839, 0.28)
const WIDTH: float = 1.5
const POINTS_PER_DASH: int = 4


func _draw() -> void:
	var step := TAU / DASHES
	for dash in DASHES:
		var start := dash * step
		draw_arc(
			Global.CENTER,
			RADIUS,
			start,
			start + step * DASH_FILL,
			POINTS_PER_DASH,
			COLOR,
			WIDTH,
			true
		)
