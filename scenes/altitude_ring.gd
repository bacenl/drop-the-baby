extends Node2D

## Dashed rings at the duck's lowest and highest orbit: the limits of a dive
## and of a climb. Shown only during a run; the dashes drift slowly, the two
## rings in opposite directions.

const RADII: Array[float] = [DuckMotion.MIN_RADIUS, DuckMotion.MAX_RADIUS]
## Dashes on the inner ring; the outer ring gets more, so dashes stay the same length.
const DASHES: int = 72
## Fraction of each dash step that is drawn.
const DASH_FILL: float = 0.55
const COLOR := Color(1.0, 0.953, 0.839, 0.1)
const WIDTH: float = 1.0
const POINTS_PER_DASH: int = 4
## How fast the dashes travel along their ring (px/s).
const DRIFT_SPEED: float = 6.0
const FADE_SECONDS: float = 0.6

var _travelled: float = 0.0
var _fade: Tween


func _ready() -> void:
	modulate.a = 0.0
	Global.game_started.connect(_fade_to.bind(1.0))
	Global.game_ended.connect(_fade_to.bind(0.0).unbind(1))
	Global.return_to_main_menu.connect(_fade_to.bind(0.0))


func _process(delta: float) -> void:
	if modulate.a <= 0.0:
		return
	_travelled += DRIFT_SPEED * delta
	queue_redraw()


func _draw() -> void:
	for index in RADII.size():
		var radius := RADII[index]
		var dashes := roundi(DASHES * radius / RADII[0])
		var step := TAU / dashes
		var direction := 1.0 if index % 2 == 0 else -1.0
		var drift := direction * _travelled / radius
		for dash in dashes:
			var start := dash * step + drift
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


func _fade_to(alpha: float) -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", alpha, FADE_SECONDS)
