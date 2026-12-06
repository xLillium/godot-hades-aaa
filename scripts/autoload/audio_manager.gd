extends Node

const SFX_POOL_SIZE := 20
const PRIORITY := {
	"enemy_death": 4, "boss_phase": 4, "death_defiance": 4, "hit_crit": 4,
	"wall_slam": 3, "hit_light": 3, "hit_heavy": 3, "player_hurt": 3, "deflect_chime": 3,
	"cast_fire": 2, "special_throw": 2, "dash_whoosh": 2, "call_wrath": 2, "lightning_chain": 2,
	"footstep": 0, "ambient": 0
}
const HAPTICS := {
	"light": Vector2(0.22, 0.08), "dash": Vector2(0.27, 0.12),
	"heavy": Vector2(0.38, 0.32), "wall_slam": Vector2(0.48, 0.54),
	"finisher": Vector2(0.60, 0.56), "crit": Vector2(0.7, 0.60),
	"kill": Vector2(0.74, 0.72), "hurt": Vector2(0.32, 0.48)
}

var _sfx_players: Array[AudioStreamPlayer] = []
var _voice_priorities := PackedInt32Array()
var _voice_started := PackedInt64Array()
var _last_cue: Dictionary = {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _lead: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _active_music_state: String = ""
var _streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _filter: AudioEffectLowPassFilter
var _duck_bus: int
var _combat_intensity: float = 0.0
var _target_intensity: float = 0.0
var _dialogue: bool = false
var _impact_duck: float = 0.0
var _duck_db: float = 0.0
var _silent: bool
var _joypad: int = -1
var _rumble_until: int = 0
var _rumble_strength: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_silent = DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy"
	_rng.randomize()
	_refresh_joypad()
	Input.joy_connection_changed.connect(_joypad_changed)
	_duck_bus = _bus("MusicDuck", "Master")
	_bus("Music", "MusicDuck")
	_bus("SFX", "Master")
	_bus("Ambience", "Master")
	_bus("UI", "Master")
	var master := AudioServer.get_bus_index("Master")
	var limited := false
	for i: int in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			limited = true
	if not limited:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(master, limiter)
	_filter = AudioEffectLowPassFilter.new()
	_filter.cutoff_hz = 9000.0
	AudioServer.add_bus_effect(_duck_bus, _filter)
	_voice_priorities.resize(SFX_POOL_SIZE)
	_voice_started.resize(SFX_POOL_SIZE)
	for i: int in SFX_POOL_SIZE:
		_sfx_players.append(_player("SfxPool_%d" % i, "SFX"))
	_music_a = _player("MusicPlayerA", "Music")
	_music_b = _player("MusicPlayerB", "Music")
	_ambient = _player("BiomeBed", "Ambience")
	if not _silent:
		_ambient.stream = _wind_loop()
		_ambient.volume_db = -24.0
		_ambient.play()
	_scan_audio_assets()
	EventBus.sfx_requested.connect(_on_sfx_requested)
	EventBus.music_state_requested.connect(set_music_state)
	EventBus.dialogue_requested.connect(_on_dialogue)
	EventBus.dialogue_finished.connect(_on_dialogue_finished)


func _bus(bus_name: StringName, send: StringName) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, send)
	return idx


