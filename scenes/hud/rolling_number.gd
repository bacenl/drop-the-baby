class_name RollingNumber
extends Control

## A right-aligned number that rolls like an odometer: on a change the old value
## slides up and out while the new one comes up from below, clipped to this
## control so nothing leaves its box.

const ROLL_SECONDS := 0.18

@export var font_size: int = 50
@export var font_color: Color = Color(1.0, 0.953, 0.839)

var _value: int = 0
var _current: Label
var _incoming: Label
var _tween: Tween


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_current = _make_label()
	_incoming = _make_label()
	custom_minimum_size.y = _current.get_minimum_size().y
	_settle()


func set_value(value: int, animate: bool = true) -> void:
	if _tween and _tween.is_running():
		_tween.kill()
		_settle()
	if value == _value or not animate or not is_visible_in_tree():
		_value = value
		_settle()
		return
	_value = value
	_incoming.text = str(value)
	_incoming.position.y = size.y
	_incoming.show()
	_tween = create_tween().set_parallel()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_current, "position:y", -size.y, ROLL_SECONDS)
	_tween.tween_property(_incoming, "position:y", 0.0, ROLL_SECONDS)
	_tween.chain().tween_callback(_settle)


## Shows the current value at rest.
func _settle() -> void:
	_current.text = str(_value)
	_current.position.y = 0.0
	_incoming.hide()


func _make_label() -> Label:
	var label := Label.new()
	label.text = "0"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return label
