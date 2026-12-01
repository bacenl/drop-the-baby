class_name Baby
extends Node2D

const DEFAULT_FALL_SPEED: float = 0.18
## Comet trail length is the distance covered in this many seconds (world px, clamped).
const COMET_SECONDS: float = 0.6
const COMET_MIN_LENGTH: float = 55.0
const COMET_MAX_LENGTH: float = 170.0
const FLAME_MATERIAL: ShaderMaterial = preload("res://resources/shaders/flame_plume_material.tres")
## Planet surface radius (world px); burn progress runs from duck.MAX_RADIUS to here.
const EARTH_RADIUS: float = 63.0
## "flame" burn: plume size in the baby's local space, and how far below the baby's
## centre its base sits (so the fire wraps the baby instead of floating behind it).
const FLAME_SIZE: Vector2 = Vector2(140.0, 150.0)
const FLAME_BASE_OFFSET: float = 36.0
## How long the flame takes to die down (and the baby to fade) after hitting the ground.
const BURN_OUT_SECONDS: float = 0.7
## Sprite tint at full burn progress; keeps the zone colour readable.
const SCORCH_TINT: Color = Color(1.0, 0.72, 0.55)
const FLAME_TEXTURE_SIZE: Vector2i = Vector2i(16, 32)
## A dropped baby shrinks to this fraction of its size by the time it lands, so
## the drop reads as falling away toward the planet.
const DROP_END_SCALE: float = 0.6

static var _flame_texture: Texture2D

var fire_material = preload("res://resources/shaders/fire_material.tres")
var is_falling: bool = true
var fall_direction: Vector2
var fall_speed: float
var is_collected: bool = false  # To determine whether dropped into a correct zone should score
var current_zone: int = 0  # Secondary check if duck is dropped in correct zone
var target_zone: int = 1
var rng = RandomNumberGenerator.new()
## Set by the spawner before the baby enters the tree; 0 = pick a random zone.
var assigned_zone: int = 0
var is_burning: bool = false
var burn_material: ShaderMaterial
var is_resolved: bool = false
var burn_audio_player: AudioStreamPlayer2D
var _flame: Sprite2D
var _touching_duck: bool = false
var _drop_start_radius: float = 0.0
var _drop_start_scale: Vector2
var _flame_heat: float = 0.0

@onready var sprite: Sprite2D = $"Sprite2D"
@onready var line: Line2D = $"Line2D"
@onready var area2d: Area2D = $"Area2D"
@onready var duck: Duck = $"../../Duck"


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_stop_burn_audio()


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	add_to_group("babies")
	area2d.connect("area_entered", _on_area_entered)
	area2d.area_exited.connect(_on_area_exited)
	Global.baby_spawn.emit()

	_set_target_zone()
	var trail := line.material as ShaderMaterial
	trail.set_shader_parameter("tint", Global.zone_color(target_zone))

	fall_direction = Global.CENTER - position
	fall_speed = DEFAULT_FALL_SPEED


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	if is_falling:
		_update_rotation()
		position += delta * fall_direction * fall_speed
		_update_burning()
		if _touching_duck and not is_collected:
			_try_board()
		if is_collected:
			_shrink_toward_earth()
	_sample_line_texture()
	# Also shown while a dropped baby falls to its zone.
	line.visible = is_falling and not is_resolved


func _update_rotation() -> void:
	# Rotate so baby's bottom faces the earth (center)
	# atan2 gives angle from positive X axis, we add PI/2 to make bottom point toward center
	rotation = position.angle() + PI / 2


