extends Node

## Music and sound effects. Listens to Global's game events and plays the
## matching stream, so gameplay code never touches audio players directly.
##
## Players are non-positional: every sound is global feedback, not a world
## emitter. Music players keep running while the tree is paused (Settings
## from the main menu) and pause themselves explicitly for paused runs.
##
## A/B test "audio": "classic" is the original set; "polished" adds run-start,
## game-over and new-best stings, pause and game-over music, a new menu track,
## and feedback for moments that were silent (see Global's feedback signals).

const MAX_SFX_PLAYERS := 8  ## Simultaneous sound effects.
const SFX_FADE_OUT_DURATION := 5.0  ## Seconds to fade SFX out after game over.
const SILENT_DB := -60.0
const DIVE_SOUND_COOLDOWN_MS := 250  ## Dive is tapped constantly; don't stack whooshes.
const EXPERIMENT := &"audio"
## The heartbeat loop was rejected in playtesting; off until a replacement is picked.
const LAST_HEART_LOOP_ENABLED := false

# Classic set (also used by polished where nothing was picked to replace it).
const MENU_MUSIC: AudioStream = preload("res://resources/sounds/bgm/menu.wav")
const GAME_MUSIC: AudioStream = preload("res://resources/sounds/bgm/in_game.wav")
const OCEAN: AudioStream = preload("res://resources/sounds/sfx/ocean.wav")
const COLLECT: AudioStream = preload("res://resources/sounds/sfx/collect.wav")
const DROP: AudioStream = preload("res://resources/sounds/sfx/drop.wav")
const SUCCESS: AudioStream = preload("res://resources/sounds/sfx/success.mp3")
const LOST: AudioStream = preload("res://resources/sounds/sfx/lost.wav")
const FIVE_POINTS: AudioStream = preload("res://resources/sounds/sfx/five_points.mp3")
const GAME_END: AudioStream = preload("res://resources/sounds/sfx/game_end.mp3")
const BURNING: AudioStream = preload("res://resources/sounds/sfx/burning.wav")

# Polished set.
const MENU_BOSSA: AudioStream = preload("res://resources/sounds/bgm/menu_bedtime_bossa.ogg")
const PAUSE_MUSIC: AudioStream = preload("res://resources/sounds/bgm/pause_music_box.ogg")
const GAME_OVER_MUSIC: AudioStream = preload("res://resources/sounds/bgm/game_over_lullaby.ogg")
const RUN_START_STING: AudioStream = preload("res://resources/sounds/stings/run_start.wav")
const GAME_OVER_STING: AudioStream = preload("res://resources/sounds/stings/game_over.wav")
const NEW_BEST_STING: AudioStream = preload("res://resources/sounds/stings/new_best.wav")
const DROP_POLISHED: AudioStream = preload("res://resources/sounds/sfx/drop_slide.wav")
const DROP_EMPTY: AudioStream = preload("res://resources/sounds/sfx/drop_empty.wav")
const CARGO_FULL: AudioStream = preload("res://resources/sounds/sfx/cargo_full.wav")
const IGNITE: AudioStream = preload("res://resources/sounds/sfx/ignite.wav")
const BURNING_POLISHED: AudioStream = preload("res://resources/sounds/sfx/burning_crackle.ogg")
const RESCUE: AudioStream = preload("res://resources/sounds/sfx/rescue.wav")
const HEART_LOST: AudioStream = preload("res://resources/sounds/sfx/heart_lost.wav")
const LAST_HEART: AudioStream = preload("res://resources/sounds/sfx/last_heart.ogg")
const DIVE: AudioStream = preload("res://resources/sounds/sfx/climb.wav")

var _is_fading_sfx := false
var _music_player: AudioStreamPlayer
var _pause_player: AudioStreamPlayer
var _sting_player: AudioStreamPlayer
var _last_heart_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
## Stings still to play, then the music that follows them (null = none).
var _sting_queue: Array[AudioStream] = []
var _music_after_stings: AudioStream
var _reputation := Global.START_REPUTATION
var _last_dive_ms := -DIVE_SOUND_COOLDOWN_MS


func _ready() -> void:
	for loop: AudioStreamOggVorbis in [
		MENU_BOSSA, PAUSE_MUSIC, GAME_OVER_MUSIC, BURNING_POLISHED, LAST_HEART
	]:
		loop.loop = true

	_music_player = _make_player("Music", &"Music", true)
	_pause_player = _make_player("PauseMusic", &"Music", true)
	_pause_player.stream = PAUSE_MUSIC
	_sting_player = _make_player("Stings", &"Music", true)
	_sting_player.finished.connect(_on_sting_finished)
	_last_heart_player = _make_player("LastHeart", &"SFX", false)
	_last_heart_player.stream = LAST_HEART
	for i in range(MAX_SFX_PLAYERS):
		_sfx_players.append(_make_player("SFX%d" % i, &"SFX", false))
	play_music(_menu_music())

	Global.game_started.connect(_on_game_started)
	Global.game_ended.connect(_on_game_ended)
	Global.game_paused.connect(_on_game_paused)
	Global.game_resumed.connect(_on_game_resumed)
	Global.return_to_main_menu.connect(_on_return_to_main_menu)
	Global.reputation_changed.connect(_on_reputation_changed)
	Global.baby_success.connect(play_sfx.bind(SUCCESS))
	Global.baby_collected.connect(play_sfx.bind(COLLECT))
	Global.baby_dropped.connect(_on_baby_dropped)
	Global.baby_land_lost.connect(play_sfx.bind(LOST))
	Global.baby_ocean.connect(play_sfx.bind(OCEAN))
	Global.five_points.connect(play_sfx.bind(FIVE_POINTS))
	Global.cargo_full_bump.connect(_play_polished.bind(CARGO_FULL))
	Global.drop_empty.connect(_play_polished.bind(DROP_EMPTY))
	Global.baby_ignited.connect(_play_polished.bind(IGNITE))
	Global.baby_rescued.connect(_play_polished.bind(RESCUE))
	Global.dive_started.connect(_on_dive_started)
	Experiments.changed.connect(_on_experiment_changed)


