"""The duel moves' clips (D88): catch and return, reeling, the chase, and each element's heavy, launcher,
falling slam and Final Stroke. Run by build_bending_anims.py inside its own namespace, so it uses the same
pose vocabulary (drive, lean, twist, point, guard...). Every strike goes from the ground up: a sink into the
back leg, the hips, then the shoulders and last the hands, and holds its end a moment for weight.
"""


def arm(s, upper, lower, hand=None):
    """Arm on side s: where the upper arm and the forearm point (and the hand, else it follows)."""
    sfx = "r" if s > 0 else "l"
    point(f"upperarm_{sfx}", upper.normalized())
    point(f"lowerarm_{sfx}", lower.normalized())
    point(f"hand_{sfx}", (hand or lower).normalized())


def leg(s, thigh, calf, foot=None):
    sfx = "r" if s > 0 else "l"
    point(f"thigh_{sfx}", thigh.normalized())
    point(f"calf_{sfx}", calf.normalized())
    if foot:
        point(f"foot_{sfx}", foot.normalized())


def head(pitch=0.0, turn=0.0):
    rotate("neck_01", (1, 0, 0), pitch * 0.5)
    rotate("Head", (1, 0, 0), pitch * 0.5)
    rotate("Head", (0, 0, 1), turn)


R, L = side_vec(1), side_vec(-1)


# ---------------------------------------------------------------- everyone

def ward(open_up=0.0):
    """Both palms up in front, the right one leading: soft arms that can give way."""
    def pose():
        drive(0.13, 0.42, -0.04, -10, 4)
        twist(-6); lean(4)
        arm(1, n(F * 0.85, D * 0.2, R * (0.1 + open_up)), n(F * 0.55, U * 0.85, L * 0.1), n(U, F * 0.35))
        arm(-1, n(F * 0.65, D * 0.65, L * (0.2 + open_up)), n(F * 0.9, U * 0.2, R * 0.35), n(F * 0.8, U * 0.7))
    return pose


def catch_ready():
    return [(0.0, stand_ready), (0.07, ward()), (0.26, ward(0.08)), (0.52, stand_ready)]


def catch_turn():
    """The blow is led past: the right arm draws a circle outward, the hips turn with it, the left palm answers."""
    def lead():
        drive(0.17, 0.46, -0.09, -34, 0)
        twist(-26); lean(-2); head(0, 34)
        arm(1, n(R * 0.85, B * 0.25, U * 0.1), n(R * 0.5, U * 0.8, B * 0.25), n(R, U * 0.4))
        arm(-1, n(F * 0.8, D * 0.35, R * 0.25), n(R * 0.6, F * 0.6, U * 0.35))
    def answer():
        drive(0.15, 0.58, 0.1, 18, 20)
        twist(16); lean(8); head(0, -18)
        arm(1, n(R * 0.7, B * 0.6, D * 0.2), n(R * 0.7, D * 0.4, B * 0.2))
        arm(-1, n(F, U * 0.02), n(F, U * 0.06), n(F * 0.4, U))
    return [(0.0, ward()), (0.08, lead), (0.2, answer), (0.32, answer), (0.62, stand_ready)]


def cradle(turn=0.0):
    """The caught shot turns between the palms at the right hip."""
    def pose():
        drive(0.1, 0.36, -0.05, -18 - turn * 0.3, 0)
        twist(-20 - turn); lean(4); head(0, 30)
        arm(1, n(D * 0.5, B * 0.55, R * 0.5), n(F * 0.8, U * 0.3, L * 0.15), n(F * 0.4, U * 0.9))
        arm(-1, n(F * 0.5, D * 0.65, R * 0.35), n(R * 0.85, F * 0.35, D * 0.1), n(R * 0.7, D * 0.6))
    return pose


def catch_hold():
    return [(0.0, ward()), (0.1, cradle(6)), (0.5, cradle(0)), (1.0, cradle(5)), (1.5, cradle(0)), (2.05, stand_ready)]


def return_throw():
    def wind():
        drive(0.18, 0.52, -0.12, -40, 0)
        twist(-34); lean(-4); head(0, 52)
        arm(1, n(B * 0.7, R * 0.6, U * 0.05), n(B * 0.2, R * 0.5, U * 0.8), n(B * 0.4, U))
        arm(-1, n(F * 0.95, U * 0.1), n(F, U * 0.15), n(F, U * 0.5))
    def hurl(more):
        def pose():
            drive(0.17 + more * 0.04, 0.74, 0.16, 30 + more * 8, 34)
            twist(32 + more * 8); lean(14 + more * 8); head(-6, -34)
            arm(1, n(F, L * (0.05 + more * 0.25), D * more * 0.3), n(F, L * (0.05 + more * 0.3), D * more * 0.35), n(F, U * 0.4))
            arm(-1, n(B * 0.75, L * 0.5, D * 0.4), n(B * 0.2, L * 0.6, D * 0.5))
        return pose
    return [(0.0, cradle(6)), (0.09, wind), (0.19, hurl(0)), (0.32, hurl(1)), (0.66, stand_ready)]


