extends CanvasLayer

## Pause-style settings overlay: audio toggles plus one row per A/B test in
## Experiments.DEFINITIONS (rows are generated, so registering an experiment
## is all it takes to make it switchable here).
##
## Opens with the gear button or Esc. On the game-over screen Esc is left to
## the in-game overlay (back to main menu).

const SETTINGS_PATH := "user://settings.cfg"
const AUDIO_SECTION := "audio"

var _paused_run := false
var _settings := ConfigFile.new()
var _experiment_buttons: Dictionary = {}  # id -> Button

@onready var _open_button: Button = $Open
@onready var _overlay: Control = $Overlay
@onready var _music_button: Button = %Music
@onready var _sound_button: Button = %Sound
@onready var _experiment_rows: VBoxContainer = %Experiments
@onready var _experiments_header: Label = %ExperimentsHeader
@onready var _reset_button: Button = %ResetExperiments
@onready var _main_menu_button: Button = %MainMenu
@onready var _done_button: Button = %Done


func _ready() -> void:
	_settings.load(SETTINGS_PATH)
	_load_mute(_music_button, &"Music")
	_load_mute(_sound_button, &"SFX")
	_build_experiment_rows()

	_open_button.pressed.connect(open)
	_done_button.pressed.connect(close)
	_main_menu_button.pressed.connect(_on_main_menu_pressed)
	_reset_button.pressed.connect(Experiments.reset_all)
	_music_button.pressed.connect(_toggle_mute.bind(_music_button, &"Music"))
	_sound_button.pressed.connect(_toggle_mute.bind(_sound_button, &"SFX"))
	Experiments.changed.connect(_on_experiment_changed)
	_overlay.hide()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _overlay.visible:
		close()
	elif not Global.is_game_over():
		open()
	else:
		return
	get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _overlay.visible


func open() -> void:
	if _overlay.visible:
		return
	_paused_run = Global.is_playing()
	if _paused_run:
		Global.pause_game()
	else:
		get_tree().paused = true
	_main_menu_button.visible = not Global.is_in_menu()
	_open_button.hide()
	_overlay.show()
	_done_button.grab_focus()


func close() -> void:
	if not _overlay.visible:
		return
	_overlay.hide()
	_open_button.show()
	if _paused_run:
		Global.resume_game()
	else:
		get_tree().paused = false
	_paused_run = false


func _on_main_menu_pressed() -> void:
	_paused_run = false
	_overlay.hide()
	_open_button.show()
	Global.go_to_main_menu()  # Also unpauses the tree.


func _build_experiment_rows() -> void:
	var ids := Experiments.ids()
	_experiments_header.visible = not ids.is_empty()
	_reset_button.visible = not ids.is_empty()
	for id in ids:
		var definition := Experiments.definition(id)
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = definition.label
		label.tooltip_text = definition.get("description", "")
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var button := Button.new()
		button.custom_minimum_size = Vector2(150, 40)
		button.tooltip_text = "Click: next variant. Right-click: previous."
		button.pressed.connect(Experiments.cycle.bind(id))
		button.gui_input.connect(_on_experiment_button_input.bind(id))
		row.add_child(label)
		row.add_child(button)
		_experiment_rows.add_child(row)
		_experiment_buttons[id] = button
		_on_experiment_changed(id, Experiments.get_variant(id))


func _on_experiment_button_input(event: InputEvent, id: StringName) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
		Experiments.cycle(id, -1)
		get_viewport().set_input_as_handled()


func _on_experiment_changed(id: StringName, variant: StringName) -> void:
	if _experiment_buttons.has(id):
		_experiment_buttons[id].text = String(variant).capitalize()


func _load_mute(button: Button, bus: StringName) -> void:
	var muted: bool = _settings.get_value(AUDIO_SECTION, bus, false)
	_set_mute(button, AudioServer.get_bus_index(bus), muted)


func _toggle_mute(button: Button, bus: StringName) -> void:
	var index := AudioServer.get_bus_index(bus)
	var muted := not AudioServer.is_bus_mute(index)
	_set_mute(button, index, muted)
	_settings.set_value(AUDIO_SECTION, bus, muted)
	_settings.save(SETTINGS_PATH)


func _set_mute(button: Button, index: int, muted: bool) -> void:
	AudioServer.set_bus_mute(index, muted)
	button.text = "Off" if muted else "On"
