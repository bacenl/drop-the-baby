extends Node2D

## The coloured glow that marks each continent's drop zone: a circular sector
## over the zone's wedge, brightest at the planet and fading out radially at
## the duck's lowest orbit. Child of Earth, so it turns with the planet.

const INNER_RADIUS: float = 40.0  # Hidden under the planet sprite.
const OUTER_RADIUS: float = DuckMotion.MIN_RADIUS
const INNER_ALPHA: float = 0.5
const SEGMENTS: int = 16


func _ready() -> void:
	# Zones name themselves in their own _ready, which runs after this one.
	queue_redraw.call_deferred()


func _draw() -> void:
	var arcs := ZoneArcs.measure(get_tree())
	for index in arcs.size():
		var arc := arcs[index]
		var tint := Global.zone_color(index + 1)
		# Full-brightness hue, so the dark zones glow as strongly as the rest.
		tint = tint / maxf(maxf(tint.r, tint.g), maxf(tint.b, 0.001))
		var inner := Color(tint, INNER_ALPHA)
		var outer := Color(tint, 0.0)
		var colors := PackedColorArray([inner, outer, outer, inner])
		for segment in SEGMENTS:
			var from := Vector2.from_angle(arc.x + arc.y * (2.0 * segment / SEGMENTS - 1.0))
			var to := Vector2.from_angle(arc.x + arc.y * (2.0 * (segment + 1) / SEGMENTS - 1.0))
			var points := PackedVector2Array(
				[from * INNER_RADIUS, from * OUTER_RADIUS, to * OUTER_RADIUS, to * INNER_RADIUS]
			)
			draw_polygon(points, colors)