def rebound():
    """Turned aside: the striking arm is flung high, the chest torn open, a scramble back onto the feet."""
    def flung():
        drive(0.05, 0.4, -0.16, 26, 0)
        twist(30); lean(-22); head(-16, -14)
        arm(1, n(R * 0.55, U * 0.8, B * 0.4), n(U * 0.7, B * 0.6, R * 0.3))
        arm(-1, n(L * 0.9, D * 0.1, B * 0.35), n(L * 0.7, U * 0.5))
    def scramble():
        drive(0.2, 0.5, -0.1, 8, 0)
        twist(6); lean(20); head(14, 0)
        arm(1, n(R * 0.7, D * 0.6, F * 0.2), n(D * 0.6, F * 0.6, R * 0.3))
        arm(-1, n(L * 0.75, D * 0.45, B * 0.2), n(D * 0.7, L * 0.4, F * 0.3))
    return [(0.0, flung), (0.1, flung), (0.34, scramble), (0.62, stand_ready)]


def reel():
    """Balance broken: knocked off his centre, he sways over loose knees, arms hanging, and only just stays up."""
    def snap():
        drive(0.04, 0.3, -0.16, -10, 0)
        twist(-12); lean(-26); head(-26, 10)
        for s in (1, -1):
            arm(s, n(side_vec(s) * 0.8, U * 0.15, F * 0.35), n(side_vec(s) * 0.4, U * 0.7, F * 0.3))
    def sway(s, depth, fold):
        def pose():
            shift("pelvis", side_vec(s) * 0.12)
            drive(depth, 0.3, 0.03, 10 * s, 0)
            lean(fold); side_tilt(15 * s); twist(12 * s); head(26, 12 * s)
            arm(s, n(D, side_vec(s) * 0.55, F * 0.25), n(D, side_vec(s) * 0.2, F * 0.3))
            arm(-s, n(D * 0.8, side_vec(-s) * 0.6, B * 0.2), n(D, F * 0.2, side_vec(-s) * 0.1))
        return pose
    return [(0.0, snap), (0.13, snap), (0.42, sway(1, 0.2, 24)), (0.85, sway(-1, 0.25, 32)), (1.28, sway(1, 0.22, 27)),
            (1.62, sway(-1, 0.14, 16)), (1.95, stand_ready)]


def chase():
    """Up after the target: a deep push, then one straight line from the back foot to the leading hand."""
    def coil():
        legs_squat(0.26); lean(24); head(-20, 0)
        for s in (1, -1):
            arm(s, n(B * 0.75, D * 0.5, side_vec(s) * 0.3), n(B * 0.5, D * 0.6))
    def arrow(more):
        def pose():
            lean(6); twist(-14 - more * 6); head(-22, 8)
            arm(-1, n(U * 0.9, F * 0.5), n(U, F * 0.35), n(U, F * 0.6))
            arm(1, n(D * 0.7, B * 0.6, R * 0.3), n(D * 0.7, B * 0.4, R * 0.1))
            leg(1, n(D, B * 0.35), n(D, B * 0.55), n(D, B * 0.5))
            leg(-1, n(F * 0.85, D * (0.35 + more * 0.3)), n(D, B * 0.45))
        return pose
    def poised():
        lean(4); twist(-8)
        guard(1); guard(-1)
        leg(1, n(D, F * 0.35), n(D, B * 0.7))
        leg(-1, n(D * 0.7, F * 0.7), n(D, B * 0.4))
    return [(0.0, coil), (0.09, arrow(0)), (0.26, arrow(1)), (0.46, poised), (0.75, poised)]


# ---------------------------------------------------------------- fire: legs and fists, straight through

def fall_fire():
    """The heel is carried over the head and dropped like an axe."""
    def rise_leg():
        lean(-14); head(12, 0)
        leg(1, n(F * 0.5, U * 0.95), n(F * 0.25, U), n(U, F * 0.3))
        leg(-1, n(D * 0.8, B * 0.5), n(D * 0.4, B * 0.9))
        for s in (1, -1):
            arm(s, n(side_vec(s) * 0.85, U * 0.25, B * 0.3), n(side_vec(s) * 0.5, U * 0.8))
    def drop(more):
        def pose():
            shift("pelvis", D * (0.2 + 0.12 * more))
            lean(26 + 8 * more); head(-10, 0)
            leg(1, n(F * 0.95, D * (0.4 + 0.2 * more)), n(F * 0.7, D * 0.75), n(F, U * 0.2))
            leg(-1, n(D * 0.5, F * 0.3, L * 0.6), n(D * 0.6, B * 0.8))
            for s in (1, -1):
                arm(s, n(side_vec(s) * 0.6, B * 0.75, D * 0.1), n(side_vec(s) * 0.4, B * 0.5, D * 0.6))
        return pose
    return [(0.0, rise_leg), (0.15, rise_leg), (0.26, drop(0)), (0.42, drop(1)), (0.8, stand_ready)]


# ---------------------------------------------------------------- water: circles that never stop

