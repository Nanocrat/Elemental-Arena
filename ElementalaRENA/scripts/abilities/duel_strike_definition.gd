class_name DuelStrikeDefinition
extends AbilityDefinition
## One of the moves every fighter shares in shape but not in style (D88): the heavy (hold attack), the
## rising launcher (tap, then hold), the falling slam (hold in the air) and the Final Stroke on an enemy
## whose Balance is broken. DuelStrikeExecutor runs all four from this data.

enum Kind { HEAVY, RISE, FALL, FINISHER }
## FRONT: everything along the reach ahead. AROUND: everything within the radius of the fighter.
enum Shape { FRONT, AROUND }

@export var kind: Kind = Kind.HEAVY
@export var shape: Shape = Shape.FRONT
## When each blow lands, in seconds after the press (FALL: after touching down), and what it deals.
## Only the last blow throws the target; the ones before it hold them in place.
@export var hit_times: PackedFloat32Array = PackedFloat32Array([0.3])
@export var hit_damage: PackedFloat32Array = PackedFloat32Array([16.0])
@export var reach: float = 3.2
@export var radius: float = 1.3
## Balance the last blow takes from the target.
@export var strain: float = 30.0
## The rush toward the target: how far at most, and when it starts and ends (seconds).
@export var lunge_distance: float = 2.5
@export var lunge_from: float = 0.05
@export var lunge_until: float = 0.28
## How close the rush stops to the target.
@export var stop_distance: float = 1.5
## Seconds until the fighter has the whole body back.
@export var duration: float = 0.7
@export var color: Color = Color.WHITE
## What is drawn, each {t: seconds, id: recipe, f: metres ahead, u: metres up, s: size, dir: "f" ahead,
## "u" up, "b" back (default f), socket: optional VfxSockets name}. FALL counts t from touching down.
## A looping recipe goes out after "hold" seconds (default 0.45); with a socket it follows the limb.
@export var effects: Array[Dictionary] = []
## Limbs that paint a brush stroke through the air while the blow is thrown (skeleton bone names).
@export var trail_bones: PackedStringArray = PackedStringArray()
@export var trail_width: float = 0.3
## The sound of the last blow.
@export var strike_sound: StringName = &""
@export var swing_sound: StringName = &"whoosh"
