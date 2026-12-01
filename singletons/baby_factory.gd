extends Node2D

# Difficulty settings
const FIRST_SPAWN_DELAY: float = 0.5  # Time before first baby spawns
const BASE_SPAWN_INTERVAL: float = 2.5  # Starting spawn interval (seconds)
const MIN_SPAWN_INTERVAL: float = 1.2  # Fastest spawn rate (remains playable)
const DIFFICULTY_SCALE_SCORE: int = 5  # Score at which difficulty is ~halfway to max
## "guaranteed" spawning (A/B test baby_spawn). While a spawn is due, one
## SpawnPlanner run is made every SEEK_EVERY_FRAMES physics frames, to keep the
## cost per frame small. A candidate must pass SEEK_RUNS in order; the last,
## exact run is made on the frame the baby spawns.
const SEEK_EVERY_FRAMES: int = 2
const SEEK_RUNS: Array[SpawnPlanner.Run] = [
	SpawnPlanner.Run.EXACT,
	SpawnPlanner.Run.PROBE_HOLD,
	SpawnPlanner.Run.PROBE_RELEASE,
	SpawnPlanner.Run.EXACT,
]
## Candidates tried before re-checking which falling babies are beyond saving.
const MAX_CANDIDATES: int = 8
const ZONE_COUNT: int = 6
## Polygon points closer to Earth's centre than this are the wedge's apex, not its rim.
const ZONE_RIM_MIN_RADIUS: float = 20.0

var baby_resource = preload("res://objects/baby.tscn")

# Spawn radius - calculated to be outside screen
var spawn_radius: float = 500  # Will be recalculated in _ready
var timer: float = 0
var current_spawn_interval: float = BASE_SPAWN_INTERVAL
## Catch order (SpawnPlanner variant) that proved the latest spawn winnable.
var plan_variant: int = 0
## Counters for tests and tuning.
var spawned_count: int = 0
var rejected_count: int = 0
var _seek_frame: int = 0
## -1 while working out `_doomed`, else the index into SEEK_RUNS.
var _seek_stage: int = -1
var _baseline_variant: int = 0
var _candidates_tried: int = 0
var _candidate_angle: float = 0.0
var _candidate_zone: int = 1
var _candidate_variant: int = 0
## Babies no catch order can still save (the player's doing); not held against new spawns.
var _doomed: Array[int] = []
var _zone_arcs: Array[Vector2] = []

@onready var _earth: Node2D = $"../Earth"


func _ready() -> void:
	_calculate_spawn_radius()
	Global.game_started.connect(_on_game_started)
	Global.game_ended.connect(_on_game_ended)
	Global.score_changed.connect(_on_score_changed)
	Global.return_to_main_menu.connect(_clear_all_babies)


func _calculate_spawn_radius() -> void:
	# Get viewport size and calculate diagonal to ensure spawns are always off-screen
	var viewport_size = get_viewport().get_visible_rect().size
	# Use half the diagonal length plus a margin to ensure babies spawn outside the visible area
	var half_diagonal = viewport_size.length() / 2.0
	spawn_radius = half_diagonal + 50  # Add margin to ensure fully off-screen


func _physics_process(delta: float) -> void:
	if not Global.is_playing():
		return
	timer += delta
	if timer < current_spawn_interval:
		return
	if Experiments.is_variant(&"baby_spawn", &"guaranteed"):
		_seek_guaranteed_spawn()
	else:
		# Classic: anywhere except within 45 degrees of the duck.
		_spawn_baby(_get_safe_spawn_angle(), 0)


## Spawns a baby at `spawn_angle`; `zone` 0 lets the baby pick a random zone.
func _spawn_baby(spawn_angle: float, zone: int) -> void:
	var instance: Baby = baby_resource.instantiate()
	instance.assigned_zone = zone
	instance.global_position = Vector2.from_angle(spawn_angle) * spawn_radius
	add_child(instance)
	timer = 0
	spawned_count += 1