def hvy_water():
    """The wave: the arms draw the water round behind the right hip, the weight rolls forward and it breaks."""
    def draw():
        drive(0.12, 0.44, -0.06, -14, 0)
        twist(-16); lean(6); head(0, 16)
        arm(1, n(R * 0.7, D * 0.5, F * 0.3), n(R * 0.5, D * 0.6, F * 0.3))
        arm(-1, n(F * 0.6, D * 0.5, R * 0.35), n(R * 0.7, D * 0.35, F * 0.4))
    def gather():
        drive(0.2, 0.56, -0.17, -42, 0)
        twist(-34); lean(-4); head(0, 60)
        arm(1, n(B * 0.75, R * 0.45, U * 0.35), n(B * 0.3, U * 0.9, R * 0.2), n(B, U * 0.4))
        arm(-1, n(R * 0.55, F * 0.5, U * 0.25), n(R * 0.8, U * 0.5, B * 0.2), n(R, U * 0.5))
    def crest():
        drive(0.12, 0.66, 0.0, -6, 14)
        twist(0); lean(-4); head(0, 6)
        for s in (1, -1):
            arm(s, n(U * 0.75, F * 0.45, side_vec(s) * 0.25), n(U * 0.8, F * 0.45, -side_vec(s) * 0.1), n(U * 0.4, B * 0.5))
    def breaks(more):
        def pose():
            drive(0.2 + more * 0.03, 0.8, 0.17, 16, 34)
            twist(10); lean(20 + more * 6); head(-14, -10)
            for s in (1, -1):
                arm(s, n(F, D * (0.1 + more * 0.12), side_vec(s) * 0.16), n(F, D * (0.05 + more * 0.1), -side_vec(s) * 0.05), n(F * 0.6, U * 0.7))
        return pose
    return [(0.0, draw), (0.17, gather), (0.27, crest), (0.36, breaks(0)), (0.52, breaks(1)), (0.95, stand_ready)]


def rise_water():
    """A scoop from the ankle to the sky, the body turning up under it."""
    def low():
        drive(0.27, 0.5, -0.04, -26, 0)
        twist(-24); lean(28); head(-10, 30)
        arm(1, n(D * 0.8, R * 0.4, B * 0.3), n(D * 0.75, B * 0.2, R * 0.2), n(F * 0.4, D))
        arm(-1, n(D * 0.7, F * 0.4, R * 0.3), n(D * 0.6, R * 0.6))
    def through():
        drive(0.12, 0.5, 0.08, 14, 16)
        twist(8); lean(2)
        arm(1, n(F * 0.95, D * 0.1), n(F * 0.8, U * 0.55), n(U, F * 0.4))
        arm(-1, n(L * 0.55, F * 0.6, D * 0.3), n(F * 0.4, U * 0.6, L * 0.4))
    def high(more):
        def pose():
            drive(-0.01, 0.4, 0.08, 26, 38)
            twist(20 + more * 8); lean(-14 - more * 3); head(-18, -20)
            arm(1, n(U, F * 0.3, L * 0.1), n(U, F * 0.1, L * more * 0.3), n(U, B * 0.4))
            arm(-1, n(L * 0.75, U * 0.35, B * 0.1), n(L * 0.5, U * 0.8), n(U, L * 0.5))
        return pose
    return [(0.0, stand_ready), (0.12, low), (0.2, through), (0.27, high(0)), (0.44, high(1)), (0.8, stand_ready)]


def fall_water():
    def above():
        lean(-16); head(8, 0)
        for s in (1, -1):
            arm(s, n(U, side_vec(s) * 0.25, B * 0.1), n(U, -side_vec(s) * 0.2), n(U, B * 0.4))
        leg(1, n(D * 0.8, B * 0.4), n(D * 0.3, B * 0.9)); leg(-1, n(F * 0.8, D * 0.4), n(D, B * 0.3))
    def pour(more):
        def pose():
            legs_squat(0.26 + more * 0.04); lean(34 + more * 4); head(-20, 0)
            for s in (1, -1):
                arm(s, n(D * 0.75, F * 0.55, side_vec(s) * (0.2 + more * 0.35)), n(D, F * 0.25, side_vec(s) * more * 0.4), n(F * 0.5, D * 0.5, side_vec(s) * 0.5))
        return pose
    return [(0.0, above), (0.15, above), (0.25, pour(0)), (0.42, pour(1)), (0.82, stand_ready)]


def fin_water():
    """Two circles wrap the enemy in water, the breath is drawn in and it turns to ice; two fingers break it."""
    def circle(angle, drop):
        def pose():
            a = math.radians(angle)
            drive(0.14 + drop, 0.46, 0.0, 16 * math.sin(a), 6)
            twist(18 * math.sin(a)); lean(4)
            arm(1, n(F * 0.7, R * (0.35 + 0.6 * math.cos(a)), U * 0.6 * math.sin(a)), n(F * 0.7, R * 0.3 * math.cos(a), U * (0.3 + 0.6 * math.sin(a))))
            arm(-1, n(F * 0.7, L * (0.35 - 0.6 * math.cos(a)), U * -0.6 * math.sin(a)), n(F * 0.7, L * -0.3 * math.cos(a), U * (0.3 - 0.6 * math.sin(a))))
        return pose
    def breath():
        drive(0.06, 0.4, -0.12, -22, 0)
        twist(-26); lean(-8); head(-4, 40)
        arm(1, n(B * 0.6, R * 0.6, D * 0.3), n(F * 0.75, U * 0.35, L * 0.2), n(F, U * 0.1))
        arm(-1, n(F, U * 0.1), n(F, U * 0.25), n(F * 0.3, U))
    def lance(more):
        def pose():
            drive(0.18 + more * 0.03, 0.86, 0.2, 32, 38)
            twist(34); lean(12); head(-4, -46)
            arm(1, n(F, U * 0.02), n(F, U * 0.02), F)
            arm(-1, n(B * 0.7, L * 0.55, U * 0.15), n(B * 0.5, L * 0.3, U * 0.6))
        return pose
    return [(0.0, circle(-90, 0.0)), (0.14, circle(0, 0.03)), (0.26, circle(90, 0.0)), (0.4, circle(200, 0.05)), (0.55, circle(300, 0.02)),
            (0.78, breath), (0.98, breath), (1.08, lance(0)), (1.38, lance(1)), (1.8, stand_ready)]


