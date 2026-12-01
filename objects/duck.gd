class_name Duck
extends Node2D

const BASE_SPEED: float = 8
const BABY_CAPACITY: int = 5
const VERTICAL_ACCELERATION: float = 500
const MIN_RADIUS: float = 150
const MAX_RADIUS: float = 265
const TRAIL_POINT_COUNT: int = 30
const TRAIL_POINT_LIFETIME: float = 0.5
## Catmull-Rom points inserted per trail segment to hide per-frame corners.
const TRAIL_SUBDIVISIONS: int = 3
## "eased" vertical motion: how fast radial speed ramps toward +/-VERTICAL_ACCELERATION.
const RADIAL_EASE_ACCELERATION: float = 5000.0
## "tilt": fraction of the true heading angle applied, and how fast it follows.
const TILT_AMOUNT: float = 0.6
const TILT_RESPONSE: float = 12.0
## "tapered" trail: width multiplier from the duck (0) to the tail end (1).
const TAPERED_TRAIL_HEAD: float = 1.0
const TAPERED_TRAIL_TAIL: float = 0.08

var curr_radius: float
var curr_speed: float
var theta_rad: float = 0
var local_x_offset_array = [-5, -5, -10, -15, -25]
var y_offset = -20
var local_y_offset_array = [y_offset, y_offset * 2, y_offset * 3, y_offset * 4, y_offset * 5]
var baby_array: Array[Baby] = []
var trail_points: Array[Dictionary] = []  # {position: Vector2, age: float}
var trail_fading: bool = false
var radial_velocity: float = 0.0  # px/s, positive = away from the planet
var tilt: float = 0.0

@onready var jail: Node2D = $Jail
@onready var jail_animation: AnimationPlayer = $Jail/AnimationPlayer
@onready var line: Line2D = $Line2D


func _ready() -> void:
	add_to_group("duck_player")
	position = Vector2(0, -MIN_RADIUS)
	curr_radius = MIN_RADIUS
	curr_speed = BASE_SPEED

	Global.game_ended.connect(_on_game_ended)
	Global.game_started.connect(_on_game_started)
	Global.return_to_main_menu.connect(_on_return_to_main_menu)
	Experiments.changed.connect(_on_experiment_changed)
	_apply_trail_style()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	# Always update trail so it can fade out after game ends
	_update_trail(delta)

	if not Global.is_playing():
		return
	_handle_input(delta)

	_update_tilt(delta)
	rotation = theta_rad + tilt
	# speed interpolation: faster when closer (min radius), slower when farther (max radius)
	var t = (curr_radius - MIN_RADIUS) / (MAX_RADIUS - MIN_RADIUS)
	curr_speed = lerp(10.0, 8.0, t)
	theta_rad += curr_speed / curr_radius * 60 * delta  # omega = v/r, theta = theta_0 + d_omega * t
	position.x = curr_radius * sin(theta_rad)
	position.y = -curr_radius * cos(theta_rad)


func get_next_baby_target() -> int:
	if baby_array.is_empty():
		return -1
	return baby_array[0].target_zone


## Tells the HUD what the duck is carrying after any change to baby_array.
func _broadcast_cargo() -> void:
	var zones: Array[int] = []
	for baby in baby_array:
		if is_instance_valid(baby):
			zones.append(baby.target_zone)
	Global.update_next_duck.emit(get_next_baby_target())
	Global.capacity_changed.emit(zones.size())
	Global.cargo_changed.emit(zones)


func add_baby(baby: Baby) -> void:
	if baby_array.size() >= BABY_CAPACITY:
		return

	Global.baby_collected.emit()

	baby_array.append(baby)
	baby.get_parent().remove_child(baby)
	self.add_child(baby)
	baby.add_to_group("duck")

	baby.is_falling = false
	baby.is_collected = true
	baby.reset_burn()

	_update_baby_positions()
	_broadcast_cargo()


func _drop_baby() -> void:
	if baby_array.is_empty():
		return

	Global.baby_dropped.emit()

	var baby = baby_array.pop_front()
	var global_pos = baby.global_position
	self.remove_child(baby)
	self.get_parent().add_child(baby)
	baby.remove_from_group("duck")

	baby.is_falling = true
	baby.fall_direction = Global.CENTER - global_pos
	baby.fall_speed = 2
	baby.position = global_pos

	_broadcast_cargo()
	_update_baby_positions()


