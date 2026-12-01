extends Node

## Checks the "no forced loss" spawner against the real game. A bot plays
## the main scene using the same policy SpawnPlanner uses for its proofs
## (SpawnPlanner.decide). With baby_spawn=guaranteed every spawn came with a
## proof that this policy wins, so the bot must never lose a baby. A loss means
## the planner's model disagrees with the game's physics.
##
##     godot --headless res://tests/spawn_guarantee_test.tscn
##     godot --headless res://tests/spawn_guarantee_test.tscn -- --seconds=600
##     godot --headless res://tests/spawn_guarantee_test.tscn -- --ab=baby_spawn=classic
##
## Prints "GUARANTEE OK" and exits 0 when no baby was lost (the classic spawner
## is expected to fail; it is there for comparison).

const MAIN_SCENE := preload("res://scenes/main.tscn")
const DEFAULT_GAME_SECONDS := 180.0
## Game seconds simulated per real second (physics still steps at 1/60 s).
const SPEED_UP := 8

var _game_seconds := DEFAULT_GAME_SECONDS
var _elapsed := 0.0
var _losses := 0
var _wrong_drops := 0
var _deliveries := 0
var _restarts := 0
var _drop_cooldown := 0
var _factory: Node


func _ready() -> void:
	Experiments.persist = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seconds="):
			_game_seconds = float(argument.trim_prefix("--seconds="))
	Engine.physics_ticks_per_second = 60 * SPEED_UP
	Engine.max_physics_steps_per_frame = 4 * SPEED_UP
	Engine.time_scale = SPEED_UP
	var main := MAIN_SCENE.instantiate()
	add_child(main)
	_factory = main.get_node("BabyFactory")
	Global.baby_lost.connect(_on_baby_lost)
	Global.baby_ocean.connect(func() -> void: _wrong_drops += 1)
	Global.baby_land_lost.connect(func() -> void: _wrong_drops += 1)
	Global.baby_success.connect(func() -> void: _deliveries += 1)
	await get_tree().physics_frame
	Global.start_game()


func _physics_process(delta: float) -> void:
	if Global.is_game_over():
		_restarts += 1
		Global.start_game()
		return
	if not Global.is_playing():
		return
	_elapsed += delta
	if _elapsed >= _game_seconds:
		_finish()
		return
	var world: SpawnPlanner.World = _factory.snapshot()
	world.drop_cooldown = _drop_cooldown
	var action := SpawnPlanner.decide(world, _factory.plan_variant)
	_set_action("accelerate", action & SpawnPlanner.HOLD)
	_set_action("drop", action & SpawnPlanner.DROP)
	if action & SpawnPlanner.DROP:
		_drop_cooldown = SpawnPlanner.DROP_COOLDOWN_STEPS
	elif _drop_cooldown > 0:
		_drop_cooldown -= 1


func _on_baby_lost() -> void:
	_losses += 1
	var world: SpawnPlanner.World = _factory.snapshot()
	print(
		(
			"  loss at %.1f s: carrying %d, still falling %d"
			% [_elapsed, world.cargo.size(), world.baby_state.size()]
		)
	)


func _set_action(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _finish() -> void:
	set_physics_process(false)
	var summary := (
		(
			"%s: %.0f s, spawned %d (rejected candidates %d), delivered %d,"
			+ " lost %d (%d wrong drops), game overs %d"
		)
		% [
			Experiments.get_variant(&"baby_spawn"),
			_elapsed,
			_factory.spawned_count,
			_factory.rejected_count,
			_deliveries,
			_losses,
			_wrong_drops,
			_restarts,
		]
	)
	if _losses == 0:
		print("GUARANTEE OK  ", summary)
	else:
		print("GUARANTEE FAILED  ", summary)
	get_tree().quit(0 if _losses == 0 else 1)