# ---------------------------------------------------------------- earth: the ground first, then the fist

def horse(depth, weight=0.0, turn=0.0):
    """A wide horse stance, square to the enemy."""
    turn_bone("pelvis", (0, 0, 1), turn)
    shift("pelvis", D * depth + F * weight)
    for sfx, s in (("l", -1), ("r", 1)):
        ankle = REST_JOINT[f"foot_{sfx}"] + side_vec(s) * (0.12 + depth * 0.75)
        place_foot(sfx, ankle, ankle + F * 0.6 + U * 0.5 + side_vec(s) * 0.45)
        set_world_rotation(f"foot_{sfx}", Quaternion((0, 0, 1), math.radians(-18 * s)) @ REST_FOOT[sfx])


def hvy_earth():
    """A stamp into a horse stance with the fists drawn, a held breath, and both go through like a ram."""
    def lifted():
        shift("pelvis", U * 0.02)
        lean(-6); head(-4, 0)
        leg(1, n(F * 0.8, D * 0.35, R * 0.4), n(D, R * 0.1))
        fist_at_hip(1); fist_at_hip(-1)
    def sunk():
        horse(0.26, -0.08)
        lean(2); head(-4, 0)
        for s in (1, -1):
            arm(s, n(B * 0.85, D * 0.35, side_vec(s) * 0.3), n(F * 0.95, D * 0.1))
    def ram(more):
        def pose():
            horse(0.3 + more * 0.02, 0.17)
            lean(16 + more * 3); head(-14, 0)
            for s in (1, -1):
                arm(s, n(F, D * 0.06, side_vec(s) * 0.12), n(F, D * 0.03, -side_vec(s) * 0.06), F)
        return pose
    return [(0.0, stand_ready), (0.13, lifted), (0.24, sunk), (0.36, sunk), (0.44, ram(0)), (0.66, ram(1)), (1.1, stand_ready)]


def rise_earth():
    """The heel wakes the stone, both forearms haul it out of the ground."""
    def dig():
        horse(0.34, 0.06)
        lean(34); head(-24, 0)
        for s in (1, -1):
            arm(s, n(D, F * 0.35, side_vec(s) * 0.2), n(D * 0.8, F * 0.5, -side_vec(s) * 0.2), n(F, D * 0.3))
    def haul():
        horse(0.18, 0.04)
        lean(6)
        for s in (1, -1):
            arm(s, n(F * 0.8, D * 0.45, side_vec(s) * 0.25), n(U * 0.7, F * 0.7))
    def tear(more):
        def pose():
            horse(0.03, 0.03)
            lean(-16 - more * 4); head(-10, 0)
            for s in (1, -1):
                arm(s, n(U * 0.8, F * 0.45, side_vec(s) * 0.45), n(U, B * more * 0.2, -side_vec(s) * 0.15), n(U, B * 0.2))
        return pose
    return [(0.0, stand_ready), (0.13, dig), (0.24, haul), (0.31, tear(0)), (0.52, tear(1)), (0.9, stand_ready)]


def fall_earth():
    def hoist():
        lean(-20); head(12, 0)
        for s in (1, -1):
            arm(s, n(U * 0.85, B * 0.35, side_vec(s) * 0.25), n(B * 0.5, U * 0.6, -side_vec(s) * 0.4))
            leg(s, n(F * 0.75, U * 0.1, side_vec(s) * 0.45), n(D * 0.6, B * 0.75))
    def crash(more):
        def pose():
            horse(0.4 + more * 0.02, 0.0)
            lean(44); head(-30, 0)
            for s in (1, -1):
                arm(s, n(D, F * 0.3, side_vec(s) * 0.12), n(D, F * 0.05, -side_vec(s) * 0.05), D)
        return pose
    return [(0.0, hoist), (0.16, hoist), (0.25, crash(0)), (0.52, crash(1)), (0.95, stand_ready)]


