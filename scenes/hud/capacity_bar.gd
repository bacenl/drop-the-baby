class_name CapacityBar
extends Control

## Vertical cargo gauge: one slot per unit of the duck's capacity, filled
## bottom-up with each carried baby's zone colour. The bottom slot is the
## next drop; it gets a white ring and the drop key beside it.
## Design target: design/ui/hud.svg.

const SLOT_SIZE := Vector2(34, 50)
const SLOT_RADIUS := 10
const PLATE_COLOR := Color(0.055, 0.078, 0.188, 0.72)
const OUTLINE_COLOR := Color(1.0, 0.953, 0.839)
const EMPTY_OUTLINE_COLOR := Color(1.0, 0.953, 0.839, 0.45)
## Next-drop ring: dark border plus white glow, so it separates from every
## zone colour (including the white and yellow zones).
const NEXT_BORDER_COLOR := Color(0.055, 0.078, 0.188)
const NEXT_GLOW_COLOR := Color(1, 1, 1, 0.95)
const FULL_COLOR := Color(1.0, 0.824, 0.29)
const GLOSS_COLOR := Color(1, 1, 1, 0.28)
const FILL_FLASH_SECONDS := 0.25
const SLIDE_SECONDS := 0.12

var _slots: Array[Panel] = []  # index 0 = bottom slot (drops next)
var _gloss: Array[Panel] = []
var _count := 0
var _slide_tweens: Dictionary = {}  # slot -> Tween

@onready var _slot_column: VBoxContainer = %Slots
@onready var _count_pill: PanelContainer = %CountPill
@onready var _count_label: Label = %Count
@onready var _next_key: Control = %NextKey


func _ready() -> void:
	for i in Duck.BABY_CAPACITY:
		var slot := Panel.new()
		slot.custom_minimum_size = SLOT_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gloss := Panel.new()
		gloss.position = Vector2(5, 4)
		gloss.size = Vector2(7, 22)
		gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gloss.add_theme_stylebox_override("panel", _rounded(GLOSS_COLOR, 3))
		slot.add_child(gloss)
		_slot_column.add_child(slot)
		_slots.push_front(slot)
		_gloss.push_front(gloss)
	Global.cargo_changed.connect(set_cargo)
	set_cargo([])


func set_cargo(zones: Array[int]) -> void:
	var previous := _count
	_count = zones.size()
	for i in _slots.size():
		var filled := i < zones.size()
		_slots[i].add_theme_stylebox_override("panel", _slot_style(zones, i))
		_gloss[i].visible = filled
	_animate_change(previous)

	var full := _count >= _slots.size()
	_count_label.text = "%d/%d" % [_count, _slots.size()]
	_count_label.add_theme_color_override("font_color", FULL_COLOR if full else OUTLINE_COLOR)
	var pill := _count_pill.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	pill.border_color = FULL_COLOR if full else OUTLINE_COLOR
	_count_pill.add_theme_stylebox_override("panel", pill)
	_next_key.visible = _count > 0


func _slot_style(zones: Array[int], index: int) -> StyleBoxFlat:
	if index >= zones.size():
		var empty := _rounded(PLATE_COLOR, SLOT_RADIUS)
		_set_border(empty, 2, EMPTY_OUTLINE_COLOR)
		return empty
	var style := _rounded(Global.zone_color(zones[index]), SLOT_RADIUS)
	if index == 0:
		_set_border(style, 3, NEXT_BORDER_COLOR)
		style.shadow_color = NEXT_GLOW_COLOR
		style.shadow_size = 5
	else:
		_set_border(style, 3, OUTLINE_COLOR)
	return style


## A/B test capacity_bar_motion. flash: a pickup flashes its slot. slide: the
## stack moves one slot's height, down after a drop and in from above on a pickup.
func _animate_change(previous: int) -> void:
	if _count == previous:
		return
	if Experiments.is_variant(&"capacity_bar_motion", &"flash"):
		if _count > previous:
			_flash(_slots[_count - 1])
	elif _count < previous:
		for index in _count:
			_slide_in(index)
	else:
		_slide_in(_count - 1)


## Starts slot `index` one step above its place and lets it settle quickly.
func _slide_in(index: int) -> void:
	var slot := _slots[index]
	var step := SLOT_SIZE.y + _slot_column.get_theme_constant("separation")
	var rest := (_slots.size() - 1 - index) * step
	if _slide_tweens.has(slot):
		_slide_tweens[slot].kill()
	slot.position.y = rest - step
	var tween := create_tween()
	tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(slot, "position:y", rest, SLIDE_SECONDS)
	_slide_tweens[slot] = tween


func _flash(slot: Panel) -> void:
	slot.self_modulate = Color(1.6, 1.6, 1.6)
	create_tween().tween_property(slot, "self_modulate", Color.WHITE, FILL_FLASH_SECONDS)


static func _rounded(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	return style


static func _set_border(style: StyleBoxFlat, width: int, color: Color) -> void:
	style.set_border_width_all(width)
	style.border_color = color
