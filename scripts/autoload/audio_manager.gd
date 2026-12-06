extends Node

## Layered dynamic music & Sakurai-prioritized pooled SFX manager.
## Lane L4 enriches this with full synthesized/authored underworld audio assets & buses.

const SFX_POOL_SIZE: int = 20

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _music_a: AudioStreamPlayer = null
var _music_b: AudioStreamPlayer = null
var _active_music_state: String = ""
var _streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i: int in range(SFX_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SfxPool_%d" % i
		add_child(player)
		_sfx_players.append(player)
	_music_a = AudioStreamPlayer.new()
	_music_a.name = "MusicPlayerA"
	add_child(_music_a)
	_music_b = AudioStreamPlayer.new()
	_music_b.name = "MusicPlayerB"
	add_child(_music_b)
	_scan_audio_assets()
	EventBus.sfx_requested.connect(_on_sfx_requested)
	EventBus.music_state_requested.connect(set_music_state)


func _scan_audio_assets() -> void:
	_load_dir_into("res://assets/audio/sfx", _streams)
	_load_dir_into("res://assets/audio/music", _music_streams)


func _load_dir_into(dir_path: String, target: Dictionary) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and (file_name.ends_with(".wav") or file_name.ends_with(".ogg")):
			var key: String = file_name.get_basename()
			var stream: AudioStream = load(dir_path + "/" + file_name) as AudioStream
			if stream != null:
				target[key] = stream
		file_name = dir.get_next()
	dir.list_dir_end()


func reload_audio_assets() -> void:
	_streams.clear()
	_music_streams.clear()
	_scan_audio_assets()


func play_sfx(sfx_id: String, pitch_jitter: float = 0.08, volume_db: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _streams.has(sfx_id):
		return
	var player: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stream = _streams[sfx_id] as AudioStream
	player.pitch_scale = clampf(1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter), 0.65, 1.5)
	player.volume_db = volume_db
	player.play()


func set_music_state(state_id: String) -> void:
	var mapped: String = "hub" if state_id == "title" else state_id
	if mapped == _active_music_state:
		return
	_active_music_state = mapped
	if DisplayServer.get_name() == "headless":
		return
	if not _music_streams.has(mapped):
		return
	var target_stream: AudioStream = _music_streams[mapped] as AudioStream
	if _music_a.playing:
		_music_b.stream = target_stream
		_music_b.volume_db = -30.0
		_music_b.play()
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(_music_a, "volume_db", -36.0, 0.7)
		tw.tween_property(_music_b, "volume_db", -6.0, 0.7)
		tw.chain().tween_callback(func() -> void:
			_music_a.stop()
			var swap: AudioStreamPlayer = _music_a
			_music_a = _music_b
			_music_b = swap
		)
	else:
		_music_a.stream = target_stream
		_music_a.volume_db = -6.0
		_music_a.play()


func _on_sfx_requested(sfx_id: String, _world_pos: Vector2, pitch_jitter: float) -> void:
	play_sfx(sfx_id, pitch_jitter)