def fin_earth():
    """A stamp raises teeth round the enemy, two fists close the stone on him, one palm brings the mountain down."""
    def lifted():
        lean(-8)
        leg(1, n(F * 0.85, U * 0.05, R * 0.3), n(D, F * 0.05))
        for s in (1, -1):
            arm(s, n(side_vec(s) * 0.8, U * 0.35, F * 0.2), n(U * 0.9, side_vec(s) * 0.2))
    def stamp_down():
        horse(0.3, 0.02)
        lean(14); head(-12, 0)
        for s in (1, -1):
            arm(s, n(side_vec(s) * 0.85, D * 0.35, F * 0.35), n(F * 0.6, D * 0.5, side_vec(s) * 0.3))
    def spread():
        horse(0.24, -0.05)
        lean(-6); head(-4, 0)
        for s in (1, -1):
            arm(s, n(side_vec(s), B * 0.15, U * 0.05), n(side_vec(s) * 0.7, F * 0.6, U * 0.2), F)
    def close():
        horse(0.28, 0.08)
        lean(10); head(-8, 0)
        for s in (1, -1):
            arm(s, n(F * 0.85, side_vec(s) * 0.45, D * 0.05), n(-side_vec(s) * 0.85, F * 0.45), -side_vec(s))
    def palm_up():
        horse(0.06, -0.04)
        lean(-18); twist(-16); head(-16, 12)
        arm(1, n(U, R * 0.2, B * 0.15), n(U, B * 0.2), n(U, B * 0.6))
        arm(-1, n(F * 0.8, D * 0.3), n(F * 0.8, U * 0.4), n(F, U))
    def palm_down(more):
        def pose():
            horse(0.4 + more * 0.03, 0.12)
            lean(36 + more * 4); twist(14); head(-24, -8)
            arm(1, n(F * 0.7, D * 0.75), n(D * 0.85, F * 0.5), n(F, D * 0.1))
            arm(-1, n(B * 0.6, L * 0.7, U * 0.1), n(L * 0.5, U * 0.5, B * 0.4))
        return pose
    return [(0.0, stand_ready), (0.16, lifted), (0.28, stamp_down), (0.42, stamp_down), (0.56, spread), (0.68, close), (0.84, close),
            (1.02, palm_up), (1.14, palm_up), (1.24, palm_down(0)), (1.6, palm_down(1)), (2.05, stand_ready)]


# ---------------------------------------------------------------- air: the circle walks, the palm changes

def turning(angle, height, reach_r, reach_l, knee=0.0, depth=0.08):
    """One moment of a full turn: the whole body spun `angle` degrees round the standing leg."""
    def pose():
        shift("pelvis", D * depth + U * height)
        lean(4)
        arm(1, *reach_r); arm(-1, *reach_l)
        if knee > 0.0:
            leg(1, n(F * knee, D * (1.1 - knee), R * 0.2), n(D, B * 0.5 * knee))
        rotate("pelvis", (0, 0, 1), angle)
    return pose


def hvy_air():
    """One whole turn on the ball of the foot gathers the wind; both palms let it out from the middle."""
    wide_r = (n(R * 0.9, U * 0.1, F * 0.2), n(R * 0.7, F * 0.5, U * 0.2), n(F, U * 0.5))
    wide_l = (n(L * 0.7, F * 0.55, D * 0.1), n(F * 0.6, R * 0.6, U * 0.1), n(R, U * 0.3))
    def coil():
        drive(0.16, 0.36, -0.03, 34, 0)
        twist(34); lean(4)
        arm(1, n(F * 0.6, L * 0.5, D * 0.2), n(L * 0.85, U * 0.2)); arm(-1, n(L * 0.5, B * 0.6, D * 0.3), n(B * 0.3, R * 0.6, D * 0.2))
    def palms(more):
        def pose():
            rotate("pelvis", (0, 0, 1), -360)
            drive(0.15 + more * 0.02, 0.62, 0.14, 0, 26)
            lean(12 + more * 4); head(-8, 0)
            for s in (1, -1):
                arm(s, n(F, side_vec(s) * (0.1 + more * 0.12), D * 0.08), n(F, side_vec(s) * more * 0.2), n(F * 0.35, U * (1.0 if s > 0 else -1.0)))
        return pose
    return [(0.0, coil), (0.1, turning(-90, 0.02, wide_r, wide_l, 0.5)), (0.19, turning(-200, 0.03, wide_r, wide_l, 0.7)),
            (0.28, turning(-300, 0.0, wide_r, wide_l, 0.5)), (0.38, palms(0)), (0.54, palms(1)), (0.95, spun_ready(-360))]


def spun_ready(angle):
    def pose():
        rotate("pelvis", (0, 0, 1), angle)
        stand_ready()
    return pose


def rise_air():
    """A spiral up off one leg, the hand climbing the middle of it."""
    def low():
        drive(0.28, 0.4, 0.0, 24, 0)
        twist(24); lean(22); head(-14, -10)
        arm(1, n(D * 0.7, F * 0.5, L * 0.4), n(L * 0.7, D * 0.5)); arm(-1, n(L * 0.6, B * 0.5, D * 0.4), n(D * 0.6, B * 0.4))
    def screw(angle, more):
        up_r = (n(U, F * 0.2), n(U, L * 0.05), n(U, F * 0.5))
        out_l = (n(L * 0.8, D * 0.35, F * 0.1), n(L * 0.5, D * 0.6, F * 0.3), n(L, F * 0.2))
        return turning(angle, 0.05, up_r, out_l, 0.95, -0.03 * more)
    return [(0.0, stand_ready), (0.11, low), (0.2, screw(-120, 0)), (0.28, screw(-250, 1)), (0.4, screw(-360, 1)), (0.82, spun_ready(-360))]


def fall_air():
    def drill(angle):
        def pose():
            lean(10)
            for s in (1, -1):
                arm(s, n(U, side_vec(s) * 0.35), n(U, -side_vec(s) * 0.3), U)
            leg(1, n(D, F * 0.6), n(D, B * 0.9)); leg(-1, n(D, B * 0.1), n(D, B * 0.1), n(D, F * 0.3))
            rotate("pelvis", (0, 0, 1), angle)
        return pose
    def settle(more):
        def pose():
            rotate("pelvis", (0, 0, 1), -360)
            legs_squat(0.28 + more * 0.03); lean(20); head(-14, 0)
            for s in (1, -1):
                arm(s, n(side_vec(s) * 0.85, D * (0.5 - more * 0.2)), n(side_vec(s) * 0.7, D * 0.6), n(side_vec(s), U * 0.5))
        return pose
    return [(0.0, drill(0)), (0.08, drill(-130)), (0.16, drill(-260)), (0.25, settle(0)), (0.42, settle(1)), (0.85, spun_ready(-360))]


