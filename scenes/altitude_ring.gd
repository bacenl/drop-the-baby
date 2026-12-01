extends Node2D

## Dashed rings at the duck's lowest and highest orbit: the limits of a dive
## and of a climb.

const RADII: Array[float] = [DuckMotion.MIN_RADIUS, DuckMotion.MAX_RADIUS]
## Dashes on the inner ring; the outer ring gets more, so dashes stay the same length.
const DASHES: int = 72
## Fraction of each dash step that is drawn.
const DASH_FILL: float = 0.55
const COLOR := Color(1.0, 0.953, 0.839, 0.1)
const WIDTH: float = 1.0
const POINTS_PER_DASH: int = 4


func _draw() -> void:
	for radius in RADII:
		var dashes := roundi(DASHES * radius / RADII[0])
		var step := TAU / dashes
		for dash in dashes:
			var start := dash * step
			draw_arc(
				Global.CENTER,
				radius,
				start,
				start + step * DASH_FILL,
				POINTS_PER_DASH,
				COLOR,
				WIDTH,
				true
			)