## Called every physics frame once a spawn is due. Random candidates are
## checked with SpawnPlanner, and the first one proved winnable from the state
## at that moment is spawned; until then the spawn simply waits.
func _seek_guaranteed_spawn() -> void:
	_seek_frame += 1
	if _seek_frame % SEEK_EVERY_FRAMES != 0:
		return
	var babies: Array[Baby] = []
	var world := snapshot(babies, true)
	if _seek_stage < 0:
		_update_doomed(world, babies)
		return
	for i in babies.size():
		if babies[i].get_instance_id() in _doomed:
			world.baby_state[i] = SpawnPlanner.IGNORED
	var fall_speed := spawn_radius * Baby.DEFAULT_FALL_SPEED
	world.add_baby(_candidate_angle, spawn_radius, fall_speed, _candidate_zone)
	if not SpawnPlanner.wins(world, _candidate_variant, SEEK_RUNS[_seek_stage]):
		rejected_count += 1
		_candidates_tried += 1
		if _candidates_tried >= MAX_CANDIDATES:
			_restart_seek()
		else:
			_next_candidate()
		return
	_seek_stage += 1
	if _seek_stage == SEEK_RUNS.size():
		plan_variant = _candidate_variant
		_spawn_baby(_candidate_angle, _candidate_zone)
		_restart_seek()


## Works out, one catch order per call, which falling babies are lost under
## every catch order even with no new spawn.
func _update_doomed(world: SpawnPlanner.World, babies: Array[Baby]) -> void:
	var lost := SpawnPlanner.simulate(world, _baseline_variant, 0, false, false).lost
	var ids: Array[int] = []
	for index in lost:
		ids.append(babies[index].get_instance_id())
	if _baseline_variant == 0:
		_doomed = ids
	else:
		_doomed = _doomed.filter(func(id: int) -> bool: return id in ids)
	_baseline_variant += 1
	if _baseline_variant == SpawnPlanner.VARIANTS:
		_next_candidate()


func _next_candidate() -> void:
	_seek_stage = 0
	_candidate_angle = randf_range(0.0, TAU)
	_candidate_zone = randi_range(1, ZONE_COUNT)
	_candidate_variant = _candidates_tried % SpawnPlanner.VARIANTS


func _restart_seek() -> void:
	_seek_stage = -1
	_baseline_variant = 0
	_candidates_tried = 0


## The game as SpawnPlanner sees it. `babies_out`, if given, receives the Baby
## nodes in the same order as the world's baby arrays. `end_of_frame`: called
## from this node's own physics step, when the duck has already moved this frame
## but the babies (its children) have not; they are advanced so that the
## snapshot is the state the next frame starts from.
func snapshot(babies_out: Array[Baby] = [], end_of_frame: bool = false) -> SpawnPlanner.World:
	var world := SpawnPlanner.World.new()
	var duck: Duck = get_tree().get_first_node_in_group("duck_player")
	world.duck.copy_from(duck.motion)
	world.eased = Experiments.is_variant(&"duck_vertical_motion", &"eased")
	for carried in duck.baby_array:
		if is_instance_valid(carried):
			world.cargo.append(carried.target_zone)
	world.earth_rotation = _earth.rotation
	world.earth_spin = _earth.ROTATION_SPEED
	world.arcs = _get_zone_arcs()
	world.view_half = get_viewport().get_visible_rect().size * 0.5
	for node in get_tree().get_nodes_in_group("babies"):
		var baby := node as Baby
		if baby.is_collected or baby.is_resolved or not baby.is_falling:
			continue
		var offset := baby.global_position - Global.CENTER
		var fall_speed := baby.fall_direction.length() * baby.fall_speed
		var radius := offset.length()
		if end_of_frame:
			radius -= fall_speed * SpawnPlanner.STEP
		world.add_baby(offset.angle(), radius, fall_speed, baby.target_zone)
		babies_out.append(baby)
	return world