func _process(delta: float) -> void:
	if _is_fading_sfx:
		_fade_sfx(delta)


## Loop played by a burning baby (the baby owns its player so it can ramp volume).
func burn_loop_stream() -> AudioStream:
	return BURNING_POLISHED if _is_polished() else BURNING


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


func _is_polished() -> bool:
	return Experiments.is_variant(EXPERIMENT, &"polished")


func _play_polished(stream: AudioStream) -> void:
	if _is_polished():
		play_sfx(stream)


func _make_player(player_name: String, bus: StringName, always: bool) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = bus
	if always:
		player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player


func _menu_music() -> AudioStream:
	return MENU_BOSSA if _is_polished() else MENU_MUSIC


## The music the current game state should be playing once any stings finish.
func _music_for_state() -> AudioStream:
	if Global.is_in_menu():
		return _menu_music()
	if Global.is_game_over():
		return GAME_OVER_MUSIC if _is_polished() else MENU_MUSIC
	return GAME_MUSIC


func _play_stings(stings: Array[AudioStream], music_after: AudioStream) -> void:
	_sting_queue = stings.duplicate()
	_music_after_stings = music_after
	_on_sting_finished()


func _clear_stings() -> void:
	_sting_queue.clear()
	_music_after_stings = null
	_sting_player.stop()


func _on_sting_finished() -> void:
	if not _sting_queue.is_empty():
		_sting_player.stream = _sting_queue.pop_front()
		_sting_player.play()
	elif _music_after_stings:
		play_music(_music_after_stings)
		_music_after_stings = null


func _update_last_heart() -> void:
	var wanted := (
		LAST_HEART_LOOP_ENABLED and _is_polished() and Global.game_is_started and _reputation == 1
	)
	if wanted and not _last_heart_player.playing:
		_last_heart_player.play()
	elif not wanted:
		_last_heart_player.stop()


func _on_game_started() -> void:
	_is_fading_sfx = false
	for player in _sfx_players:
		player.volume_db = 0.0
	_clear_stings()
	_pause_player.stop()
	_reputation = Global.START_REPUTATION
	_update_last_heart()
	play_music(GAME_MUSIC)
	if _is_polished():
		_play_stings([RUN_START_STING], null)


func _on_game_ended(_final_score: int) -> void:
	_is_fading_sfx = true
	_pause_player.stop()
	_update_last_heart()
	if not _is_polished():
		play_sfx(GAME_END)
		play_music(MENU_MUSIC)
		return
	_music_player.stop()
	var stings: Array[AudioStream] = [GAME_OVER_STING]
	# Global's own game_ended handler has already updated high_score.
	if Global.score > 0 and Global.score >= Global.high_score:
		stings.append(NEW_BEST_STING)
	_play_stings(stings, GAME_OVER_MUSIC)


func _on_game_paused() -> void:
	_music_player.stream_paused = true
	_sting_player.stream_paused = true
	if _is_polished():
		_pause_player.play()


func _on_game_resumed() -> void:
	_pause_player.stop()
	_music_player.stream_paused = false
	_sting_player.stream_paused = false


func _on_return_to_main_menu() -> void:
	_reset_sfx()
	_clear_stings()
	_pause_player.stop()
	_update_last_heart()
	if _music_player.stream != _menu_music() or not _music_player.playing:
		play_music(_menu_music())
	_music_player.stream_paused = false


func _on_reputation_changed(reputation: int) -> void:
	if reputation < _reputation:
		_play_polished(HEART_LOST)
	_reputation = reputation
	_update_last_heart()


func _on_baby_dropped() -> void:
	play_sfx(DROP_POLISHED if _is_polished() else DROP)


func _on_dive_started() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_dive_ms >= DIVE_SOUND_COOLDOWN_MS:
		_last_dive_ms = now
		_play_polished(DIVE)


## Switching the variant applies immediately, including from the pause menu.
func _on_experiment_changed(id: StringName, _variant: StringName) -> void:
	if id != EXPERIMENT:
		return
	_update_last_heart()
	if Global.is_paused():
		if _is_polished():
			_pause_player.play()
		else:
			_pause_player.stop()
	var stinging := _sting_player.playing or not _sting_queue.is_empty()
	var target := _music_for_state()
	if not stinging and _music_player.stream != target:
		var paused := _music_player.stream_paused
		play_music(target)
		_music_player.stream_paused = paused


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