func _update_burning() -> void:
	# Only un-caught babies can burn
	if is_collected:
		return

	var distance_from_center = position.length()

	# Start burning when past duck's max radius
	if distance_from_center < duck.MAX_RADIUS and not is_burning:
		is_burning = true
		Global.baby_ignited.emit()
		# Start burning audio at 20% volume
		burn_audio_player = AudioStreamPlayer2D.new()
		burn_audio_player.stream = Audio.burn_loop_stream()
		burn_audio_player.bus = "SFX"
		burn_audio_player.volume_db = linear_to_db(0.5)
		add_child(burn_audio_player)
		burn_audio_player.play()

		if Experiments.is_variant(&"baby_burn", &"flame"):
			_ignite_flame()
		else:
			_ignite_classic()

	if is_burning:
		# Calculate burn progress: 1.0 at MAX_RADIUS, 0.0 at origin
		var burn_progress = clamp(distance_from_center / duck.MAX_RADIUS, 0.0, 1.0)
		if burn_material:
			burn_material.set_shader_parameter("y_position_2", burn_progress)
			burn_material.set_shader_parameter("transparency", 1.0)
		if _flame:
			var heat := clampf(
				inverse_lerp(duck.MAX_RADIUS, EARTH_RADIUS, distance_from_center), 0.0, 1.0
			)
			_set_flame_heat(heat)
			sprite.self_modulate = Color.WHITE.lerp(SCORCH_TINT, heat)
		# Volume: 50% at MAX_RADIUS (burn_progress=1.0) to 100% at origin (burn_progress=0.0)
		# linear_to_db converts linear volume (0.0-1.0) to decibels
		var volume_linear = lerp(1.0, 0.5, burn_progress)
		burn_audio_player.volume_db = linear_to_db(volume_linear)


## Original burn: recolour the whole sprite with the fire gradient shader.
func _ignite_classic() -> void:
	var original_material := sprite.material as ShaderMaterial
	burn_material = fire_material.duplicate()
	# Copy tint parameters from original material
	for param in [
		"original_color_weight",
		"tint_color",
		"tolerance",
		"blacklist_color_1",
		"blacklist_color_2",
		"blacklist_color_3",
		"blacklist_color_4",
		"blacklist_color_5",
		"blacklist_color_6",
	]:
		burn_material.set_shader_parameter(param, original_material.get_shader_parameter(param))
	sprite.material = burn_material


## Flame burn: keep the zone-coloured sprite (burning babies can still be caught)
## and add a procedural flame plume trailing away from the planet.
func _ignite_flame() -> void:
	_flame = Sprite2D.new()
	_flame.texture = _flame_quad_texture()
	_flame.scale = FLAME_SIZE / Vector2(FLAME_TEXTURE_SIZE)
	# Local -y points away from the planet; the plume's base (bottom) wraps the baby.
	_flame.position = Vector2(0.0, -FLAME_SIZE.y * 0.5 + FLAME_BASE_OFFSET)
	var flame_material := FLAME_MATERIAL.duplicate() as ShaderMaterial
	flame_material.set_shader_parameter("seed", randf() * 100.0)
	_flame.material = flame_material
	add_child(_flame)
	move_child(_flame, 0)  # Behind the sprite.


## Blank quad shared by every flame: the shader draws everything and only
## needs the 0..1 UVs, so one texture serves all burning babies.
static func _flame_quad_texture() -> Texture2D:
	if _flame_texture == null:
		var image := Image.create(
			FLAME_TEXTURE_SIZE.x, FLAME_TEXTURE_SIZE.y, false, Image.FORMAT_RGBA8
		)
		_flame_texture = ImageTexture.create_from_image(image)
	return _flame_texture


func _set_target_zone() -> void:
	target_zone = assigned_zone if assigned_zone > 0 else rng.randi_range(1, 6)
	sprite.material = Global.zone_material(target_zone)


func reset_burn() -> void:
	if is_burning:
		is_burning = false
		sprite.material = Global.zone_material(target_zone)
		sprite.self_modulate = Color.WHITE
		burn_material = null
		if _flame:
			_flame.queue_free()
			_flame = null
		_stop_burn_audio()


func _stop_burn_audio() -> void:
	if burn_audio_player:
		burn_audio_player.stop()
		burn_audio_player.queue_free()
		burn_audio_player = null


func _sample_line_texture() -> void:
	var speed := fall_direction.length() * fall_speed
	var length := clampf(speed * COMET_SECONDS, COMET_MIN_LENGTH, COMET_MAX_LENGTH) / scale.y
	line.points = [Vector2.ZERO, Vector2(0, -length)]


func _success() -> void:
	if is_resolved:
		return
	is_resolved = true
	Global.baby_success.emit()
	is_falling = false
	line.hide()
	if is_collected:
		_reparent_to_earth.call_deferred()
		_spawn_effect.call_deferred(BabyEffect.BabyOutcomes.GOOD)
	else:
		queue_free.call_deferred()