## Each zone's wedge as (centre angle, half width) in Earth's frame, measured
## from the zone collision polygons so it follows any scene edit.
func _get_zone_arcs() -> Array[Vector2]:
	if not _zone_arcs.is_empty():
		return _zone_arcs
	_zone_arcs.resize(ZONE_COUNT)
	for zone: Area2D in get_tree().get_nodes_in_group("zones"):
		var rim := Vector2.ZERO
		var angles: Array[float] = []
		for shape in zone.get_children():
			var polygon := shape as CollisionPolygon2D
			if polygon == null:
				continue
			var to_earth := zone.transform * polygon.transform
			for point in polygon.polygon:
				var in_earth := to_earth * point
				if in_earth.length() >= ZONE_RIM_MIN_RADIUS:
					rim += in_earth.normalized()
					angles.append(in_earth.angle())
		var centre := rim.angle()
		var half_width := 0.0
		for angle in angles:
			half_width = maxf(half_width, absf(angle_difference(centre, angle)))
		_zone_arcs[zone.check_zone() - 1] = Vector2(centre, half_width)
	return _zone_arcs


func _calculate_difficulty(score: int) -> float:
	# Uses an asymptotic curve: starts at BASE_SPAWN_INTERVAL, approaches MIN_SPAWN_INTERVAL
	# Formula: interval = MIN + (BASE - MIN) / (1 + score / SCALE)
	# At score 0: interval = 2.5s
	# At score 3: interval = ~2.0s (multiple babies start appearing)
	# At score 5: interval = ~1.85s (halfway point)
	# At score 15: interval = ~1.5s
	# Approaches MIN_SPAWN_INTERVAL (1.2s) asymptotically
	var interval = (
		MIN_SPAWN_INTERVAL
		+ (BASE_SPAWN_INTERVAL - MIN_SPAWN_INTERVAL) / (1.0 + float(score) / DIFFICULTY_SCALE_SCORE)
	)
	return interval


func _on_game_started() -> void:
	# Clear any leftover babies from previous game
	_clear_all_babies()
	# Set timer so first baby spawns quickly
	timer = BASE_SPAWN_INTERVAL - FIRST_SPAWN_DELAY
	current_spawn_interval = BASE_SPAWN_INTERVAL
	_restart_seek()


func _on_game_ended(_score: int) -> void:
	# Free babies that are outside the screen
	var viewport_rect = get_viewport().get_visible_rect()
	for baby in get_tree().get_nodes_in_group("babies"):
		if not viewport_rect.has_point(baby.global_position):
			baby.queue_free()


func _clear_all_babies() -> void:
	for baby in get_tree().get_nodes_in_group("babies"):
		baby.queue_free()
	for child in get_children():
		if child is Baby:
			child.queue_free()


func _on_score_changed(new_score: int) -> void:
	current_spawn_interval = _calculate_difficulty(new_score)


func _get_safe_spawn_angle() -> float:
	# Try to get the duck's position to avoid spawning near it
	var duck = get_tree().get_first_node_in_group("duck_player")
	if duck == null:
		# Fallback: find duck by class name
		for node in get_tree().get_nodes_in_group(""):
			if node is Duck:
				duck = node
				break

	if duck == null:
		# No duck found, spawn anywhere
		return randf_range(0, TAU)

	# Calculate duck's angle from origin (atan2 returns angle from positive X axis)
	var duck_angle = atan2(duck.global_position.y, duck.global_position.x)

	# Exclusion zone: ±45 degrees (PI/4 radians) around duck
	var exclusion_half = PI / 4.0

	# Generate angle in the safe zone (270 degrees = 3*PI/2 radians)
	var safe_range = TAU - (2 * exclusion_half)  # Total safe range
	var random_offset = randf_range(0, safe_range)

	# Start from just after the exclusion zone ends
	var spawn_angle = duck_angle + exclusion_half + random_offset

	# Normalize to [0, TAU)
	spawn_angle = fmod(spawn_angle + TAU, TAU)

	return spawn_angle