func _update_baby_positions() -> void:
	# Filter out any freed babies first
	baby_array = baby_array.filter(func(baby): return is_instance_valid(baby))
	for i in range(baby_array.size()):
		baby_array[i].position = Vector2(local_x_offset_array[i], local_y_offset_array[i])


func _handle_input(delta: float) -> void:
	var target_velocity := VERTICAL_ACCELERATION
	if Input.is_action_pressed("accelerate"):
		target_velocity = -VERTICAL_ACCELERATION
	if Experiments.is_variant(&"duck_vertical_motion", &"eased"):
		radial_velocity = move_toward(
			radial_velocity, target_velocity, RADIAL_EASE_ACCELERATION * delta
		)
	else:
		radial_velocity = target_velocity
	curr_radius += radial_velocity * delta
	if curr_radius <= MIN_RADIUS or curr_radius >= MAX_RADIUS:
		curr_radius = clamp(curr_radius, MIN_RADIUS, MAX_RADIUS)
		radial_velocity = 0.0

	if Input.is_action_just_pressed("drop"):
		_drop_baby()


func _on_experiment_changed(id: StringName, _variant: StringName) -> void:
	if id == &"duck_trail":
		_apply_trail_style()


func _apply_trail_style() -> void:
	if Experiments.is_variant(&"duck_trail", &"tapered"):
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, TAPERED_TRAIL_HEAD))
		curve.add_point(Vector2(1.0, TAPERED_TRAIL_TAIL))
		line.width_curve = curve
	else:
		line.width_curve = null


func _update_tilt(delta: float) -> void:
	var target := 0.0
	if Experiments.is_variant(&"duck_tilt", &"on"):
		# Heading in the duck's local frame: +x is forward along the orbit, -y is outward.
		var tangential := curr_speed * 60.0
		target = atan2(-radial_velocity, tangential) * TILT_AMOUNT
	tilt = lerp_angle(tilt, target, 1.0 - exp(-TILT_RESPONSE * delta))


func _on_game_ended(_score: int) -> void:
	_drop_all_babies.call_deferred()
	jail.show()
	jail_animation.play("jail_duck")
	trail_fading = true


func _drop_all_babies() -> void:
	while not baby_array.is_empty():
		var baby = baby_array.pop_front()
		var global_pos = baby.global_position
		self.remove_child(baby)
		self.get_parent().add_child(baby)
		baby.remove_from_group("duck")
		baby.position = global_pos
		baby.is_falling = true
		baby.fall_direction = Global.CENTER - global_pos
		baby.fall_speed = 2
	_broadcast_cargo()


func _on_game_started() -> void:
	jail.hide()
	jail_animation.stop()
	trail_points.clear()
	line.points = []
	trail_fading = false


func _on_return_to_main_menu() -> void:
	jail.hide()
	jail_animation.stop()
	# Leaving mid-run: discard carried babies so the next run starts empty.
	for baby in baby_array:
		if is_instance_valid(baby):
			baby.queue_free()
	baby_array.clear()
	_broadcast_cargo()


func _update_trail(delta: float) -> void:
	# Only add new points when not fading
	if not trail_fading:
		trail_points.push_front({"position": global_position, "age": 0.0})

		# Limit the number of stored positions
		if trail_points.size() > TRAIL_POINT_COUNT:
			trail_points.resize(TRAIL_POINT_COUNT)

	# Age all points and remove expired ones
	for i in range(trail_points.size() - 1, -1, -1):
		trail_points[i].age += delta
		if trail_points[i].age >= TRAIL_POINT_LIFETIME:
			trail_points.remove_at(i)

	# Convert global positions to local positions (compensating for duck's rotation)
	var local_points: PackedVector2Array = []
	for point in trail_points:
		local_points.append(to_local(point.position))

	line.points = _smooth(local_points)


## Catmull-Rom subdivision so the trail bends smoothly instead of per-frame segments.
func _smooth(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3:
		return points
	var result: PackedVector2Array = []
	var last := points.size() - 1
	for i in last:
		var p0 := points[maxi(i - 1, 0)]
		var p1 := points[i]
		var p2 := points[i + 1]
		var p3 := points[mini(i + 2, last)]
		result.append(p1)
		for step in range(1, TRAIL_SUBDIVISIONS + 1):
			var t := float(step) / (TRAIL_SUBDIVISIONS + 1)
			result.append(_catmull_rom(p0, p1, p2, p3, t))
	result.append(points[last])
	return result


func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return (
		0.5
		* (
			2.0 * p1
			+ (p2 - p0) * t
			+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3
		)
	)
