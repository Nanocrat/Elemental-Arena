class_name InkMotion
extends RefCounted
## How things come and go in the menus. Everything uses the same easing and runs in real time.

const SECONDS: float = 0.42
## Between one item of a group and the next.
const BETWEEN: float = 0.035

## `item` drifts in from `from` px beside its place. Items in a container only fade: it owns their place.
static func arrive(item: Control, delay: float = 0.0, from: Vector2 = Vector2(-26.0, 0.0), seconds: float = SECONDS) -> void:
	var tween := _fresh(item)
	item.modulate.a = 0.0
	tween.tween_property(item, "modulate:a", 1.0, seconds * 0.7).set_delay(delay)
	if item.get_parent() is Container:
		return
	# Offsets are kept once, so arriving again halfway through never moves its place.
	if not item.has_meta(&"ink_home"):
		item.set_meta(&"ink_home", Vector4(item.offset_left, item.offset_top, item.offset_right, item.offset_bottom))
	var home: Vector4 = item.get_meta(&"ink_home")
	var move := func(left: float) -> void:
		item.offset_left = home.x + from.x * left
		item.offset_top = home.y + from.y * left
		item.offset_right = home.z + from.x * left
		item.offset_bottom = home.w + from.y * left
	move.call(1.0)
	tween.tween_method(move, 1.0, 0.0, seconds).set_delay(delay).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

## One after another.
static func arrive_all(items: Array, delay: float = 0.0, from: Vector2 = Vector2(-26.0, 0.0)) -> void:
	for index in range(items.size()):
		arrive(items[index] as Control, delay + index * BETWEEN, from)

## Forget an item's place after moving it on purpose.
static func moved(item: Control) -> void:
	item.remove_meta(&"ink_home")

static func _fresh(item: Control) -> Tween:
	var old: Variant = item.get_meta(&"ink_tween") if item.has_meta(&"ink_tween") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var tween := item.create_tween().set_ignore_time_scale(true).set_parallel(true)
	item.set_meta(&"ink_tween", tween)
	return tween