func _player(label: String, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = label
	player.bus = bus
	add_child(player)
	return player


## A seamless four-second low wind chord. Baked once; the mixer loops the PCM.
func _wind_loop() -> AudioStreamWAV:
	const RATE := 11025
	const SAMPLES := RATE * 4
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	for i: int in SAMPLES:
		var t := TAU * float(i) / float(SAMPLES)
		var drift := 0.57 + 0.12 * sin(t) + 0.08 * cos(3.0 * t)
		var tone := sin(220.0 * t + sin(t)) + 0.37 * sin(331.0 * t + 2.0 * sin(t * 3.0))
		tone += 0.17 * sin(439.0 * t + 4.0 * sin(2.0 * t))
		data.encode_s16(i * 2, roundi(tone * drift * 12500.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	stream.loop_end = SAMPLES
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return stream


func set_ambience(biome: String) -> void:
	match biome:
		"hub": _ambient.pitch_scale = 0.82
		"asphodel": _ambient.pitch_scale = 1.18
		"fury", "sanctum": _ambient.pitch_scale = 0.69
		_: _ambient.pitch_scale = 1.0


func _scan_audio_assets() -> void:
	_load_dir_into("res://assets/audio/sfx", _streams)
	_load_dir_into("res://assets/audio/music", _music_streams)


func _load_dir_into(dir_path: String, target: Dictionary) -> void:
	for file_name: String in ResourceLoader.list_directory(dir_path):
		if file_name.ends_with(".wav") or file_name.ends_with(".ogg"):
			var stream := load(dir_path.path_join(file_name)) as AudioStream
			if stream != null:
				target[file_name.get_basename()] = stream


func reload_audio_assets() -> void:
	_streams.clear()
	_music_streams.clear()
	_scan_audio_assets()


func play_sfx(sfx_id: String, pitch_jitter: float = 0.06, volume_db: float = 0.0) -> void:
	if _silent or not _streams.has(sfx_id):
		return
	var priority := int(PRIORITY.get(sfx_id, 1))
	var now := Time.get_ticks_usec()
	var cooldown := 55000 - priority * 5000
	if _last_cue.has(sfx_id) and now - int(_last_cue[sfx_id]) < cooldown:
		return
	var stream := _streams[sfx_id] as AudioStream
	var slot := _voice_slot(stream, priority)
	if slot < 0:
		return
	_last_cue[sfx_id] = now
	_voice_started[slot] = now
	_voice_priorities[slot] = priority
	var voice := _sfx_players[slot]
	voice.stop()
	voice.stream = stream
	voice.bus = &"UI" if sfx_id.begins_with("ui_") else &"SFX"
	var jitter := clampf(pitch_jitter, 0.0, 0.06)
	voice.pitch_scale = 1.0 + _rng.randf_range(-jitter, jitter)
	voice.volume_db = volume_db - 5.0 + _rng.randf_range(-1.5, 1.5)
	voice.play()
	if priority >= 4 or sfx_id == "wall_slam":
		_impact_duck = 0.19


func _voice_slot(stream: AudioStream, priority: int) -> int:
	var free := -1
	var steal := -1
	var copies := 0
	for i: int in _sfx_players.size():
		var voice := _sfx_players[i]
		if not voice.playing:
			if free < 0:
				free = i
			continue
		if voice.stream == stream:
			copies += 1
		if _voice_priorities[i] > priority:
			continue
		if steal < 0 or _voice_priorities[i] < _voice_priorities[steal] or (
				_voice_priorities[i] == _voice_priorities[steal] and _voice_started[i] < _voice_started[steal]):
			steal = i
	if copies >= 3:
		return -1
	return free if free >= 0 else steal


func set_music_state(state_id: String) -> void:
	var mapped := "hub" if state_id == "title" else state_id
	if mapped == _active_music_state or not _music_streams.has(mapped):
		return
	_active_music_state = mapped
	if _silent:
		return
	var track := _music_streams[mapped] as AudioStream
	if _music_a.playing and _music_a.stream == track:
		_lead = _music_a
	elif _music_b.playing and _music_b.stream == track:
		_lead = _music_b
	else:
		if not _music_a.playing or (_music_b.playing and _music_a.volume_linear <= _music_b.volume_linear):
			_lead = _music_a
		else:
			_lead = _music_b
		_lead.stream = track
		_lead.volume_linear = 0.0
		_lead.play()


func set_combat_intensity(intensity: float) -> void:
	_target_intensity = clampf(intensity, 0.0, 1.0)


func _process(dt: float) -> void:
	_combat_intensity = lerpf(_combat_intensity, _target_intensity, 1.0 - exp(-2.8 * dt))
	if _silent:
		return
	_filter.cutoff_hz = lerpf(9000.0, 20000.0, _combat_intensity)
	_impact_duck = maxf(0.0, _impact_duck - dt)
	var target_db := -6.0 if _dialogue else -3.5 * smoothstep(0.0, 0.09, _impact_duck)
	_duck_db = lerpf(_duck_db, target_db, 1.0 - exp(-dt * (55.0 if target_db < _duck_db else 6.0)))
	AudioServer.set_bus_volume_db(_duck_bus, _duck_db)
	var level := lerpf(0.43, 0.57, _combat_intensity)
	_fade_deck(_music_a, level, dt)
	_fade_deck(_music_b, level, dt)


func _fade_deck(deck: AudioStreamPlayer, level: float, dt: float) -> void:
	if deck.playing:
		deck.volume_linear = move_toward(deck.volume_linear, level if deck == _lead else 0.0, dt * 0.72)
		if deck != _lead and deck.volume_linear <= 0.0001:
			deck.stop()


func trigger_haptic(tier: String, duration: float = 0.08) -> void:
	if _joypad < 0 or duration <= 0.0:
		return
	var motors: Vector2 = HAPTICS.get(tier, HAPTICS.light)
	var now := Time.get_ticks_usec()
	if now < _rumble_until and motors.y < _rumble_strength:
		return
	_rumble_until = now + roundi(duration * 1000000.0)
	_rumble_strength = motors.y
	Input.start_joy_vibration(_joypad, motors.x, motors.y, duration)


func _joypad_changed(_device: int, _connected: bool) -> void:
	_refresh_joypad()


func _refresh_joypad() -> void:
	var pads := Input.get_connected_joypads()
	_joypad = -1 if pads.is_empty() else pads[0]
	_rumble_until = 0


func get_audio_telemetry() -> Dictionary:
	return {"custom_bus_count": AudioServer.bus_count - 1, "priority_voice_limiting": true,
		"adaptive_intensity": _combat_intensity, "haptics_enabled": true}


func _on_dialogue(_id: String, _speaker: String, _text: String, _portrait: String, _accent: Color, _lines: Array) -> void:
	_dialogue = true


func _on_dialogue_finished(_id: String) -> void:
	_dialogue = false


func _on_sfx_requested(sfx_id: String, _world_pos: Vector2, pitch_jitter: float) -> void:
	play_sfx(sfx_id, pitch_jitter)
