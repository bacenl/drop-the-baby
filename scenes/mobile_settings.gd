extends CanvasLayer

signal stack_orientation_changed(from_bottom: bool)

const SETTINGS_PATH := "user://mobile_settings.cfg"

@onready var overlay: Control = $Overlay
@onready var stack_button: Button = %StackOrientation
@onready var music_button: Button = %Music
@onready var sound_button: Button = %Sound

var stack_from_bottom := false
var paused_run := false
var settings := ConfigFile.new()


func _ready() -> void:
	settings.load(SETTINGS_PATH)
	stack_from_bottom = settings.get_value("gameplay", "stack_from_bottom", false)
	_load_mute(music_button, &"Music")
	_load_mute(sound_button, &"SFX")
	_update_stack_button()

	var open_button: Button = $Open
	var home_button: Button = $Home
	var done_button: Button = %Done
	var main_menu_button: Button = %MainMenu
	open_button.pressed.connect(_open)
	done_button.pressed.connect(_close)
	home_button.pressed.connect(Global.go_to_main_menu)
	main_menu_button.pressed.connect(Global.go_to_main_menu)
	Global.game_ended.connect(_show_home)
	Global.game_started.connect(home_button.hide)
	Global.return_to_main_menu.connect(_show_title_controls)
	stack_button.pressed.connect(_toggle_stack_orientation)
	music_button.pressed.connect(_toggle_mute.bind(music_button, &"Music"))
	sound_button.pressed.connect(_toggle_mute.bind(sound_button, &"SFX"))
	for button: Button in [open_button, home_button, done_button, main_menu_button, stack_button, music_button, sound_button]:
		button.gui_input.connect(_on_button_input.bind(button))


func _on_button_input(event: InputEvent, button: Button) -> void:
	# The game handles native touch with mouse emulation disabled.
	var touch := event as InputEventScreenTouch
	if touch and touch.pressed and touch.index == 0:
		button.accept_event()
		button.pressed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if overlay.visible and event.is_pressed() and event is InputEventKey and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()


func _open() -> void:
	paused_run = Global.is_playing()
	if paused_run:
		Global.pause_game()
	else:
		get_tree().paused = true
	$Open.hide()
	overlay.show()


func _close() -> void:
	overlay.hide()
	$Open.show()
	if paused_run:
		Global.resume_game()
	else:
		get_tree().paused = false


func _show_home(_score: int) -> void:
	$Home.show()


func _show_title_controls() -> void:
	paused_run = false
	overlay.hide()
	$Home.hide()
	$Open.show()


func _toggle_stack_orientation() -> void:
	stack_from_bottom = not stack_from_bottom
	_update_stack_button()
	stack_orientation_changed.emit(stack_from_bottom)
	settings.set_value("gameplay", "stack_from_bottom", stack_from_bottom)
	settings.save(SETTINGS_PATH)


func _update_stack_button() -> void:
	stack_button.text = "Bottom" if stack_from_bottom else "Top"


func _load_mute(button: Button, bus: StringName) -> void:
	var muted: bool = settings.get_value("audio", bus, false)
	_set_mute(button, AudioServer.get_bus_index(bus), muted)


func _toggle_mute(button: Button, bus: StringName) -> void:
	var index := AudioServer.get_bus_index(bus)
	var muted := not AudioServer.is_bus_mute(index)
	_set_mute(button, index, muted)
	settings.set_value("audio", bus, muted)
	settings.save(SETTINGS_PATH)


func _set_mute(button: Button, index: int, muted: bool) -> void:
	AudioServer.set_bus_mute(index, muted)
	button.text = "Off" if muted else "On"