def fin_air():
    """Three palm changes walk the circle, each lifting the enemy higher; the last presses the sky down."""
    def change(s, up):
        def pose():
            drive(0.18, 0.5, 0.05, 30 * s, 14 if s > 0 else 0)
            twist(28 * s); lean(4); head(0, -30 * s)
            arm(s, n(F * 0.95, U * up, -side_vec(s) * 0.1), n(F * 0.8, U * (0.35 + up)), n(U, F * 0.5))
            arm(-s, n(F * 0.35, D * 0.6, side_vec(s) * 0.4), n(side_vec(s) * 0.7, F * 0.4, U * 0.1), n(F, side_vec(s)))
        return pose
    def sky():
        drive(-0.02, 0.36, 0.0, 0, 30)
        lean(-18); head(-22, 0)
        for s in (1, -1):
            arm(s, n(U, side_vec(s) * 0.4), n(U, -side_vec(s) * 0.15), n(U, B * 0.8))
    def press(more):
        def pose():
            drive(0.32 + more * 0.03, 0.62, 0.08, 0, 30)
            lean(28 + more * 4); head(-16, 0)
            for s in (1, -1):
                arm(s, n(F * 0.65, D * 0.7, side_vec(s) * 0.2), n(D * 0.7, F * 0.6, -side_vec(s) * 0.1), n(F, D * 0.2))
        return pose
    return [(0.0, stand_ready), (0.1, change(-1, 0.0)), (0.24, change(1, 0.1)), (0.36, change(1, 0.14)), (0.48, change(-1, 0.25)), (0.6, change(-1, 0.3)),
            (0.72, change(1, 0.45)), (0.98, sky), (1.12, sky), (1.2, press(0)), (1.5, press(1)), (1.9, stand_ready)]


# ---------------------------------------------------------------- lightning: two fingers, no wasted motion

def fall_lightning():
    def cocked():
        lean(-10); twist(-24); head(6, 20)
        arm(1, n(U * 0.9, B * 0.4, R * 0.2), n(U, B * 0.4), n(U))
        arm(-1, n(F * 0.6, D * 0.7), n(F * 0.5, D * 0.8), D)
        leg(1, n(D * 0.6, B * 0.75), n(D * 0.2, B)); leg(-1, n(F * 0.9, D * 0.2), n(D, B * 0.3))
    def pierce(more):
        def pose():
            legs_squat(0.3 + more * 0.03); lean(34); twist(22); head(-20, -14)
            arm(1, n(D, F * 0.4), n(D, F * 0.15), D)
            arm(-1, n(B * 0.75, U * 0.45, L * 0.3), n(B * 0.5, U * 0.8), n(U, B * 0.4))
        return pose
    return [(0.0, cocked), (0.15, cocked), (0.22, pierce(0)), (0.4, pierce(1)), (0.78, stand_ready)]


def fin_lightning():
    """Two fingers of each hand part the charge in slow circles; it runs up one arm, through the belly, and out."""
    def part(angle):
        def pose():
            a = math.radians(angle)
            drive(0.12, 0.4, -0.04, 10 * math.cos(a), 0)
            twist(12 * math.cos(a)); lean(2); head(2, 0)
            arm(1, n(R * (0.5 + 0.35 * math.cos(a)), F * 0.55, U * 0.65 * math.sin(a)), n(F * 0.5, U * (0.5 + 0.5 * math.sin(a)), R * 0.5 * math.cos(a)))
            arm(-1, n(L * (0.5 + 0.35 * math.cos(a)), F * 0.55, D * 0.65 * math.sin(a)), n(F * 0.5, U * (0.5 - 0.6 * math.sin(a)), L * 0.5 * math.cos(a)))
        return pose
    def draw_in():
        drive(0.2, 0.5, -0.14, -36, 0)
        twist(-34); lean(0); head(0, 58)
        arm(-1, n(F, U * 0.1), n(F, U * 0.12), F)
        arm(1, n(B * 0.75, R * 0.5, U * 0.1), n(F * 0.65, U * 0.55, L * 0.1), n(F, U * 0.2))
    def loose(more):
        def pose():
            drive(0.16 + more * 0.04, 0.8, 0.18, 30, 36)
            twist(34); lean(8); head(-2, -42)
            arm(1, n(F, U * 0.06), n(F, U * 0.08), F)
            arm(-1, n(D * 0.4, B * 0.8, L * 0.3), n(F * 0.4, D * 0.3, R * 0.2))
        return pose
    return [(0.0, part(-60)), (0.18, part(40)), (0.36, part(130)), (0.54, part(230)), (0.7, part(320)), (0.86, draw_in), (1.02, draw_in),
            (1.09, loose(0)), (1.45, loose(1)), (1.85, stand_ready)]


# ---------------------------------------------------------------- shadow: low, sudden, from below

def crouched(depth, weight, turn, fold):
    drive(depth, 0.7, weight, turn, 30)
    lean(fold)


