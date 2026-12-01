extends Control

const TRACK_TOP := Vector2(23, 53)
const TRACK_BOTTOM := Vector2(23, 139)
const LOW_COLOR := Color("#84aee1")
const HIGH_COLOR := Color("#ffd58c")

@onready var speed_label: Label = $Speed

var height_fraction := 0.0


func set_reading(height: float, speed_ratio: float) -> void:
	speed_label.text = "%.1f×" % speed_ratio
	if not is_equal_approx(height, height_fraction):
		height_fraction = height
		queue_redraw()


func _draw() -> void:
	draw_line(TRACK_TOP, TRACK_BOTTOM, Color("#465a77"), 3.0, true)
	for i in 5:
		var level := float(i) / 4.0
		var tick := TRACK_BOTTOM.lerp(TRACK_TOP, level)
		draw_line(tick, tick + Vector2(8, 0), LOW_COLOR.lerp(HIGH_COLOR, level), 2.0, true)

	var marker := TRACK_BOTTOM.lerp(TRACK_TOP, height_fraction)
	draw_circle(marker, 6.5, Color("#112039"), true, -1.0, true)
	draw_circle(marker, 4.5, LOW_COLOR.lerp(HIGH_COLOR, height_fraction), true, -1.0, true)
