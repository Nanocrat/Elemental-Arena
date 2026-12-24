class_name RetiredKits
extends RefCounted
## The kits as they were before D90, for the suites that check shared systems (statuses, gauges, guards, reflects, placing,
## walls) through those moves, and the moves themselves, which are kept in the project but in nobody's kit.
## The new kits are checked by kit_test.

static var _kept: Array[Resource] = []

## Call before the first arena is made: everything that loads an element or its light string gets the old one.
static func use() -> void:
	for id in MatchSettings.ELEMENT_IDS:
		for pair: Array in [["%s.tres", "res://resources/elements/{0}.tres"], ["%s_basic_combo.tres", "res://resources/abilities/{0}/{0}_basic_combo.tres"]]:
			var old := load("res://scripts/tests/retired/" + String(pair[0]) % id)
			old.take_over_path(String(pair[1]).format([id]))
			_kept.append(old)
		var loadout := load("res://resources/actors/%s_loadout.tres" % id)
		loadout.set("element", load("res://resources/elements/%s.tres" % id))
		_kept.append(loadout)
