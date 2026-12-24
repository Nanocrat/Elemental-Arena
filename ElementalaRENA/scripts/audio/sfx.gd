extends Node
## Autoload "Sfx": named sound effects with variants, 3D positioning, loops, music and volume buses.
## Files in assets/audio/sfx/ override generated placeholders with the same base name.

const GENERATED_DIR: String = "res://assets/audio/generated/"
const CUSTOM_DIR: String = "res://assets/audio/sfx/"
const MUSIC_DIR: String = "res://assets/audio/music/"
const EXTENSIONS: Array[String] = ["wav", "ogg", "mp3"]
const BUSES: Array[String] = ["Music", "SFX"]
const POOL_3D: int = 32
const POOL_2D: int = 12
## Optional second music file (battle.ogg + battle_intensity.ogg), same length, faded in by set_music_intensity.
const INTENSITY_SUFFIX: String = "_intensity"
const SILENT_DB: float = -60.0

var _library: Dictionary = {}     # base name -> Array[AudioStream]
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_2d: Array[AudioStreamPlayer] = []
var _next_3d: int = 0
var _next_2d: int = 0
var _music: AudioStreamPlayer
var _music_name: String = ""
var _music_layers: AudioStreamSynchronized   # null when the current track has no intensity file
var _intensity: float = 0.0
var _intensity_tween: Tween
var _last_played: Dictionary = {}  # base name -> msec, to avoid machine-gun stacking

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_scan(GENERATED_DIR)
	_scan(CUSTOM_DIR, true)
	for i in range(POOL_3D):
		var player := AudioStreamPlayer3D.new()
		player.bus = &"SFX"
		player.unit_size = 9.0
		player.max_distance = 80.0
		player.attenuation_filter_cutoff_hz = 9000.0
		player.attenuation_filter_db = -6.0
		add_child(player)
		_pool_3d.append(player)
	for i in range(POOL_2D):
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		add_child(player)
		_pool_2d.append(player)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	add_child(_music)
	apply_volumes()

func has_sound(sound: StringName) -> bool:
	return _library.has(String(sound))

## Plays a one-shot. With a position it's 3D; without one it's flat (UI, announcer).
func play(sound: StringName, position: Variant = null, volume_db: float = 0.0, pitch_variation: float = 0.08, pitch_scale: float = 1.0) -> void:
	var stream := _pick(sound)
	if stream == null:
		return
	# Same sound within 35 ms is merged (multi-hit ticks, overlapping effects).
	var key := String(sound)
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(key, -1000)) < 35:
		return
	_last_played[key] = now
	var pitch := pitch_scale * randf_range(1.0 - pitch_variation, 1.0 + pitch_variation)
	if position is Vector3 and get_viewport().get_camera_3d() != null:
		var player := _pool_3d[_next_3d]
		_next_3d = (_next_3d + 1) % _pool_3d.size()
		player.stream = stream
		player.global_position = position
		player.volume_db = volume_db
		player.pitch_scale = pitch
		player.play()
	else:
		var player := _pool_2d[_next_2d]
		_next_2d = (_next_2d + 1) % _pool_2d.size()
		player.stream = stream
		player.volume_db = volume_db
		player.pitch_scale = pitch
		player.play()