def hvy_shadow():
    """Down on the hands like a cat, then through the enemy with both claws crossing."""
    def cat():
        crouched(0.36, -0.1, -10, 44); head(-34, 0)
        arm(1, n(B * 0.55, R * 0.7, U * 0.15), n(D * 0.7, B * 0.5, R * 0.2), n(D, B * 0.3))
        arm(-1, n(D, F * 0.45, L * 0.1), n(D, F * 0.2), n(F, D * 0.4))
    def claws(more):
        def pose():
            crouched(0.22 + more * 0.05, 0.22, 16, 20 + more * 6); head(-14, 0)
            for s in (1, -1):
                arm(s, n(F * 0.8, -side_vec(s) * (0.35 + more * 0.45), D * (0.05 + more * 0.25)),
                    n(F * (0.6 - more * 0.2), -side_vec(s) * 0.8, D * 0.2 * (1 + more)), n(-side_vec(s), D * 0.4))
        return pose
    def opened():
        crouched(0.2, 0.08, 4, 8); head(-10, 0)
        for s in (1, -1):
            arm(s, n(side_vec(s) * 0.9, U * 0.35, B * 0.15), n(U * 0.5, F * 0.55, side_vec(s) * 0.5), n(F, D * 0.3))
    return [(0.0, stand_ready), (0.14, cat), (0.24, cat), (0.31, opened), (0.38, claws(0)), (0.56, claws(1)), (0.98, stand_ready)]


def rise_shadow():
    """The back of the claw comes up out of his own shadow."""
    def sink():
        crouched(0.38, -0.02, -30, 40); twist(-20); head(-30, 26)
        arm(1, n(D * 0.9, B * 0.35, R * 0.15), n(D, B * 0.2), n(D, B * 0.5))
        arm(-1, n(F * 0.5, D * 0.7, R * 0.2), n(R * 0.6, D * 0.4, F * 0.3))
    def rip(more):
        def pose():
            drive(0.0, 0.46, 0.1, 34, 40)
            twist(30 + more * 6); lean(-16); head(-16, -26)
            arm(1, n(U * 0.85, F * 0.5, R * more * 0.25), n(U, R * more * 0.4), n(U, B * 0.7))
            arm(-1, n(L * 0.5, B * 0.7, D * 0.45), n(D * 0.6, B * 0.5, L * 0.2), n(D, B))
        return pose
    return [(0.0, stand_ready), (0.13, sink), (0.18, sink), (0.26, rip(0)), (0.44, rip(1)), (0.8, stand_ready)]


def fall_shadow():
    def spread():
        lean(20); head(-26, 0)
        for s in (1, -1):
            arm(s, n(side_vec(s) * 0.75, U * 0.6, B * 0.3), n(side_vec(s) * 0.4, U * 0.6, F * 0.4), n(D, F * 0.6))
            leg(s, n(B * 0.55, D * 0.5, side_vec(s) * 0.3), n(B * 0.9, U * 0.2))
    def land(more):
        def pose():
            legs_squat(0.4 + more * 0.02); lean(46); head(-40, 0)
            for s in (1, -1):
                arm(s, n(D * 0.9, F * 0.45, side_vec(s) * 0.25), n(D, F * 0.25, side_vec(s) * 0.05), n(F, D * 0.7))
        return pose
    return [(0.0, spread), (0.16, spread), (0.24, land(0)), (0.46, land(1)), (0.85, stand_ready)]


def fin_shadow():
    """Three cuts from three sides, too close to see, then the hand closes and the dark comes up."""
    def cut(s, high):
        def pose():
            crouched(0.2, 0.14, 34 * s, 14); twist(30 * s); head(-8, -34 * s)
            arm(s, n(F * 0.7, -side_vec(s) * 0.7, U * (0.3 if high else -0.4)), n(-side_vec(s) * 0.9, F * 0.3, U * (0.1 if high else -0.5)))
            arm(-s, n(side_vec(-s) * 0.6, B * 0.6, D * 0.2), n(side_vec(-s) * 0.3, U * 0.6, F * 0.2))
        return pose
    def away():
        drive(0.1, 0.4, -0.16, -10, 0)
        twist(-16); lean(-4); head(8, 20)
        arm(1, n(F * 0.85, D * 0.35, R * 0.1), n(F * 0.8, U * 0.35), n(U, F * 0.6))
        arm(-1, n(D, L * 0.35), n(D, F * 0.15))
    def grip(more):
        def pose():
            drive(0.04, 0.42, -0.04, -6, 0)
            twist(-8); lean(-10 - more * 3); head(6, 10)
            arm(1, n(F * 0.75, U * (0.5 + more * 0.15)), n(U * 0.9, F * 0.35), n(U, B * 0.2))
            arm(-1, n(D, L * 0.5, B * 0.15), n(D, L * 0.2, F * 0.1))
        return pose
    return [(0.0, stand_ready), (0.09, cut(-1, True)), (0.2, cut(1, True)), (0.29, cut(1, True)), (0.42, cut(-1, False)), (0.52, cut(-1, False)), (0.64, cut(1, False)),
            (0.9, away), (1.06, away), (1.14, grip(0)), (1.5, grip(1)), (1.9, stand_ready)]


# ---------------------------------------------------------------- steel: both hands on the grip, one long line

