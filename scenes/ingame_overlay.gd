extends Control

## In-game HUD and game-over panel. Two HUD styles (A/B test hud_style):
## "classic" (TopLeft/TopRight text HUD) and "sticker" (capacity bar, hearts,
## score and key hints; design target design/ui/hud.svg).

enum HudState { HIDDEN, PLAYING, GAME_OVER }

const LOST_HEART_MODULATE := Color(0.45, 0.5, 0.7, 0.4)
const HINT_FADE_SECONDS := 0.6
const NEW_BEST_COLOR := Color(1.0, 0.824, 0.29)
const BEST_COLOR := Color(0.576, 0.663, 0.8)

var _score_scale_material: ShaderMaterial = preload(
	"res://resources/shaders/ui_scale_material.tres"
)
var _thumb_scale_material: ShaderMaterial
var _can_restart := false
var _previous_reputation := 0
var _hud_state := HudState.HIDDEN
var _hints_dismissed := false

@onready var top_right: VBoxContainer = $TopRight
@onready var top_left: VBoxContainer = $TopLeft
@onready var middle: Control = $Middle
@onready var thumb_1: TextureRect = $TopRight/Reputation/Thumb1
@onready var thumb_2: TextureRect = $TopRight/Reputation/Thumb2
@onready var thumb_3: TextureRect = $TopRight/Reputation/Thumb3
@onready var thumbs: Array[TextureRect] = [thumb_1, thumb_2, thumb_3]
@onready var current_score_label: Label = $TopRight/CurrentScoreWrapper/CurrentScore
@onready var score_thumb: TextureRect = $TopRight/CurrentScoreWrapper/ScoreThumb
@onready var current_final_score_label: Label = $Middle/ColorRect/Control/CurrentFinalScore
@onready var high_score_label: Label = $Middle/ColorRect/Control/HighScore
@onready var next_duck: TextureRect = $TopLeft/CurrentScoreWrapper/NextColor
@onready var capacity_label: Label = $TopLeft/Capacity
@onready var first_in_line_label: Label = $TopLeft/FirstInLineDummyText
@onready var top_left_score_wrapper: HBoxContainer = $TopLeft/CurrentScoreWrapper
@onready var sticker: Control = $Sticker
@onready var sticker_capacity: Control = $Sticker/CapacityBar
@onready var sticker_lives_score: Control = $Sticker/LivesScore
@onready var sticker_hearts: Array[TextureRect] = [
	$Sticker/LivesScore/Hearts/Heart1,
	$Sticker/LivesScore/Hearts/Heart2,
	$Sticker/LivesScore/Hearts/Heart3,
]
@onready var sticker_score_label: Label = $Sticker/LivesScore/Score
@onready var sticker_hints: Control = $Sticker/Hints
@onready var game_over_card: Control = $Sticker/GameOverCard
@onready var game_over_score: Label = $Sticker/GameOverCard/Rows/Score
@onready var game_over_best: Label = $Sticker/GameOverCard/Rows/Best


func _ready() -> void:
	Global.game_started.connect(_on_game_started)
	Global.game_ended.connect(_on_game_ended)
	Global.score_changed.connect(_on_score_changed)
	Global.reputation_changed.connect(_on_reputation_changed)
	Global.return_to_main_menu.connect(_on_return_to_main_menu)

	Global.update_next_duck.connect(_on_update_next_duck)
	Global.capacity_changed.connect(_on_capacity_changed)
	Global.baby_success.connect(_dismiss_hints)
	Experiments.changed.connect(_on_experiment_changed)

	# Initial state: hide all until game starts
	middle.hide()
	_set_hud_state(HudState.HIDDEN)


func _on_game_started() -> void:
	_can_restart = false
	_previous_reputation = Global.MAX_REPUTATION
	middle.hide()
	_hints_dismissed = false
	sticker_hints.modulate.a = 1.0
	_set_hud_state(HudState.PLAYING)
	current_score_label.text = "0"
	sticker_score_label.text = "0"
	_update_reputation(Global.MAX_REPUTATION)
	_on_capacity_changed(0)


