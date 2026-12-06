extends Node

## Autoload AudioManager: Manages looping BGM and pooled 16-bit retro SFX.

signal mute_changed(is_muted: bool)

const SFX_PATHS: Dictionary = {
	"kick": "res://assets/audio/sfx_kick.wav",
	"pass": "res://assets/audio/sfx_pass.wav",
	"tackle": "res://assets/audio/sfx_tackle.wav",
	"whistle": "res://assets/audio/sfx_whistle.wav",
	"goal": "res://assets/audio/sfx_goal.wav",
	"ui_click": "res://assets/audio/sfx_ui_click.wav",
	"level_up": "res://assets/audio/sfx_level_up.wav"
}

const BGM_PATHS: Dictionary = {
	"menu": "res://assets/audio/bgm_menu.wav"
}

const SFX_POOL_SIZE: int = 6

var is_muted: bool = false
var _bgm_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0
var _stream_cache: Dictionary = {}
var _current_bgm_key: String = ""


func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGMPlayer"
	_bgm_player.volume_db = -10.0
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)

	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		player.volume_db = -5.0
		add_child(player)
		_sfx_players.append(player)


func _exit_tree() -> void:
	_current_bgm_key = ""
	if _bgm_player != null:
		_bgm_player.stop()
		_bgm_player.stream = null
	for player in _sfx_players:
		if player != null:
			player.stop()
			player.stream = null
	_stream_cache.clear()


func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if res is AudioStream:
		_stream_cache[path] = res
		return res as AudioStream
	return null


func _is_dummy_driver() -> bool:
	return AudioServer.get_driver_name() == "Dummy"


func play_sfx(key: String, volume_offset_db: float = 0.0) -> void:
	if is_muted or _is_dummy_driver():
		return
	if not SFX_PATHS.has(key):
		return
	var stream: AudioStream = _load_stream(String(SFX_PATHS[key]))
	if stream == null or _sfx_players.is_empty():
		return
	var player: AudioStreamPlayer = _sfx_players[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()
	player.stream = stream
	player.volume_db = -5.0 + volume_offset_db
	player.play()


func play_bgm(key: String) -> void:
	if not BGM_PATHS.has(key):
		return
	if _current_bgm_key == key and _bgm_player.playing:
		return
	_current_bgm_key = key
	if is_muted or _is_dummy_driver():
		return
	var stream: AudioStream = _load_stream(String(BGM_PATHS[key]))
	if stream == null:
		return
	_bgm_player.stream = stream
	_bgm_player.play()


func stop_bgm() -> void:
	_current_bgm_key = ""
	if _bgm_player != null:
		_bgm_player.stop()


func set_muted(muted: bool) -> void:
	is_muted = muted
	if is_muted:
		if _bgm_player != null:
			_bgm_player.stop()
	else:
		if not _current_bgm_key.is_empty():
			var key: String = _current_bgm_key
			_current_bgm_key = ""
			play_bgm(key)
	mute_changed.emit(is_muted)


func toggle_mute() -> bool:
	set_muted(not is_muted)
	return is_muted


func _on_bgm_finished() -> void:
	if not is_muted and not _current_bgm_key.is_empty() and _bgm_player.stream != null:
		_bgm_player.play()
