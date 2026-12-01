extends Control

## In-game HUD (capacity bar, hearts, score, key hints) and the game-over card.
## Design targets: design/ui/hud.svg and design/ui/gameover.svg.

enum HudState { HIDDEN, PLAYING, GAME_OVER }

const LOST_HEART_MODULATE := Color(0.45, 0.5, 0.7, 0.4)
const HINT_FADE_SECONDS := 0.6
const NEW_BEST_COLOR := Color(1.0, 0.824, 0.29)
const BEST_COLOR := Color(0.576, 0.663, 0.8)
const POP_SCALE := 1.3
const POP_SECONDS := 0.15

## One per possible heart (Global.MAX_REPUTATION), left to right.
var hearts: Array[TextureRect] = []

var _score_scale_material: ShaderMaterial = preload(
	"res://resources/shaders/ui_scale_material.tres"
)
var _heart_scale_material: ShaderMaterial
var _can_restart := false
var _previous_reputation := 0
var _hints_dismissed := false

@onready var capacity_bar: Control = $Sticker/CapacityBar
@onready var lives_score: Control = $Sticker/LivesScore
@onready var heart_row: HBoxContainer = $Sticker/LivesScore/Hearts
@onready var score_label: Label = $Sticker/LivesScore/Score
@onready var hints: Control = $Sticker/Hints
@onready var game_over_card: Control = $Sticker/GameOverCard
@onready var game_over_score: Label = $Sticker/GameOverCard/Rows/Score
@onready var game_over_best: Label = $Sticker/GameOverCard/Rows/Best


func _ready() -> void:
	# The scene holds one heart; the rest are copies, so the row follows the max.
	var template: TextureRect = heart_row.get_child(0)
	hearts.append(template)
	for i in range(1, Global.MAX_REPUTATION):
		var heart: TextureRect = template.duplicate()
		heart_row.add_child(heart)
		hearts.append(heart)
	Global.game_started.connect(_on_game_started)
	Global.game_ended.connect(_on_game_ended)
	Global.score_changed.connect(_on_score_changed)
	Global.reputation_changed.connect(_on_reputation_changed)
	Global.return_to_main_menu.connect(_set_hud_state.bind(HudState.HIDDEN))
	Global.baby_success.connect(_dismiss_hints)
	_set_hud_state(HudState.HIDDEN)


func _on_game_started() -> void:
	_can_restart = false
	_previous_reputation = Global.START_REPUTATION
	_hints_dismissed = false
	hints.modulate.a = 1.0
	_set_hud_state(HudState.PLAYING)
	score_label.text = "0"
	_update_reputation(Global.START_REPUTATION)


func _on_game_ended(_final_score: int) -> void:
	_set_hud_state(HudState.GAME_OVER)

	var score := Global.score
	var high := Global.high_score
	game_over_score.text = str(score)
	var new_best := score >= high and score > 0
	game_over_best.text = "New best!" if new_best else "Best %d" % high
	game_over_best.add_theme_color_override(
		"font_color", NEW_BEST_COLOR if new_best else BEST_COLOR
	)

	game_over_card.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(game_over_card, "modulate:a", 1.0, 0.5)
	tween.finished.connect(func(): _can_restart = true)


func _on_score_changed(new_score: int) -> void:
	score_label.text = str(new_score)
	# Shader-based scale: containers would override a Control's own scale.
	score_label.material = _score_scale_material
	_pop(_score_scale_material)


func _on_reputation_changed(new_reputation: int) -> void:
	if new_reputation < _previous_reputation:
		_heart_scale_material = _score_scale_material.duplicate()
		for i in range(new_reputation):
			hearts[i].material = _heart_scale_material
		_pop(_heart_scale_material)
	_previous_reputation = new_reputation
	_update_reputation(new_reputation)


## Lost hearts stay visible but dimmed, so the maximum is always clear.
func _update_reputation(reputation: int) -> void:
	for i in range(hearts.size()):
		hearts[i].modulate = Color.WHITE if i < reputation else LOST_HEART_MODULATE


func _set_hud_state(state: HudState) -> void:
	var playing := state == HudState.PLAYING
	visible = state != HudState.HIDDEN
	capacity_bar.visible = playing
	# The game-over card repeats the score, so lives/score give way to it.
	lives_score.visible = playing
	hints.visible = playing and not _hints_dismissed
	game_over_card.visible = state == HudState.GAME_OVER


## Key hints stay up until the player's first delivery of the run.
func _dismiss_hints() -> void:
	if _hints_dismissed or not Global.is_playing():
		return
	_hints_dismissed = true
	var tween := create_tween()
	tween.tween_property(hints, "modulate:a", 0.0, HINT_FADE_SECONDS)
	tween.tween_callback(hints.hide)


func _pop(scale_material: ShaderMaterial) -> void:
	var tween := create_tween()
	tween.tween_property(scale_material, "shader_parameter/scale", POP_SCALE, POP_SECONDS)
	tween.tween_property(scale_material, "shader_parameter/scale", 1.0, POP_SECONDS)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and (Global.is_playing() or Global.is_game_over()):
		Global.start_game()
		return
	if Global.is_game_over() and _can_restart:
		if event.is_action_pressed("accelerate"):
			Global.start_game()
		elif event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()  # Don't also open settings.
			Global.go_to_main_menu()