def grip(out, fore, hand):
    """Both hands on the greatsword's grip: the right one leads, the left follows a hand's width behind."""
    arm(1, n(out, R * 0.22), n(fore, L * 0.12), hand)
    arm(-1, n(out, L * 0.2, D * 0.08), n(fore, R * 0.38), hand)


def rise_steel():
    """The blade drags behind the right heel, then the legs throw it up the front."""
    def drag():
        drive(0.26, 0.56, -0.1, -40, 0)
        twist(-34); lean(22); head(-14, 56)
        arm(1, n(D * 0.75, B * 0.55, R * 0.4), n(D * 0.7, B * 0.6, R * 0.1), n(B, D * 0.6))
        arm(-1, n(D * 0.75, R * 0.55, F * 0.1), n(D * 0.5, R * 0.7, B * 0.3), n(B, D * 0.6))
    def through():
        drive(0.12, 0.6, 0.08, 6, 20)
        twist(4); lean(6)
        grip(n(F * 0.75, D * 0.65), n(F, D * 0.15), n(F, U * 0.3))
    def high(more):
        def pose():
            drive(0.0, 0.5, 0.12, 26, 40)
            twist(18 + more * 8); lean(-16 - more * 3); head(-10, -20)
            grip(n(U * 0.85, F * 0.45), n(U, F * (0.2 - more * 0.3)), n(U, B * (0.1 + more * 0.8)))
        return pose
    return [(0.0, stand_ready), (0.15, drag), (0.24, through), (0.3, high(0)), (0.5, high(1)), (0.95, stand_ready)]


def fin_steel():
    """One cut. The sword goes home to the hip, everything stops, and then it has already happened."""
    def sheathe():
        drive(0.12, 0.46, -0.08, 26, 0)
        twist(30); lean(10); head(6, -40)
        arm(1, n(D * 0.55, L * 0.75, F * 0.4), n(L * 0.75, D * 0.35, B * 0.3), n(L, B * 0.5))
        arm(-1, n(D * 0.75, B * 0.55, L * 0.3), n(D * 0.4, F * 0.6, L * 0.1), n(B * 0.8, L * 0.4))
    def still(more):
        def pose():
            drive(0.26 + more * 0.02, 0.62, -0.06, 32, 0)
            twist(36 + more * 3); lean(24); head(-8, -52)
            arm(1, n(D * 0.55, L * 0.8, F * 0.4), n(L * 0.85, D * 0.3, B * 0.35), n(L, B * 0.6))
            arm(-1, n(D * 0.75, B * 0.6, L * 0.3), n(D * 0.4, F * 0.6, L * 0.1), n(B * 0.8, L * 0.4))
        return pose
    def cut():
        drive(0.24, 0.86, 0.24, -30, 34)
        twist(-34); lean(10); head(-4, 48)
        arm(1, n(R * 0.85, F * 0.6, U * 0.12), n(R * 0.9, F * 0.45, U * 0.1), n(R, F * 0.2))
        arm(-1, n(B * 0.7, L * 0.6, D * 0.3), n(L * 0.5, B * 0.5, D * 0.5))
    def held(more):
        def pose():
            drive(0.26, 0.86, 0.24, -36, 36)
            twist(-40 - more * 3); lean(12 + more * 4); head(4, 40)
            arm(1, n(R * 0.95, B * 0.1, U * 0.15), n(R, B * (0.3 + more * 0.1), U * 0.1), n(R, B * 0.5))
            arm(-1, n(B * 0.75, L * 0.6, D * 0.35), n(L * 0.5, B * 0.5, D * 0.6))
        return pose
    return [(0.0, stand_ready), (0.18, sheathe), (0.36, still(0)), (0.74, still(1)), (0.81, cut), (0.9, held(0)), (1.4, held(1)), (1.85, stand_ready)]


MOVES.update({
    "rise_steel": rise_steel(), "fin_steel": fin_steel(),
    "catch_ready": catch_ready(), "catch_turn": catch_turn(), "catch_hold": catch_hold(), "return_throw": return_throw(),
    "rebound": rebound(), "reel": reel(), "chase": chase(),
    "fall_fire": fall_fire(),
    "hvy_water": hvy_water(), "rise_water": rise_water(), "fall_water": fall_water(), "fin_water": fin_water(),
    "hvy_earth": hvy_earth(), "rise_earth": rise_earth(), "fall_earth": fall_earth(), "fin_earth": fin_earth(),
    "hvy_air": hvy_air(), "rise_air": rise_air(), "fall_air": fall_air(), "fin_air": fin_air(),
    "fall_lightning": fall_lightning(), "fin_lightning": fin_lightning(),
    "hvy_shadow": hvy_shadow(), "rise_shadow": rise_shadow(), "fall_shadow": fall_shadow(), "fin_shadow": fin_shadow(),
})
PIVOT |= {"rise_steel", "fin_steel", "catch_ready", "catch_turn", "catch_hold", "return_throw", "rebound", "reel", "hvy_water", "rise_water", "fin_water", "hvy_earth",
          "rise_earth", "fin_earth", "fin_air", "fin_lightning", "hvy_shadow", "rise_shadow", "fin_shadow"}
UNPLANTED |= {"chase", "fall_fire", "fall_water", "fall_earth", "fall_air", "fall_lightning", "fall_shadow", "hvy_air", "rise_air"}
