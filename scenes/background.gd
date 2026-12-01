extends TextureRect

## Animated space background. The nebula shader is by far the most expensive
## thing on screen (six 7-octave noise lookups per pixel), so by default the
## soft nebula/fog is drawn into a small offscreen buffer and upscaled; only
## the stars run at full resolution.
##
## A/B test background_render: buffered (default) | full (every pixel, as before).

## About 1/16 of the pixels of a 1080p frame.
const BUFFER_SIZE := Vector2i(480, 270)
const FULL_SHADER: Shader = preload("res://resources/shaders/galactic_background.gdshader")
const NEBULA_SHADER: Shader = preload("res://resources/shaders/galactic_background_nebula.gdshader")
const STARS_SHADER: Shader = preload("res://resources/shaders/galactic_background_stars.gdshader")

var _buffer: SubViewport

## Own copy, so swapping its shader never touches the shared .tres.
@onready var _material := material.duplicate() as ShaderMaterial


func _ready() -> void:
	material = _material
	Experiments.changed.connect(_on_experiment_changed)
	_apply()


func _on_experiment_changed(id: StringName, _variant: StringName) -> void:
	if id == &"background_render":
		_apply()


func _apply() -> void:
	var buffered := Experiments.is_variant(&"background_render", &"buffered")
	if buffered and _buffer == null:
		_create_buffer()
	if _buffer:
		_buffer.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if buffered else SubViewport.UPDATE_DISABLED
		)
	_material.shader = STARS_SHADER if buffered else FULL_SHADER
	if buffered:
		_material.set_shader_parameter("nebula_buffer", _buffer.get_texture())


func _create_buffer() -> void:
	_buffer = SubViewport.new()
	_buffer.size = BUFFER_SIZE
	_buffer.disable_3d = true
	var pass_material := _material.duplicate() as ShaderMaterial
	pass_material.shader = NEBULA_SHADER
	var quad := ColorRect.new()
	quad.size = BUFFER_SIZE
	quad.material = pass_material
	_buffer.add_child(quad)
	add_child(_buffer)
