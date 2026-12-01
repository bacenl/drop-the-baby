extends Node2D

const PLANET_RADIUS := 150.0
const SURFACE_FLIGHT := 25.0
const MAX_ALTITUDE := 190.0
const FLAP_SPEED := 300.0
const GRAVITY := 880.0
const REFERENCE_ORBIT_SPEED := 0.66
const PLANNED_DROP_INTERVAL := 0.25
const DROP_SWIPE_DISTANCE := 36.0
const PICKUP_ALTITUDE := 26.0
const PICKUP_ANGLE := 0.075
const SPAWN_INTERVAL := 2.4
const MAX_SURFACE_BABIES := 3
const MIN_SPAWN_LEAD := REFERENCE_ORBIT_SPEED * 1.25
const MAX_SPAWN_LEAD := REFERENCE_ORBIT_SPEED * 5.5
const MIN_SPAWN_SPACING := REFERENCE_ORBIT_SPEED * 0.95
const MAX_DELIVERY_LEAD := REFERENCE_ORBIT_SPEED * 5.0
const SPAWN_CLEARANCE_LAPS := 2.0
const SPAWN_RETRY_DELAY := 0.20
const MAX_LOSSES := 3
const STACK_TOP_CENTER_Y := 100.0
const BABY_SCALE := Vector2.ONE * 0.025
const HIGH_ALTITUDE_SCALE := 0.77
const FLIGHT_BOB_HZ := 1.25
const FLIGHT_BOB_DISTANCE := 2.5
const FLIGHT_WOBBLE_RADIANS := 0.045

const BABY_TEXTURE := preload("res://resources/art/duck_baby.png")
const HEART_TEXTURE := preload("res://resources/art/heart.png")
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
# Alpha-weighted pixel areas of the six land textures, in the same order.
const CONTINENT_AREAS := [74830.0, 93576.0, 269985.0, 380592.0, 341804.0, 106772.0]
# Clockwise from the top, in the same order as the continent textures.
const COASTS := [
	Vector2(75, 104), Vector2(48, 75), Vector2(339, 389),
	Vector2(143, 206), Vector2(220, 257), Vector2(269, 317),
]
const SPAWN_SLOTS := [345, 12, 55, 68, 88, 99, 153, 174, 194, 226, 248, 279, 302]

## X is altitude from 0 (skimming) to 1 (maximum height). Y is radians per second.
@export var orbit_speed_curve: Curve = preload("res://resources/orbit_speed.tres")

@onready var planet: Node2D = $Planet
@onready var duck: Node2D = $Duck
@onready var stack_mount: Node2D = $Duck/Stack
@onready var planet_babies: Node2D = $Planet/Babies
@onready var intro: Control = $HUD/Intro
@onready var flight_hud: Control = $HUD/Flight
@onready var hearts: HBoxContainer = $HUD/Flight/Hearts
@onready var game_over: Control = $HUD/GameOver
@onready var final_score: Label = $HUD/GameOver/FinalScore
@onready var score_label: Label = $HUD/Flight/Score
@onready var target_group: Control = $HUD/Flight/Delivery
@onready var target_caption: Label = $HUD/Flight/Delivery/Caption
@onready var target_label: Label = $HUD/Flight/Delivery/Target
@onready var target_swatch: Panel = $HUD/Flight/Delivery/Swatch
@onready var aboard_label: Label = $HUD/Flight/Delivery/Aboard
@onready var flight_gauge = $HUD/Flight/Gauge

var orbit_angle := deg_to_rad(310.0)
var altitude := 0.0
var radial_speed := 0.0
var flight_phase := 0.0
var touch_start := Vector2.ZERO
var tracking_touch := false
var drop_prompt := "SWIPE DOWN TO DROP"
var spawn_remaining := SPAWN_INTERVAL
var losses := 0
var stack_from_bottom := false
var stack: Array[Sprite2D] = []
var surface_babies: Dictionary[int, SurfaceBaby] = {}
var hud_transition: Tween
var spawn_rng := RandomNumberGenerator.new()


class SurfaceBaby extends Node2D:
	const LIFETIME := 10.0
	const BAR_SIZE := Vector2(24, 4)

	var baby: Sprite2D
	var time_left := LIFETIME
	var timer_opacity := 0.0

	func _draw() -> void:
		if timer_opacity == 0.0:
			return
		var fraction := clampf(time_left / LIFETIME, 0.0, 1.0)
		var bar_position := Vector2(-BAR_SIZE.x / 2.0, -19)
		var fill_color := Color("#89efab")
		if fraction <= 0.25:
			fill_color = Color("#ff645e")
		elif fraction <= 0.5:
			fill_color = Color("#ffcb6e")
		draw_rect(Rect2(bar_position - Vector2.ONE, BAR_SIZE + Vector2(2, 2)), Color("#13192b", timer_opacity))
		draw_rect(Rect2(bar_position, BAR_SIZE), Color("#47536b", timer_opacity))
		draw_rect(Rect2(bar_position, Vector2(BAR_SIZE.x * fraction, BAR_SIZE.y)), Color(fill_color, timer_opacity))


