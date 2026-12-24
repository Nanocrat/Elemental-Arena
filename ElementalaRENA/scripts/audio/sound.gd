class_name Sound
extends RefCounted
## One-line access to the Sfx autoload that degrades to silence if it's missing.

static func _sfx() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Sfx") if tree != null else null

static func play(sound: StringName, position: Variant = null, volume_db: float = 0.0, pitch_variation: float = 0.08) -> void:
	if sound.is_empty():
		return
	var sfx := _sfx()
	if sfx != null:
		sfx.call("play", sound, position, volume_db, pitch_variation)

## At exactly this pitch (a string of blows climbing).
static func play_at_pitch(sound: StringName, position: Variant, volume_db: float, pitch: float) -> void:
	var sfx := _sfx()
	if sfx != null:
		sfx.call("play", sound, position, volume_db, 0.0, pitch)

static func loop(sound: StringName, parent: Node3D, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	var sfx := _sfx()
	return sfx.call("play_loop", sound, parent, volume_db) as AudioStreamPlayer3D if sfx != null else null

static func stop(player: AudioStreamPlayer3D, fade: float = 0.15) -> void:
	var sfx := _sfx()
	if sfx != null:
		sfx.call("stop_loop", player, fade)

static func music(track: String) -> void:
	var sfx := _sfx()
	if sfx != null:
		sfx.call("play_music", track)

## Fades the music's intensity layer in (1) or out (0); no effect if the track has none.
static func music_intensity(amount: float, fade: float = 1.5) -> void:
	var sfx := _sfx()
	if sfx != null:
		sfx.call("set_music_intensity", amount, fade)