func _on_game_ended(_final_score: int) -> void:
	_set_hud_state(HudState.GAME_OVER)

	var score := Global.score
	var high := Global.high_score

	current_final_score_label.text = "Score: %d" % score

	if score >= high:
		high_score_label.text = "New high score!"
	else:
		high_score_label.text = "High Score: %d" % high

	game_over_score.text = str(score)
	var new_best := score >= high and score > 0
	game_over_best.text = "New best!" if new_best else "Best %d" % high
	game_over_best.add_theme_color_override(
		"font_color", NEW_BEST_COLOR if new_best else BEST_COLOR
	)

	# Fade in the game-over panel for the active HUD style.
	var panel: Control = game_over_card if _is_sticker() else middle
	panel.modulate.a = 0.0
	panel.show()
	var tween = create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.5)
	tween.finished.connect(func(): _can_restart = true)


func _on_score_changed(new_score: int) -> void:
	current_score_label.text = str(new_score)
	sticker_score_label.text = str(new_score)
	_animate_score_pop()


func _on_reputation_changed(new_reputation: int) -> void:
	if new_reputation < _previous_reputation:
		_animate_health_pop(new_reputation)
	_previous_reputation = new_reputation
	_update_reputation(new_reputation)


func _update_reputation(reputation: int) -> void:
	for i in range(thumbs.size()):
		thumbs[i].visible = i < reputation
	# Sticker HUD keeps lost hearts visible but dimmed, so the max is always clear.
	for i in range(sticker_hearts.size()):
		sticker_hearts[i].modulate = Color.WHITE if i < reputation else LOST_HEART_MODULATE


func _on_return_to_main_menu() -> void:
	middle.hide()
	_set_hud_state(HudState.HIDDEN)


func _on_experiment_changed(id: StringName, _variant: StringName) -> void:
	if id == &"hud_style":
		_set_hud_state(_hud_state)


func _is_sticker() -> bool:
	return Experiments.is_variant(&"hud_style", &"sticker")


func _set_hud_state(state: HudState) -> void:
	_hud_state = state
	var playing := state == HudState.PLAYING
	var shown := state != HudState.HIDDEN
	var classic := not _is_sticker()
	# Classic keeps lives and score up at game over, as it always did.
	top_right.visible = classic and shown
	top_left.visible = classic and playing
	sticker.visible = not classic and shown
	sticker_capacity.visible = playing
	# The game-over card repeats the score, so lives/score give way to it.
	sticker_lives_score.visible = playing
	sticker_hints.visible = playing and not _hints_dismissed
	game_over_card.visible = state == HudState.GAME_OVER
	middle.visible = classic and state == HudState.GAME_OVER


## Key hints stay up until the player's first delivery of the run.
func _dismiss_hints() -> void:
	if _hints_dismissed or not Global.is_playing():
		return
	_hints_dismissed = true
	var tween := create_tween()
	tween.tween_property(sticker_hints, "modulate:a", 0.0, HINT_FADE_SECONDS)
	tween.tween_callback(sticker_hints.hide)


func _on_update_next_duck(target: int) -> void:
	if target == -1:
		next_duck.visible = false
		return
	next_duck.visible = true
	next_duck.material = Global.zone_material(target)


func _on_capacity_changed(count: int) -> void:
	capacity_label.text = "Capacity: %d / 5" % count
	var show_elements = count > 0
	first_in_line_label.visible = show_elements
	top_left_score_wrapper.visible = show_elements


func _animate_score_pop() -> void:
	var scale_amount := 1.3
	var duration := 0.15

	# Apply shader material for scale effect (works around container layout limitations)
	current_score_label.material = _score_scale_material
	sticker_score_label.material = _score_scale_material

	var tween = create_tween()
	tween.tween_property(_score_scale_material, "shader_parameter/scale", scale_amount, duration)
	tween.tween_property(_score_scale_material, "shader_parameter/scale", 1.0, duration)


func _animate_health_pop(remaining_health: int) -> void:
	var scale_amount := 1.3
	var duration := 0.15

	# Create a new material instance for the health animation
	_thumb_scale_material = _score_scale_material.duplicate()

	# Apply to all remaining visible thumbs
	for i in range(remaining_health):
		thumbs[i].material = _thumb_scale_material
		sticker_hearts[i].material = _thumb_scale_material

	var tween = create_tween()
	tween.tween_property(_thumb_scale_material, "shader_parameter/scale", scale_amount, duration)
	tween.tween_property(_thumb_scale_material, "shader_parameter/scale", 1.0, duration)


func _input(event: InputEvent) -> void:
	if Global.is_game_over() and _can_restart:
		if event.is_action_pressed("accelerate"):
			Global.start_game()
		elif event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()  # Don't also open settings.
			Global.go_to_main_menu()
