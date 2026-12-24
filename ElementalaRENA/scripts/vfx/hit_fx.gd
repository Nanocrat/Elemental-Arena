class_name HitFx
extends RefCounted
## Every landed hit's impact (VFX revamp part 1): the shared tier (white shard-star flash, streak
## sparks along the hit, dark debris; heavy hits add a shock ring, toon smoke and a light) plus the
## attacker's element accent (resources/vfx/<element>/hit_accent.tres). Sized by hit strength.

const TIER_IDS: Array[String] = ["shared/hit_light", "shared/hit_medium", "shared/hit_heavy", "shared/hit_ultimate"]
const TIER_SIZE: Array[float] = [0.8, 1.0, 1.15, 1.35]
## Impacts burst at chest height above the hit fighter's feet.
const CHEST_HEIGHT: float = 1.0

## Loads every impact recipe and the mesh library up front (ArenaMatch start), so the first
## hit of a match doesn't hitch on loading.
static func warm() -> void:
	VfxSpawner.mesh(&"Quad_Card")
	for id in TIER_IDS:
		VfxSpawner.load_recipe(id)
	for element in MatchSettings.ELEMENT_IDS:
		VfxSpawner.load_recipe("%s/hit_accent" % element)

## 0 light (< 8), 1 medium (< 14), 2 heavy (< 30), 3 ultimate-size (>= 30).
static func tier_of(amount: float) -> int:
	if amount < 8.0:
		return 0
	if amount < 14.0:
		return 1
	if amount < 30.0:
		return 2
	return 3

## Plays the impact for a hit of `amount` from `element_id` on a fighter standing at `position`;
## shards fly along `direction` (the hit's push; any length).
static func play(element_id: StringName, position: Vector3, amount: float, direction: Vector3 = Vector3.ZERO) -> void:
	var tier := tier_of(amount)
	var at := position + Vector3.UP * CHEST_HEIGHT
	var flat := Vector3(direction.x, 0.0, direction.z)
	var heading := flat.normalized() if not flat.is_zero_approx() else Vector3.FORWARD
	VfxSpawner.play_at(TIER_IDS[tier], at, TIER_SIZE[tier], heading)
	VfxSpawner.play_at("%s/hit_accent" % element_id, at, TIER_SIZE[tier], heading)
