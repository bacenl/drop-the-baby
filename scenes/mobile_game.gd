extends Node2D

const PLANET_RADIUS := 150.0
const SURFACE_FLIGHT := 17.0
const MAX_ALTITUDE := 190.0
const FLAP_SPEED := 410.0
const GRAVITY := 880.0
const ORBIT_SPEED := 0.66
const DELIVERY_TIME := 0.5
const PICKUP_ALTITUDE := 26.0
const PICKUP_ANGLE := 0.075
const SPAWN_INTERVAL := 2.4
const MAX_SURFACE_BABIES := 3
const MIN_SPAWN_LEAD := ORBIT_SPEED * 1.25
const MAX_SPAWN_LEAD := ORBIT_SPEED * 5.5
const MIN_SPAWN_SPACING := ORBIT_SPEED * 0.95
const MAX_DELIVERY_LEAD := ORBIT_SPEED * 4.0
const MAX_LOSSES := 3

const BABY_TEXTURE := preload("res://resources/art/duck_baby.png")
const LAND_TEXTURES := [
	preload("res://resources/art/earth/IMG_3849.PNG"),
	preload("res://resources/art/earth/IMG_3850.PNG"),
	preload("res://resources/art/earth/IMG_3851.PNG"),
	preload("res://resources/art/earth/IMG_3852.PNG"),
	preload("res://resources/art/earth/IMG_3853.PNG"),
	preload("res://resources/art/earth/IMG_3854.PNG"),
]
const COLORS := [
	preload("res://resources/shaders/preset_colors/color_1.tres"),
	preload("res://resources/shaders/preset_colors/color_2.tres"),
	preload("res://resources/shaders/preset_colors/color_3.tres"),
	preload("res://resources/shaders/preset_colors/color_4.tres"),
	preload("res://resources/shaders/preset_colors/color_5.tres"),
	preload("res://resources/shaders/preset_colors/color_6.tres"),
]
const COLOR_NAMES := ["Red", "Yellow", "Green", "Cyan", "Purple", "White"]
# Clockwise from the top, in the same order as the continent textures.
const COASTS := [
	Vector2(75, 104), Vector2(48, 75), Vector2(339, 389),
	Vector2(143, 206), Vector2(220, 257), Vector2(269, 317),
]
const SPAWN_SLOTS := [345, 12, 55, 68, 88, 99, 153, 174, 194, 226, 248, 279, 302]

@onready var planet: Node2D = $Planet
@onready var duck: Node2D = $Duck
@onready var stack_mount: Node2D = $Duck/Stack
@onready var planet_babies: Node2D = $Planet/Babies
@onready var losses_label: Label = $HUD/Losses
@onready var game_over: Control = $HUD/GameOver
@onready var final_score: Label = $HUD/GameOver/FinalScore
@onready var tap_hint: Label = $HUD/TapHint
@onready var score_label: Label = $HUD/Score
@onready var target_label: Label = $HUD/Target
@onready var target_icon: Sprite2D = $HUD/TargetBaby
@onready var delivery_meter: ColorRect = $HUD/Meter/Fill

var orbit_angle := deg_to_rad(310.0)
var altitude := 0.0
var radial_speed := 0.0
var delivery_elapsed := 0.0
var spawn_remaining := SPAWN_INTERVAL
var losses := 0
var stack: Array[Sprite2D] = []
var surface_babies: Dictionary[int, SurfaceBaby] = {}


class SurfaceBaby extends Node2D:
	const LIFETIME := 10.0
	const BAR_SIZE := Vector2(24, 4)

	var baby: Sprite2D
	var time_left := LIFETIME

	func _draw() -> void:
		var fraction := clampf(time_left / LIFETIME, 0.0, 1.0)
		var bar_position := Vector2(-BAR_SIZE.x / 2.0, -19)
		var fill_color := Color("#89efab")
		if fraction <= 0.25:
			fill_color = Color("#ff645e")
		elif fraction <= 0.5:
			fill_color = Color("#ffcb6e")
		draw_rect(Rect2(bar_position - Vector2.ONE, BAR_SIZE + Vector2(2, 2)), Color("#13192b"))
		draw_rect(Rect2(bar_position, BAR_SIZE), Color("#47536b"))
		draw_rect(Rect2(bar_position, Vector2(BAR_SIZE.x * fraction, BAR_SIZE.y)), fill_color)


func _ready() -> void:
	for zone in LAND_TEXTURES.size():
		var land := Sprite2D.new()
		land.texture = LAND_TEXTURES[zone]
		land.material = COLORS[zone]
		$Planet/Artwork.add_child(land)
		_draw_coast(zone)
	$Planet/Artwork/Clouds.move_to_front()
	if not OS.has_feature("mobile"):
		tap_hint.text = "Click or press Space to flap"
		$HUD/GameOver/RetryHint.text = "Click or press Space to retry"
	Global.score_changed.connect(_update_score)
	_reset_run()


