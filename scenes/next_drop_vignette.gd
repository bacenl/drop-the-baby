extends ColorRect

## Tints the screen edges with the colour of the baby that the next drop will
## release, so the player can read it without looking at the HUD.
##
## A/B tests: next_drop_vignette (shape) and next_drop_vignette_motion.

const FADE_SECONDS := 0.25
const COLOR_SECONDS := 0.2
const PULSE_AMOUNT := 0.45
const SHAPES := {&"edge": 0, &"radial": 1}

var _target_zone := -1
var _fade_tween: Tween
var _color_tween: Tween

@onready var _material := material as ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.set_shader_parameter("strength", 0.0)
	Global.update_next_duck.connect(_on_update_next_duck)
	Global.game_ended.connect(_on_run_stopped.unbind(1))
	Global.return_to_main_menu.connect(_on_run_stopped)
	Experiments.changed.connect(_on_experiment_changed.unbind(2))
	_apply_variants()


func _on_update_next_duck(target: int) -> void:
	var was_hidden := _target_zone == -1
	_target_zone = target
	if target == -1:
		_fade_to(0.0)
		return
	_set_tint(Global.zone_color(target), not was_hidden)
	_fade_to(1.0 if _enabled() else 0.0)


func _on_run_stopped() -> void:
	_target_zone = -1
	_fade_to(0.0)


func _on_experiment_changed() -> void:
	_apply_variants()
	_fade_to(1.0 if _enabled() and _target_zone != -1 else 0.0)


func _apply_variants() -> void:
	var shape := Experiments.get_variant(&"next_drop_vignette")
	if SHAPES.has(shape):
		_material.set_shader_parameter("shape", SHAPES[shape])
	var pulsing := Experiments.is_variant(&"next_drop_vignette_motion", &"pulse")
	_material.set_shader_parameter("pulse_amount", PULSE_AMOUNT if pulsing else 0.0)


func _enabled() -> bool:
	return not Experiments.is_variant(&"next_drop_vignette", &"off")


func _set_tint(color: Color, animate: bool) -> void:
	if _color_tween:
		_color_tween.kill()
	if not animate:
		_material.set_shader_parameter("tint", color)
		return
	_color_tween = create_tween()
	_color_tween.tween_property(_material, "shader_parameter/tint", color, COLOR_SECONDS)


func _fade_to(strength: float) -> void:
	if _fade_tween:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_material, "shader_parameter/strength", strength, FADE_SECONDS)
