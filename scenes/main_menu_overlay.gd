extends Control

## Title screen over the idle planet: logo, how-to-play card, start prompt and
## best score. Design target: design/ui/menu.svg.

const FADE_IN_SECONDS := 0.7
## Short, so the menu is gone before the HUD's own key hints are read.
const FADE_OUT_SECONDS := 0.3
const PULSE_SECONDS := 0.9
const PULSE_LOW_ALPHA := 0.65

var _fade: Tween
var _pulse: Tween

@onready var _start_prompt: Control = %StartPrompt
@onready var _best_label: Label = %Best


func _ready() -> void:
	Global.game_started.connect(_on_game_started)
	Global.return_to_main_menu.connect(_show)
	Global.high_score_changed.connect(_update_best)
	_update_best(Global.high_score)
	_show()


func _input(event: InputEvent) -> void:
	if Global.in_main_menu and event.is_action_pressed("accelerate"):
		Global.start_game()


func _show() -> void:
	show()
	_fade_to(1.0, FADE_IN_SECONDS)
	# The start prompt breathes so the eye finds the one thing to press.
	if _pulse:
		_pulse.kill()
	_pulse = create_tween().set_loops()
	_pulse.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse.tween_property(_start_prompt, "modulate:a", PULSE_LOW_ALPHA, PULSE_SECONDS)
	_pulse.tween_property(_start_prompt, "modulate:a", 1.0, PULSE_SECONDS)


func _on_game_started() -> void:
	if not visible:
		return
	if _pulse:
		_pulse.kill()
	_fade_to(0.0, FADE_OUT_SECONDS).tween_callback(hide)


func _fade_to(alpha: float, seconds: float) -> Tween:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", alpha, seconds)
	return _fade


func _update_best(best: int) -> void:
	_best_label.visible = best > 0
	_best_label.text = "Best %d" % best
