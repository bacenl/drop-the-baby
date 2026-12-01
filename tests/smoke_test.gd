extends Node

## Headless smoke test: plays the main scene with scripted input while cycling
## every A/B variant, then quits. Run:
##     godot --headless res://tests/smoke_test.tscn
## A run is clean when it prints "SMOKE OK" and no "SCRIPT ERROR" lines.
## (Leak/"resources still in use" errors at exit are normal for quit().)

const MAIN_SCENE := preload("res://scenes/main.tscn")
const RUN_SECONDS := 20.0
const VARIANT_SWITCH_SECONDS := 1.5

var _elapsed := 0.0
var _since_switch := 0.0
var _switch_index := 0


func _ready() -> void:
	Experiments.persist = false
	add_child(MAIN_SCENE.instantiate())
	await get_tree().physics_frame
	Global.start_game()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_since_switch += delta
	_drive_input()
	if _since_switch >= VARIANT_SWITCH_SECONDS:
		_since_switch = 0.0
		_switch_next_variant()
	if Global.is_game_over():
		Global.start_game()
	if _elapsed >= RUN_SECONDS:
		print("SMOKE OK (score %d, %s)" % [Global.score, Experiments.describe()])
		get_tree().quit(0)


func _drive_input() -> void:
	# Alternate climbing and diving, and drop a baby roughly once a second.
	if fmod(_elapsed, 2.0) < 1.0:
		Input.action_press("accelerate")
	else:
		Input.action_release("accelerate")
	if fmod(_elapsed, 1.0) < 0.02:
		Input.action_press("drop")
	else:
		Input.action_release("drop")


func _switch_next_variant() -> void:
	var ids := Experiments.ids()
	if ids.is_empty():
		return
	Experiments.cycle(ids[_switch_index % ids.size()])
	_switch_index += 1