class PlannedPickup:
	var angle: float
	var zone: int
	var deadline: float

	func _init(degrees: int, destination: int, time_left: float) -> void:
		angle = deg_to_rad(degrees)
		zone = destination
		deadline = time_left


func _ready() -> void:
	for zone in LAND_TEXTURES.size():
		var land := Sprite2D.new()
		land.texture = LAND_TEXTURES[zone]
		land.material = COLORS[zone]
		$Planet/Artwork.add_child(land)
		_draw_coast(zone)
	$Planet/Artwork/Clouds.move_to_front()
	if not OS.has_feature("mobile"):
		$HUD/Intro/Start/Label.text = "Click or press Space"
		$HUD/GameOver/Retry/Label.text = "Click, Space, or R"
		drop_prompt = "DOWN ARROW TO DROP"
		$HUD/Intro/Instructions.text = "Skim to pick up. Press ↓ over the matching color."
	Global.score_changed.connect(_update_score)
	Global.return_to_main_menu.connect(_return_to_title)
	Global.game_paused.connect(_cancel_touch)
	stack_from_bottom = $Settings.stack_from_bottom
	for i in MAX_LOSSES:
		var heart := TextureRect.new()
		heart.texture = HEART_TEXTURE
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heart.custom_minimum_size = Vector2(14, 14)
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hearts.add_child(heart)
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
	flight_phase = 0.0
	_cancel_touch()
	spawn_remaining = SPAWN_INTERVAL
	losses = 0
	_update_hearts()
	_seed_starting_babies()
	_update_flight_pose()
	flight_gauge.set_reading(0.0, 1.0)
	_update_stack_display()