func _reset_run() -> void:
	for holder: Node2D in [planet_babies, stack_mount]:
		for child in holder.get_children():
			holder.remove_child(child)
			child.queue_free()
	stack.clear()
	surface_babies.clear()
	orbit_angle = deg_to_rad(310.0)
	altitude = 0.0
	radial_speed = 0.0
	delivery_elapsed = 0.0
	delivery_meter.size.x = 0.0
	spawn_remaining = SPAWN_INTERVAL
	losses = 0
	_update_losses()
	_spawn_baby(345, 2)
	_spawn_baby(55, 0)
	_update_flight_pose()
	_update_stack_display()


func _draw() -> void:
	var stars := RandomNumberGenerator.new()
	stars.seed = 73
	for i in 70:
		var point := Vector2(stars.randf_range(0, 432), stars.randf_range(0, 768))
		draw_circle(point, stars.randf_range(0.6, 1.5), Color(0.75, 0.85, 1.0, stars.randf_range(0.16, 0.6)), true, -1.0, true)


func _unhandled_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if not event.is_action_pressed("flap") and not (touch and touch.pressed and touch.index == 0):
		return
	get_viewport().set_input_as_handled()
	if Global.is_game_over():
		_reset_run()
		game_over.hide()
		tap_hint.show()
	if not Global.is_playing():
		Global.start_game()
		$HUD/Intro.hide()
	radial_speed = FLAP_SPEED


func _physics_process(delta: float) -> void:
	if not Global.is_playing():
		return

	orbit_angle = fposmod(orbit_angle + ORBIT_SPEED * delta, TAU)
	radial_speed -= GRAVITY * delta
	altitude = clampf(altitude + radial_speed * delta, 0.0, MAX_ALTITUDE)
	if altitude == 0.0 or altitude == MAX_ALTITUDE:
		radial_speed = 0.0
	_update_flight_pose()
	_collect_surface_baby()
	_advance_delivery(delta)
	_age_surface_babies(delta)
	if Global.is_playing():
		_try_spawn_surface_baby(delta)


func _update_flight_pose() -> void:
	planet.rotation = -orbit_angle
	duck.position = planet.position + Vector2.UP * (PLANET_RADIUS + SURFACE_FLIGHT + altitude)
	duck.rotation = -radial_speed / FLAP_SPEED * 0.23


func _draw_coast(zone: int) -> void:
	var coast: Vector2 = COASTS[zone]
	var marker := Line2D.new()
	marker.width = 3.0
	marker.antialiased = true
	marker.default_color = _zone_color(zone)
	for i in 33:
		var degrees := lerpf(coast.x, coast.y, i / 32.0)
		marker.add_point(Vector2.UP.rotated(deg_to_rad(degrees)) * (PLANET_RADIUS + 1.5))
	planet.add_child(marker)


func _zone_at(angle: float) -> int:
	var degrees := fposmod(rad_to_deg(angle), 360.0)
	for zone in COASTS.size():
		var coast: Vector2 = COASTS[zone]
		if fposmod(degrees - coast.x, 360.0) < coast.y - coast.x:
			return zone
	return -1


func _zone_color(zone: int) -> Color:
	return COLORS[zone].get_shader_parameter("tint_color")


func _spawn_baby(degrees: int, zone: int) -> void:
	var angle := deg_to_rad(degrees)
	var baby := Sprite2D.new()
	baby.texture = BABY_TEXTURE
	baby.material = COLORS[zone]
	baby.scale = Vector2.ONE * 0.025

	var waiting := SurfaceBaby.new()
	waiting.baby = baby
	waiting.position = Vector2.UP.rotated(angle) * (PLANET_RADIUS + 12.0)
	waiting.rotation = angle
	waiting.z_index = 2
	waiting.add_child(baby)
	planet_babies.add_child(waiting)
	surface_babies[degrees] = waiting


func _age_surface_babies(delta: float) -> void:
	for degrees: int in surface_babies.keys():
		var waiting := surface_babies[degrees]
		waiting.time_left -= delta
		if waiting.time_left > 0.000001:
			waiting.queue_redraw()
			continue

		surface_babies.erase(degrees)
		waiting.queue_redraw()
		var fade := waiting.create_tween()
		fade.tween_property(waiting, "scale", Vector2.ZERO, 0.25)
		fade.tween_callback(waiting.queue_free)
		losses += 1
		_update_losses()
		Global.baby_land_lost.emit()
		if losses == MAX_LOSSES:
			Global.end_game(Global.score)
			final_score.text = "%d delivered" % Global.score
			tap_hint.hide()
			game_over.show()
			return


func _update_losses() -> void:
	losses_label.text = "%d / %d lost" % [losses, MAX_LOSSES]


func _try_spawn_surface_baby(delta: float) -> void:
	spawn_remaining = maxf(spawn_remaining - delta, 0.0)
	if spawn_remaining > 0.0 or surface_babies.size() >= MAX_SURFACE_BABIES:
		return

	var slots: Array[int] = []
	for degrees: int in SPAWN_SLOTS:
		var lead := fposmod(deg_to_rad(degrees) - orbit_angle, TAU)
		if lead >= MIN_SPAWN_LEAD and lead <= MAX_SPAWN_LEAD and _has_spawn_spacing(degrees):
			slots.append(degrees)
	if slots.is_empty():
		return

	var slot: int = slots.pick_random()
	_spawn_baby(slot, _pick_delivery_zone(deg_to_rad(slot)))
	spawn_remaining = SPAWN_INTERVAL