func _lost() -> void:
	if is_resolved:
		return
	is_resolved = true
	Global.baby_lost.emit()
	is_falling = false
	line.hide()
	if is_collected:
		_reparent_to_earth.call_deferred()
		if current_zone == 0:
			Global.baby_ocean.emit()  # bad coding practice here
			_spawn_effect.call_deferred(BabyEffect.BabyOutcomes.SEA)
		else:
			Global.baby_land_lost.emit()
			_spawn_effect.call_deferred(BabyEffect.BabyOutcomes.BAD)
	elif is_burning:
		_reparent_to_earth.call_deferred()
		if burn_material:
			burn_material.set_shader_parameter("y_position_2", 0.0)
		_fade_out()
	else:
		queue_free.call_deferred()


func _spawn_effect(outcome: BabyEffect.BabyOutcomes) -> void:
	var effect = BabyEffect.spawn_baby_effect(outcome, self)
	add_child(effect)


func _reparent_to_earth() -> void:
	var earth = get_tree().get_first_node_in_group("earth").get_parent()
	var global_pos = global_position
	var global_rot = global_rotation
	get_parent().remove_child(self)
	earth.add_child(self)
	global_position = global_pos
	global_rotation = global_rot


func _fade_out() -> void:
	var tween = create_tween()
	if burn_material:
		tween.tween_method(_set_burn_transparency, 1.0, 0.0, 0.5)
	else:
		# The flame shrinks back toward the baby while both fade, like a fire burning out.
		tween.set_parallel()
		tween.tween_property(self, "modulate:a", 0.0, BURN_OUT_SECONDS).set_ease(Tween.EASE_IN)
		if _flame:
			tween.tween_method(_set_flame_heat, _flame_heat, 0.0, BURN_OUT_SECONDS)
		tween.set_parallel(false)
	tween.tween_callback(queue_free)


func _set_flame_heat(heat: float) -> void:
	_flame_heat = heat
	(_flame.material as ShaderMaterial).set_shader_parameter("intensity", heat)


func _set_burn_transparency(value: float) -> void:
	if burn_material:
		burn_material.set_shader_parameter("transparency", value)


func _shrink_toward_earth() -> void:
	var distance := position.length()
	if _drop_start_radius <= 0.0:
		_drop_start_radius = distance
		_drop_start_scale = scale
	var progress := clampf(inverse_lerp(_drop_start_radius, EARTH_RADIUS, distance), 0.0, 1.0)
	scale = _drop_start_scale * lerpf(1.0, DROP_END_SCALE, progress)


func _on_area_exited(area: Area2D) -> void:
	if area.is_in_group("duck"):
		_touching_duck = false


## Boards the duck if it has room. Retried every frame while touching, so a
## baby that met a full duck is still picked up once a slot frees.
func _try_board() -> void:
	if duck.baby_array.size() < Duck.BABY_CAPACITY:
		duck.add_baby.call_deferred(self)


func _on_area_entered(area: Area2D):
	if area.is_in_group("earth"):
		# Max volume when touching earth
		if burn_audio_player:
			burn_audio_player.volume_db = linear_to_db(1.0)
		# Check for zone overlap before deciding it's sea
		if current_zone == 0:
			for zone in get_tree().get_nodes_in_group("zones"):
				if area2d.overlaps_area(zone):
					if current_zone != target_zone:
						current_zone = zone.check_zone()

		if current_zone == target_zone and is_collected:
			_success()
			return
		_lost()
		return

	if not is_collected:
		if area.is_in_group("duck"):
			_touching_duck = true
			if duck.baby_array.size() >= Duck.BABY_CAPACITY:
				Global.cargo_full_bump.emit()
			_try_board()
			return
		if area.is_in_group("earth"):
			_lost()
			return

	if area.is_in_group("zones"):
		# dont success immediately, so duck has time to fall onto surface of earth
		# else floats sometimes
		# Track which zone the baby is in (for when it hits earth)
		if area.check_zone() > 0 and current_zone != target_zone:
			current_zone = area.check_zone()
		return
