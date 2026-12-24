extends "res://tools/map_capture/map_capture.gd"
## map_capture with a chosen fighter, to see whether dark outfits read on the floor: add --element=5 (Shadow).

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--element="):
			MatchSettings.player_element = int(arg.get_slice("=", 1))
			MatchSettings.rival_element = MatchSettings.player_element
	super()