func _has_spawn_spacing(degrees: int) -> bool:
	for occupied: int in surface_babies:
		if absf(angle_difference(deg_to_rad(occupied), deg_to_rad(degrees))) < MIN_SPAWN_SPACING:
			return false
	return true


func _pick_delivery_zone(pickup_angle: float) -> int:
	var nearby: Array[int] = []
	var first_zone := 0
	var first_entry := INF
	for zone in COASTS.size():
		var coast: Vector2 = COASTS[zone]
		var entry := fposmod(deg_to_rad(coast.x) - pickup_angle, TAU)
		var exit_angle := fposmod(deg_to_rad(coast.y) - pickup_angle, TAU)
		# A coast already under the pickup only counts if there is time left to deliver.
		if exit_angle < entry and exit_angle >= ORBIT_SPEED * DELIVERY_TIME:
			entry = 0.0
		if entry < first_entry:
			first_zone = zone
			first_entry = entry
		if entry <= MAX_DELIVERY_LEAD:
			nearby.append(zone)
	if nearby.is_empty() or randf() < 0.7:
		return first_zone
	return nearby.pick_random()


func _collect_surface_baby() -> void:
	if altitude > PICKUP_ALTITUDE:
		return
	for degrees: int in surface_babies:
		if absf(angle_difference(orbit_angle, deg_to_rad(degrees))) <= PICKUP_ANGLE:
			var waiting := surface_babies[degrees]
			var baby := waiting.baby
			surface_babies.erase(degrees)
			baby.reparent(stack_mount, false)
			waiting.queue_free()
			baby.rotation = 0.0
			stack.append(baby)
			delivery_elapsed = 0.0
			_update_stack_display()
			Global.baby_collected.emit()
			return


func _advance_delivery(delta: float) -> void:
	if stack.is_empty() or _zone_at(orbit_angle) != COLORS.find(stack.back().material):
		delivery_elapsed = 0.0
	else:
		delivery_elapsed += delta
		if delivery_elapsed + 0.000001 >= DELIVERY_TIME:
			_deliver_top_baby()
	delivery_meter.size.x = 124.0 * delivery_elapsed / DELIVERY_TIME


func _deliver_top_baby() -> void:
	var baby: Sprite2D = stack.pop_back()
	baby.reparent(planet_babies)
	var landing := Vector2.UP.rotated(orbit_angle) * (PLANET_RADIUS - 3.0)
	baby.z_index = 4
	_add_parachute(baby)
	var descent := baby.create_tween().set_parallel()
	descent.tween_property(baby, "position", landing, 0.7).set_trans(Tween.TRANS_SINE)
	descent.tween_property(baby, "rotation", baby.rotation + angle_difference(baby.rotation, orbit_angle), 0.7)
	descent.chain().tween_property(baby, "scale", Vector2.ZERO, 0.18)
	descent.chain().tween_callback(baby.queue_free)
	delivery_elapsed = 0.0
	_update_stack_display()
	Global.baby_dropped.emit()
	Global.baby_success.emit()


func _add_parachute(baby: Sprite2D) -> void:
	var canopy := Polygon2D.new()
	var points := PackedVector2Array()
	for i in 17:
		var angle := PI + i * PI / 16.0
		points.append(Vector2(cos(angle) * 680.0, -730.0 + sin(angle) * 460.0))
	canopy.polygon = points
	canopy.color = _zone_color(COLORS.find(baby.material)).lightened(0.25)
	baby.add_child(canopy)

	var cords := Line2D.new()
	cords.width = 55.0
	cords.antialiased = true
	cords.default_color = Color(0.96, 0.94, 0.86)
	cords.points = PackedVector2Array([Vector2(-660, -730), Vector2(0, -200), Vector2(660, -730)])
	baby.add_child(cords)


func _update_stack_display() -> void:
	# Compress tall stacks to keep the top visible at maximum flight height.
	var spacing := minf(18.0, 88.0 / maxf(stack.size() - 1, 1))
	for i in stack.size():
		stack[i].position = Vector2(-18.0 + sin(i * 0.8) * 4.0, -21.0 - spacing * i)
		stack[i].z_index = 3 if i == stack.size() - 1 else 2

	var has_baby := not stack.is_empty()
	target_icon.visible = has_baby
	if has_baby:
		var zone := COLORS.find(stack.back().material)
		target_icon.material = COLORS[zone]
		target_label.text = "%s  ·  %d aboard" % [COLOR_NAMES[zone], stack.size()]
		delivery_meter.color = _zone_color(zone)
	else:
		target_label.text = "No babies aboard"


func _update_score(score: int) -> void:
	score_label.text = str(score)