func _draw() -> void:
	var stars := RandomNumberGenerator.new()
	stars.seed = 73
	for i in 70:
		var point := Vector2(stars.randf_range(0, 432), stars.randf_range(0, 768))
		draw_circle(point, stars.randf_range(0.6, 1.5), Color(0.75, 0.85, 1.0, stars.randf_range(0.16, 0.6)), true, -1.0, true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("deliver_baby"):
		get_viewport().set_input_as_handled()
		_try_manual_drop()
		return
	var restart := event.is_action_pressed("restart")
	if restart and Global.is_in_menu():
		return
	var touch := event as InputEventScreenTouch
	if touch:
		if touch.index != 0:
			return
		get_viewport().set_input_as_handled()
		if touch.pressed:
			tracking_touch = true
			touch_start = touch.position
			return
		if not tracking_touch:
			return
		_cancel_touch()
		if touch.canceled:
			return
		var swipe := touch.position - touch_start
		if swipe.y >= DROP_SWIPE_DISTANCE and swipe.y > absf(swipe.x):
			_try_manual_drop()
			return
		if swipe.length() >= DROP_SWIPE_DISTANCE:
			return
	elif not restart and not event.is_action_pressed("flap"):
		return
	get_viewport().set_input_as_handled()
	if restart or Global.is_game_over():
		_reset_run()
		if Global.is_game_over():
			_crossfade_hud(game_over, flight_hud)
		Global.start_game()
	elif Global.is_in_menu():
		Global.start_game()
		_crossfade_hud(intro, flight_hud)
	radial_speed = _flap_speed_at(altitude)


func _cancel_touch() -> void:
	tracking_touch = false


func _return_to_title() -> void:
	if hud_transition:
		hud_transition.kill()
	flight_hud.hide()
	game_over.hide()
	intro.modulate.a = 1.0
	intro.show()
	_reset_run()


func _crossfade_hud(outgoing: Control, incoming: Control) -> void:
	if hud_transition:
		hud_transition.kill()
	incoming.modulate.a = 0.0
	incoming.show()
	hud_transition = create_tween().set_parallel()
	hud_transition.tween_property(outgoing, "modulate:a", 0.0, 0.20)
	hud_transition.tween_property(incoming, "modulate:a", 1.0, 0.26).set_delay(0.08)
	hud_transition.chain().tween_callback(outgoing.hide)


func _physics_process(delta: float) -> void:
	if not Global.is_playing():
		return

	var motion := _step_vertical_flight(altitude, radial_speed, delta)
	altitude = motion.x
	radial_speed = motion.y
	var angular_speed := _orbit_speed_at(altitude)
	orbit_angle = fposmod(orbit_angle + angular_speed * delta, TAU)
	flight_phase = fposmod(flight_phase + TAU * FLIGHT_BOB_HZ * delta, TAU)
	_update_flight_pose()
	flight_gauge.set_reading(altitude / MAX_ALTITUDE, angular_speed / _orbit_speed_at(0.0))
	_update_stack_positions(1.0 - exp(-18.0 * delta))
	_collect_surface_baby()
	_update_drop_prompt()
	_age_surface_babies(delta)
	if Global.is_playing():
		_try_spawn_surface_baby(delta)


func _update_flight_pose() -> void:
	planet.rotation = -orbit_angle
	var zoom := smoothstep(PICKUP_ALTITUDE, MAX_ALTITUDE, altitude)
	var zoom_scale := Vector2.ONE * lerpf(1.0, HIGH_ALTITUDE_SCALE, zoom)
	planet.scale = zoom_scale
	duck.scale = zoom_scale
	var bob := sin(flight_phase) * FLIGHT_BOB_DISTANCE
	duck.position = planet.position + Vector2.UP * (PLANET_RADIUS + SURFACE_FLIGHT + altitude + bob)
	duck.rotation = -radial_speed / FLAP_SPEED * 0.23 + sin(flight_phase + PI / 3.0) * FLIGHT_WOBBLE_RADIANS


func _orbit_speed_at(height: float) -> float:
	return maxf(0.1, orbit_speed_curve.sample_baked(height / MAX_ALTITUDE))


func _flap_speed_at(height: float) -> float:
	# Jump height scales with the remaining altitude because it depends on speed squared.
	return FLAP_SPEED * sqrt(clampf(1.0 - height / MAX_ALTITUDE, 0.0, 1.0))


func _step_vertical_flight(height: float, speed: float, delta: float) -> Vector2:
	speed -= GRAVITY * delta
	height = clampf(height + speed * delta, 0.0, MAX_ALTITUDE)
	if height == 0.0 or height == MAX_ALTITUDE:
		speed = 0.0
	return Vector2(height, speed)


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
	baby.scale = BABY_SCALE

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
		waiting.timer_opacity = flight_hud.modulate.a
		if waiting.time_left > 0.000001:
			waiting.queue_redraw()
			continue

		surface_babies.erase(degrees)
		waiting.queue_redraw()
		var fade := waiting.create_tween()
		fade.tween_property(waiting, "scale", Vector2.ZERO, 0.25)
		fade.tween_callback(waiting.queue_free)
		losses += 1
		_update_hearts()
		Global.baby_land_lost.emit()
		if losses == MAX_LOSSES:
			Global.end_game(Global.score)
			final_score.text = "%d delivered" % Global.score
			_crossfade_hud(flight_hud, game_over)
			return


func _update_hearts() -> void:
	for i in hearts.get_child_count():
		var heart := hearts.get_child(i) as TextureRect
		heart.modulate.a = 1.0 if i < MAX_LOSSES - losses else 0.28


func _seed_starting_babies() -> void:
	var step := 1.0 / Engine.physics_ticks_per_second
	for starter: Vector2i in [Vector2i(355, 2), Vector2i(55, 0)]:
		if _can_clear_spawn(starter, step, _flap_speed_at(altitude)):
			_spawn_baby(starter.x, starter.y)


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

	var route := _pick_spawn_route(slots)
	if route.x < 0 or not _can_clear_spawn(route, delta, radial_speed):
		spawn_remaining = SPAWN_RETRY_DELAY
		return
	_spawn_baby(route.x, route.y)
	spawn_remaining = SPAWN_INTERVAL


func _can_clear_spawn(route: Vector2i, delta: float, initial_speed: float) -> bool:
	# A route with no new flaps or spawns must remain clearable with timed manual drops.
	var pickups: Array[PlannedPickup] = []
	for degrees in surface_babies:
		var waiting := surface_babies[degrees]
		pickups.append(PlannedPickup.new(degrees, COLORS.find(waiting.baby.material), waiting.time_left))
	pickups.append(PlannedPickup.new(route.x, route.y, SurfaceBaby.LIFETIME))
	var carried: Array[int] = []
	for baby in stack:
		carried.append(COLORS.find(baby.material))

	var height := altitude
	var speed := initial_speed
	var angle := orbit_angle
	var elapsed := 0.0
	var next_drop_time := 0.0
	var limit := angle + TAU * SPAWN_CLEARANCE_LAPS
	while angle < limit:
		var motion := _step_vertical_flight(height, speed, delta)
		height = motion.x
		speed = motion.y
		angle += _orbit_speed_at(height) * delta
		elapsed += delta
		if height <= PICKUP_ALTITUDE:
			for i in pickups.size():
				if absf(angle_difference(angle, pickups[i].angle)) <= PICKUP_ANGLE:
					carried.append(pickups[i].zone)
					pickups.remove_at(i)
					break
		if elapsed >= next_drop_time and not carried.is_empty() and _zone_at(angle) == carried.back():
			carried.pop_back()
			next_drop_time = elapsed + PLANNED_DROP_INTERVAL
		if pickups.is_empty() and carried.is_empty():
			return true
		for pickup in pickups:
			if pickup.deadline - elapsed <= 0.000001:
				return false
	return false


func _has_spawn_spacing(degrees: int) -> bool:
	for occupied: int in surface_babies:
		if absf(angle_difference(deg_to_rad(occupied), deg_to_rad(degrees))) < MIN_SPAWN_SPACING:
			return false
	return true


func _pick_spawn_route(slots: Array[int]) -> Vector2i:
	var slots_by_zone: Dictionary[int, PackedInt32Array] = {}
	var zone_weights := PackedFloat32Array()
	zone_weights.resize(COASTS.size())
	for zone in COASTS.size():
		var coast: Vector2 = COASTS[zone]
		var reachable := PackedInt32Array()
		for slot in slots:
			if _delivery_lead(deg_to_rad(slot), coast) <= MAX_DELIVERY_LEAD:
				reachable.append(slot)
		if not reachable.is_empty():
			slots_by_zone[zone] = reachable
			zone_weights[zone] = CONTINENT_AREAS[zone]
	if slots_by_zone.is_empty():
		return Vector2i(-1, -1)

	# Choose a reachable continent by area first, then favor shorter pickup-to-drop routes.
	var zone := spawn_rng.rand_weighted(zone_weights)
	var reachable := slots_by_zone[zone]
	var slot_weights := PackedFloat32Array()
	for slot in reachable:
		var lead := _delivery_lead(deg_to_rad(slot), COASTS[zone])
		slot_weights.append(lerpf(1.0, 0.7, lead / MAX_DELIVERY_LEAD))
	return Vector2i(reachable[spawn_rng.rand_weighted(slot_weights)], zone)


func _delivery_lead(pickup_angle: float, coast: Vector2) -> float:
	var entry := fposmod(deg_to_rad(coast.x) - pickup_angle, TAU)
	var exit_angle := fposmod(deg_to_rad(coast.y) - pickup_angle, TAU)
	if exit_angle < entry:
		return 0.0
	return entry


func _collect_surface_baby() -> void:
	if altitude > PICKUP_ALTITUDE:
		return
	for degrees: int in surface_babies:
		if absf(angle_difference(orbit_angle, deg_to_rad(degrees))) <= PICKUP_ANGLE:
			var waiting := surface_babies[degrees]
			var baby := waiting.baby
			surface_babies.erase(degrees)
			baby.reparent(stack_mount)
			waiting.queue_free()
			baby.scale = BABY_SCALE * 1.25
			stack.append(baby)
			_update_stack_display()
			Global.baby_collected.emit()
			return


func _can_drop() -> bool:
	return not stack.is_empty() and _zone_at(orbit_angle) == COLORS.find(stack.back().material)


func _update_drop_prompt() -> void:
	target_caption.text = drop_prompt if _can_drop() else "NEXT DROP"


func _try_manual_drop() -> void:
	if Global.is_playing() and _can_drop():
		_deliver_top_baby()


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


func _update_stack_positions(weight: float) -> void:
	# Compress the stack as it approaches the HUD.
	var height_above_hud := stack_mount.global_position.y - STACK_TOP_CENTER_Y
	var spread := clampf(height_above_hud / stack_mount.global_transform.y.y, 0.0, 88.0)
	var spacing := minf(16.0, spread / maxf(stack.size() - 1, 1))
	for i in stack.size():
		var slot := stack.size() - 1 - i if stack_from_bottom else i
		var target := Vector2.UP * spacing * slot
		var baby := stack[i]
		baby.position = baby.position.lerp(target, weight)
		baby.rotation = lerp_angle(baby.rotation, 0.0, weight)
		baby.scale = baby.scale.lerp(BABY_SCALE, weight)


func _on_stack_orientation_changed(from_bottom: bool) -> void:
	stack_from_bottom = from_bottom
	_update_stack_positions(1.0)


func _update_stack_display() -> void:
	for i in stack.size():
		stack[i].z_index = 3 if i == stack.size() - 1 else 2

	var has_baby := not stack.is_empty()
	target_group.visible = has_baby
	if has_baby:
		var zone := COLORS.find(stack.back().material)
		var color := _zone_color(zone)
		(target_swatch.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = color
		target_label.text = COLOR_NAMES[zone]
		aboard_label.text = "%d aboard" % stack.size()
	_update_drop_prompt()


func _update_score(score: int) -> void:
	score_label.text = str(score)
