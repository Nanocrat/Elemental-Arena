extends Node
## The synthesised sounds (tools/audio) replace the placeholders, the music loops with its intensity
## layer in step, and the master bus is limited.

const TAKES: Dictionary = {
	"air_dash": 3, "air_impact": 4, "air_pop": 2, "air_ultimate": 1, "blade_ring": 4, "boulder_impact":
	3, "countdown_beep": 1, "cyclone_loop": 1, "defeat": 1, "double_jump": 2, "earth_rumble": 2,
	"earth_ultimate": 1, "electric_loop": 1, "fight_go": 1, "fire_breath": 3, "fire_breath_loop": 1,
	"fire_burst": 5, "fire_crucible": 1, "fire_dash": 4, "fire_impact": 4, "fire_kindle": 1,
	"fire_kindle_burst": 2, "fire_loop": 1, "fire_meteor": 2, "fire_meteor_impact": 2, "fire_orb": 3,
	"fire_orb_charge": 2, "fire_ultimate": 1, "fire_vent": 2, "footstep": 6, "geyser": 2, "hit_heavy":
	4, "hit_light": 5, "ice_cast": 3, "ice_freeze": 2, "ice_shatter": 3, "ice_skate_loop": 1, "jump": 3,
	"ko_sting": 1, "land": 4, "levitate_loop": 1, "lightning_blink": 3, "lightning_ultimate": 1,
	"metal_impact": 5, "nova": 3, "overheat": 1, "rock_crack": 5, "shadow_burst": 2, "shadow_cast": 3,
	"shadow_grasp": 2, "shadow_impact": 4, "shadow_slash": 4, "shadow_ultimate": 1, "shadow_whoosh": 3,
	"steel_chain": 2, "steel_swing": 4, "steel_ultimate": 1, "stone_slide": 3, "thunder": 3, "ui_click":
	1, "ui_hover": 1, "victory": 1, "wall_rise": 2, "water_heal": 1, "water_impact": 4, "water_splash":
	4, "water_ultimate": 1, "water_wave": 2, "whip_crack": 4, "whoosh": 5, "wind_gust": 5, "zap": 5}
var _failures: int = 0

func _ready() -> void:
	for sound: String in TAKES:
		var takes: Array = Sfx._library.get(sound, [])
		var ours := takes.filter(func(take: AudioStream) -> bool: return take.resource_path.begins_with("res://assets/audio/sfx/"))
		_check(takes.size() == int(TAKES[sound]) and ours.size() == takes.size(), "%s has its %d new takes" % [sound, TAKES[sound]])
	_check(AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter, "the master bus is limited")
	Sound.music("menu")
	_check(Sfx._music.playing and (Sfx._music.stream as AudioStreamOggVorbis).loop, "the menu theme plays and loops")
	Sound.music("battle")
	var layers := Sfx._music.stream as AudioStreamSynchronized
	_check(Sfx._music.playing and layers != null and layers.stream_count == 2, "the battle track plays with its intensity layer")
	if layers != null:
		_check(is_equal_approx(layers.get_sync_stream(0).get_length(), layers.get_sync_stream(1).get_length()), "both layers are the same length")
		_check(layers.get_sync_stream_volume(1) <= -59.0, "the layer starts silent")
		Sound.music_intensity(1.0, 0.0)
		_check(absf(layers.get_sync_stream_volume(1)) < 0.1, "and comes in on the last round")
		Sound.music_intensity(0.0, 0.0)
		_check(layers.get_sync_stream_volume(1) <= -59.0, "and goes again")
	_test_names_used()
	print("audio test %s" % ("passed." if _failures == 0 else "FAILED (%d)" % _failures))
	get_tree().quit(mini(_failures, 1))

## Every sound named in an ability, an effect scene or a Sound.play/loop call has a file.
func _test_names_used() -> void:
	var literal := RegEx.create_from_string("&\"([a-z0-9_]+)\"")
	var named := RegEx.create_from_string("(?m)^\\w*_sound = &\"([a-z0-9_]+)\"")
	var missing: Array[String] = []
	var seen: int = 0
	for folder: String in ["res://scripts", "res://scenes", "res://resources"]:
		for path in _files(folder):
			var text := FileAccess.get_file_as_string(path)
			var found: Array[RegExMatch] = []
			if path.ends_with(".gd"):
				if path.contains("/tests/"):
					continue
				for line in text.split("\n"):
					# The element ids in the air dodge's table are keys, not sounds.
					var at := maxi(line.find("Sound.play("), line.find("Sound.loop("))
					if at >= 0 and not line.contains(".get(element_id"):
						found.append_array(literal.search_all(line.substr(at)))
			else:
				found = named.search_all(text)
			for each in found:
				seen += 1
				if not Sfx.has_sound(StringName(each.get_string(1))):
					missing.append("%s in %s" % [each.get_string(1), path.get_file()])
	for element: String in ["fire", "water", "earth", "air", "lightning", "shadow", "steel"]:
		if not Sfx.has_sound(StringName(element + "_ultimate")):
			missing.append(element + "_ultimate")
	_check(seen > 100 and missing.is_empty(), "all %d sound names used have a file %s" % [seen, missing])

func _files(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() in ["gd", "tscn", "tres"]:
			found.append(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		found.append_array(_files(folder.path_join(inner)))
	return found

func _check(condition: bool, label: String) -> void:
	print(("ok   " if condition else "FAIL ") + label)
	if not condition:
		_failures += 1
