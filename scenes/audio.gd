extends Node

## Music and sound effects. Listens to Global's game events and plays the
## matching stream, so gameplay code never touches audio players directly.
##
## Players are non-positional: every sound is global feedback, not a world
## emitter. The music player keeps running while the tree is paused (Settings
## from the main menu), and pauses itself explicitly for paused runs.

const MAX_SFX_PLAYERS := 8  ## Simultaneous sound effects.
const SFX_FADE_OUT_DURATION := 5.0  ## Seconds to fade SFX out after game over.
const SILENT_DB := -60.0

const MENU_MUSIC: AudioStream = preload("res://resources/sounds/bgm/menu.wav")
const GAME_MUSIC: AudioStream = preload("res://resources/sounds/bgm/in_game.wav")

const OCEAN: AudioStream = preload("res://resources/sounds/sfx/ocean.wav")
const COLLECT: AudioStream = preload("res://resources/sounds/sfx/collect.wav")
const DROP: AudioStream = preload("res://resources/sounds/sfx/drop.wav")
const SUCCESS: AudioStream = preload("res://resources/sounds/sfx/success.mp3")
const LOST: AudioStream = preload("res://resources/sounds/sfx/lost.wav")
const FIVE_POINTS: AudioStream = preload("res://resources/sounds/sfx/five_points.mp3")
const GAME_END: AudioStream = preload("res://resources/sounds/sfx/game_end.mp3")

var _is_fading_sfx := false
var _music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	_music_player = _make_player("Music", &"Music")
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(MAX_SFX_PLAYERS):
		_sfx_players.append(_make_player("SFX%d" % i, &"SFX"))
	play_music(MENU_MUSIC)

	Global.game_started.connect(_on_game_started)
	Global.game_ended.connect(_on_game_ended)
	Global.game_paused.connect(_on_game_paused)
	Global.game_resumed.connect(_on_game_resumed)
	Global.return_to_main_menu.connect(_on_return_to_main_menu)
	Global.baby_success.connect(play_sfx.bind(SUCCESS))
	Global.baby_collected.connect(play_sfx.bind(COLLECT))
	Global.baby_dropped.connect(play_sfx.bind(DROP))
	Global.baby_land_lost.connect(play_sfx.bind(LOST))
	Global.baby_ocean.connect(play_sfx.bind(OCEAN))
	Global.five_points.connect(play_sfx.bind(FIVE_POINTS))


func _process(delta: float) -> void:
	if _is_fading_sfx:
		_fade_sfx(delta)


func play_music(stream: AudioStream) -> void:
	_music_player.stream = stream
	_music_player.stream_paused = false
	_music_player.play()


func play_sfx(stream: AudioStream) -> void:
	for player in _sfx_players:
		if not player.playing:
			player.stream = stream
			player.play()
			return
	_sfx_players[0].stream = stream
	_sfx_players[0].play()


func _make_player(player_name: String, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = bus
	add_child(player)
	return player


func _on_game_started() -> void:
	_is_fading_sfx = false
	for player in _sfx_players:
		player.volume_db = 0.0
	play_music(GAME_MUSIC)


func _on_game_ended(_final_score: int) -> void:
	_is_fading_sfx = true
	play_sfx(GAME_END)
	play_music(MENU_MUSIC)


func _on_game_paused() -> void:
	_music_player.stream_paused = true


func _on_game_resumed() -> void:
	_music_player.stream_paused = false


func _on_return_to_main_menu() -> void:
	_reset_sfx()
	if _music_player.stream != MENU_MUSIC:
		play_music(MENU_MUSIC)
	_music_player.stream_paused = false


func _reset_sfx() -> void:
	_is_fading_sfx = false
	for player in _sfx_players:
		player.stop()
		player.volume_db = 0.0


func _fade_sfx(delta: float) -> void:
	var any_playing := false
	for player in _sfx_players:
		if not player.playing:
			continue
		any_playing = true
		player.volume_db -= -SILENT_DB / SFX_FADE_OUT_DURATION * delta
		if player.volume_db <= SILENT_DB:
			player.stop()
			player.volume_db = 0.0
	if not any_playing:
		_is_fading_sfx = false