## Starts a looping sound that follows `parent`. Free the returned node (or call stop_loop) to stop it.
func play_loop(sound: StringName, parent: Node3D, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	var stream := _pick(sound)
	if stream == null or parent == null:
		return null
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = &"SFX"
	player.unit_size = 9.0
	player.max_distance = 80.0
	player.volume_db = volume_db
	parent.add_child(player)
	player.play()
	return player

## Fades a loop out, then frees it.
func stop_loop(player: AudioStreamPlayer3D, fade: float = 0.15) -> void:
	if player == null or not is_instance_valid(player):
		return
	var tween := player.create_tween()
	tween.tween_property(player, "volume_db", -40.0, fade)
	tween.tween_callback(player.queue_free)

## Plays music/<name>.* if present (keeps playing if it's already the current track).
func play_music(track: String, volume_db: float = -6.0) -> void:
	if track == _music_name and _music.playing:
		return
	_music_name = track
	_music_layers = null
	var stream := _find_file(MUSIC_DIR, track)
	if stream == null:
		_music.stop()
		return
	_set_looping(stream)
	_music.stream = _add_intensity_layer(stream, _find_file(MUSIC_DIR, track + INTENSITY_SUFFIX))
	_music.volume_db = volume_db
	_music.play()

## Fades the current track's intensity layer in (1) or out (0). A new track starts at 0.
## Does nothing for a track without an intensity file.
func set_music_intensity(amount: float, fade: float = 1.5) -> void:
	if _music_layers == null:
		return
	if _intensity_tween != null:
		_intensity_tween.kill()
	amount = clampf(amount, 0.0, 1.0)
	if fade <= 0.0:
		_apply_intensity(amount)
		return
	_intensity_tween = create_tween()
	_intensity_tween.tween_method(_apply_intensity, _intensity, amount, fade)

func _apply_intensity(amount: float) -> void:
	_intensity = amount
	if _music_layers != null:
		_music_layers.set_sync_stream_volume(1, maxf(linear_to_db(amount), SILENT_DB))

## Joins a track and its intensity layer into one stream that keeps them sample-aligned.
func _add_intensity_layer(base: AudioStream, layer: AudioStream) -> AudioStream:
	if _intensity_tween != null:
		_intensity_tween.kill()
	_intensity = 0.0
	if layer == null:
		return base
	_set_looping(layer)
	_music_layers = AudioStreamSynchronized.new()
	_music_layers.stream_count = 2
	_music_layers.set_sync_stream(0, base)
	_music_layers.set_sync_stream(1, layer)
	_apply_intensity(0.0)
	return _music_layers

func stop_music() -> void:
	_music_name = ""
	_music_layers = null
	_music.stop()

## Applies Master/Music/SFX volumes (0-1) from MatchSettings.
func apply_volumes() -> void:
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	if settings == null:
		return
	_set_bus_volume("Master", float(settings.get("master_volume")))
	_set_bus_volume("Music", float(settings.get("music_volume")))
	_set_bus_volume("SFX", float(settings.get("sfx_volume")))

func _set_bus_volume(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(index, linear <= 0.001)

func _ensure_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, &"Master")
	# Several big hits at once add up past full volume; the limiter keeps them from crackling.
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, limiter)

func _pick(sound: StringName) -> AudioStream:
	var variants: Array = _library.get(String(sound), [])
	if variants.is_empty():
		return null
	return variants[randi() % variants.size()]

## Groups files by base name ("hit_light_2.wav" -> "hit_light"). A custom folder replaces whole groups.
func _scan(directory: String, overrides: bool = false) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	var found: Dictionary = {}
	for file in dir.get_files():
		# Exported builds list "x.wav.import" / "x.ogg.remap" instead of the source file.
		var source := file.trim_suffix(".import").trim_suffix(".remap")
		if not EXTENSIONS.has(source.get_extension().to_lower()):
			continue
		var stream := load(directory + source) as AudioStream
		if stream == null:
			continue
		var base := _base_name(source.get_basename())
		if base.ends_with("_loop"):
			_set_looping(stream)
		if not found.has(base):
			found[base] = []
		if not (found[base] as Array).has(stream):
			(found[base] as Array).append(stream)
	for base in found.keys():
		if overrides or not _library.has(base):
			_library[base] = found[base]

func _base_name(file_base: String) -> String:
	var parts := file_base.rsplit("_", true, 1)
	if parts.size() == 2 and parts[1].is_valid_int():
		return parts[0]
	return file_base

func _find_file(directory: String, base: String) -> AudioStream:
	for extension in EXTENSIONS:
		var path := "%s%s.%s" % [directory, base, extension]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null

func _set_looping(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
