"""The signature moves' clips (D89): two for each move that has a second press. Run by build_bending_anims.py after
duel_moves.py, in the same namespace and with the same vocabulary (drive, arm, leg, twist, lean, head...).
"""


# ---------------------------------------------------------------- fire: Paper Sun

def sun_toss():
    """A ball lobbed up from the hip, the eyes following it."""
    def scoop():
        drive(0.16, 0.42, -0.06, -24, 0)
        twist(-20); lean(12); head(6, 22)
        arm(1, n(D * 0.85, B * 0.35, R * 0.3), n(D * 0.35, F * 0.8, L * 0.1), n(F, U * 0.6))
        arm(-1, n(D * 0.6, F * 0.5, L * 0.25), n(F * 0.7, R * 0.6, U * 0.1))
    def lift(more):
        def pose():
            drive(0.03 - more * 0.02, 0.42, 0.06, 12, 14)
            twist(10 + more * 6); lean(-8 - more * 3); head(-20, -8)
            arm(1, n(F * 0.8, U * (0.35 + more * 0.3)), n(F * 0.35, U * 0.95), n(U, B * 0.3))
            arm(-1, n(L * 0.7, D * 0.5, B * 0.2), n(L * 0.5, F * 0.4, D * 0.3))
        return pose
    return [(0.0, stand_ready), (0.12, scoop), (0.22, lift(0)), (0.4, lift(1)), (0.66, stand_ready)]


# ---------------------------------------------------------------- water: Moon Pool

def pool_press():
    """Both arms open like a rising moon, then the palms press the water down into the floor."""
    def open_up():
        drive(0.02, 0.36, 0.0, 0, 10)
        lean(-10); head(-10, 0)
        for s in (1, -1):
            arm(s, n(side_vec(s) * 0.7, U * 0.8), n(U, -side_vec(s) * 0.45), n(U * 0.4, -side_vec(s)))
    def press(more):
        def pose():
            legs_squat(0.32 + more * 0.03); lean(30 + more * 3); head(-14, 0)
            for s in (1, -1):
                arm(s, n(D * 0.85, F * 0.5, side_vec(s) * (0.2 + more * 0.3)), n(D, F * 0.25, side_vec(s) * more * 0.35), n(F, side_vec(s) * 0.5, D * 0.1))
        return pose
    return [(0.0, stand_ready), (0.14, open_up), (0.27, press(0)), (0.48, press(1)), (0.8, stand_ready)]


def pool_freeze():
    """The open hand closes: a fist drawn up out of the water."""
    def reach():
        drive(0.2, 0.44, 0.02, -10, 0)
        lean(22); head(-14, 6)
        arm(1, n(F * 0.8, D * 0.7), n(F * 0.6, D * 0.8), n(F, D * 0.3))
        arm(-1, n(D * 0.6, B * 0.6, L * 0.3), n(F * 0.5, D * 0.5, L * 0.2))
    def wrench(more):
        def pose():
            drive(0.04, 0.46, -0.04, 20, 18)
            twist(16 + more * 6); lean(-10 - more * 4); head(-8, -14)
            arm(1, n(F * 0.65, U * (0.5 + more * 0.25), R * 0.15), n(U, B * (0.1 + more * 0.2)), n(U))
            arm(-1, n(L * 0.7, D * 0.5, B * 0.4), n(D * 0.4, L * 0.6, B * 0.2))
        return pose
    return [(0.0, reach), (0.1, reach), (0.2, wrench(0)), (0.38, wrench(1)), (0.68, stand_ready)]


# ---------------------------------------------------------------- earth: Stone Rider

def slab_kick():
    """Off the slab: both knees up, a two-footed shove behind him, then he opens out in the air."""
    def crouch():
        legs_squat(0.32); lean(26); head(-14, 0)
        for s in (1, -1):
            arm(s, n(B * 0.8, D * 0.4, side_vec(s) * 0.4), n(B * 0.4, D * 0.7))
    def shove(more):
        def pose():
            lean(-6 - more * 6); head(-8, 0)
            for s in (1, -1):
                leg(s, n(D, F * (0.5 - more * 0.3), side_vec(s) * 0.12), n(D, F * (0.3 - more * 0.5)), n(F, D * 0.8))
                arm(s, n(U * 0.8, side_vec(s) * 0.5, F * 0.3), n(U, side_vec(s) * 0.2))
        return pose
    def float_down():
        lean(8); head(6, 0)
        leg(1, n(D * 0.7, F * 0.7), n(D, B * 0.6)); leg(-1, n(D, B * 0.2), n(D * 0.8, B * 0.7))
        for s in (1, -1):
            arm(s, n(side_vec(s) * 0.9, U * 0.1, F * 0.2), n(side_vec(s) * 0.5, F * 0.6, U * 0.1))
    return [(0.0, crouch), (0.08, crouch), (0.17, shove(0)), (0.32, shove(1)), (0.56, float_down), (0.8, float_down)]


# ---------------------------------------------------------------- air: Walk the Circle

def walk_circle():
    """Mud-wading steps on bent knees, the inside palm held to the centre of the circle, then the palm in the back."""
    def step(s, more):
        """The s foot ahead; both palms stay turned to the middle of the circle, on his left."""
        def pose():
            drive(0.2 + more * 0.03, 0.2, 0.05, 0, 0)
            twist(26); lean(14); head(0, -10)
            leg(s, n(D * 0.75, F * 0.7), n(D, B * 0.1), n(F, D * 0.1))
            leg(-s, n(D * 0.85, B * 0.35), n(D * 0.6, B * 0.75), n(D * 0.8, F * 0.5))
            arm(-1, n(L * 0.8, F * 0.45, U * 0.05), n(L * 0.75, F * 0.35, U * 0.45), n(U, L * 0.4))
            arm(1, n(F * 0.65, D * 0.45, L * 0.45), n(L * 0.9, F * 0.3, U * 0.1), n(L * 0.5, U * 0.7))
        return pose
    def plant():
        drive(0.24, 0.5, -0.1, -34, 0)
        twist(-28); lean(4); head(0, 40)
        arm(1, n(B * 0.75, R * 0.45, D * 0.3), n(F * 0.7, U * 0.45, L * 0.1), n(U, F * 0.4))
        arm(-1, n(F * 0.85, D * 0.1, R * 0.2), n(F * 0.8, U * 0.4), n(F * 0.3, U))
    def palm(more):
        def pose():
            drive(0.2 + more * 0.03, 0.8, 0.2, 28, 34)
            twist(30 + more * 6); lean(14 + more * 4); head(-6, -32)
            arm(1, n(F, L * (0.06 + more * 0.08)), n(F, U * 0.03, L * more * 0.1), n(F * 0.35, U))
            arm(-1, n(B * 0.75, L * 0.55, U * 0.1), n(B * 0.6, L * 0.5, U * 0.4), n(B, U * 0.5))
        return pose
    return [(0.0, step(1, 0)), (0.1, step(-1, 1)), (0.2, step(1, 1)), (0.3, step(-1, 1)), (0.4, step(1, 0)), (0.48, plant),
            (0.58, palm(0)), (0.78, palm(1)), (1.1, stand_ready)]


# ---------------------------------------------------------------- lightning: Closed Circuit

def circuit_plant():
    """Down and up again: two fingers touch the floor and leave a charge there."""
    def touch():
        drive(0.36, 0.5, 0.08, 10, 26)
        twist(14); lean(40); head(-24, 0)
        arm(1, n(D, F * 0.35, R * 0.1), n(D, F * 0.1), n(D, F * 0.05))
        arm(-1, n(B * 0.7, L * 0.6, U * 0.2), n(B * 0.3, L * 0.4, U * 0.8))
    return [(0.0, stand_ready), (0.11, touch), (0.18, touch), (0.42, stand_ready)]


def circuit_close():
    """He lands back on the first mark, one arm up to let the charge out."""
    def land(more):
        def pose():
            drive(0.28 - more * 0.05, 0.62, 0.0, -12, 0)
            twist(-14); lean(12 - more * 4); head(4, 12)
            arm(1, n(R * 0.3, U * 0.95, F * 0.1), n(U, L * 0.15), n(U))
            arm(-1, n(L * 0.75, D * 0.6), n(D * 0.7, L * 0.6, F * 0.2), n(D * 0.4, L))
        return pose
    return [(0.0, land(0)), (0.12, land(0)), (0.3, land(1)), (0.6, stand_ready)]


# ---------------------------------------------------------------- shadow: Shadow Stitch

def stitch_throw():
    """A needle drawn from behind the ear and thrown down the line of the arm."""
    def draw():
        drive(0.08, 0.44, -0.08, -28, 0)
        twist(-26); lean(-4); head(0, 32)
        arm(1, n(R * 0.55, U * 0.6, B * 0.35), n(U * 0.45, B * 0.6, L * 0.5), n(B, D * 0.2))
        arm(-1, n(F * 0.95, U * 0.05), n(F, U * 0.1))
    def cast(more):
        def pose():
            drive(0.14, 0.62, 0.14, 24, 26)
            twist(26 + more * 6); lean(16 + more * 4); head(-10, -26)
            arm(1, n(F, D * (0.05 + more * 0.15), L * 0.05), n(F, D * (0.05 + more * 0.2)), n(F, D * 0.15))
            arm(-1, n(B * 0.7, L * 0.55, D * 0.3), n(D * 0.4, L * 0.5, B * 0.3))
        return pose
    return [(0.0, stand_ready), (0.12, draw), (0.2, cast(0)), (0.36, cast(1)), (0.62, stand_ready)]


def stitch_pull():
    """The thread is wound round the fist and hauled in past the hip."""
    def take():
        drive(0.12, 0.56, 0.12, 16, 12)
        twist(18); lean(16); head(-8, -18)
        arm(1, n(F, D * 0.1), n(F, U * 0.05), n(F))
        arm(-1, n(F * 0.8, D * 0.45, R * 0.25), n(F * 0.85, R * 0.35), n(F))
    def haul(more):
        def pose():
            drive(0.24, 0.62, -0.18, -38, 0)
            twist(-36 - more * 6); lean(-10 - more * 4); head(-2, 46)
            arm(1, n(B * 0.85, R * 0.4, U * (0.1 + more * 0.15)), n(F * 0.4, U * 0.4, L * 0.3), n(F * 0.3, U))
            arm(-1, n(R * 0.5, F * 0.6, D * 0.3), n(R * 0.9, B * 0.2, U * 0.1), n(R))
        return pose
    return [(0.0, take), (0.08, take), (0.2, haul(0)), (0.4, haul(1)), (0.7, stand_ready)]


# ---------------------------------------------------------------- steel: Called Home

def blades_fall():
    """An open hand held to the sky, then brought down: the blades follow it."""
    def call():
        drive(0.02, 0.4, -0.03, -14, 0)
        twist(-12); lean(-10); head(-18, 10)
        arm(1, n(U, R * 0.25, F * 0.1), n(U, F * 0.1), n(U, F * 0.3))
        arm(-1, n(L * 0.5, D * 0.8), n(D * 0.7, F * 0.5), n(D * 0.4, F))
    def down(more):
        def pose():
            drive(0.2 + more * 0.02, 0.62, 0.12, 14, 22)
            twist(16); lean(18 + more * 3); head(-8, -14)
            arm(1, n(F, D * (0.35 + more * 0.15)), n(F * 0.9, D * (0.45 + more * 0.15)), n(F, U * 0.2))
            arm(-1, n(B * 0.65, L * 0.6, D * 0.35), n(D * 0.6, L * 0.4, B * 0.2))
        return pose
    return [(0.0, stand_ready), (0.14, call), (0.24, down(0)), (0.42, down(1)), (0.72, stand_ready)]


def blades_home():
    """The hand turns over and the elbow snaps back: come here."""
    def beckon():
        drive(0.08, 0.5, 0.06, 10, 8)
        twist(14); lean(8); head(-4, -14)
        arm(1, n(F, U * 0.12, R * 0.1), n(F, U * 0.1), n(F, U * 0.5))
        arm(-1, n(D * 0.6, L * 0.6, B * 0.2), n(F * 0.4, D * 0.6, L * 0.2))
    def back(more):
        def pose():
            drive(0.16, 0.56, -0.12, -26, 0)
            twist(-28 - more * 4); lean(-6); head(0, 30)
            arm(1, n(B * 0.6, R * 0.6, D * 0.2), n(F * 0.35, U * 0.75, R * 0.25), n(B * 0.3, U))
            arm(-1, n(F * 0.8, D * 0.35, L * 0.1), n(F * 0.8, U * 0.3), n(F * 0.5, U * 0.6))
        return pose
    return [(0.0, beckon), (0.07, beckon), (0.17, back(0)), (0.42, back(1)), (0.68, stand_ready)]


MOVES.update({
    "sun_toss": sun_toss(), "pool_press": pool_press(), "pool_freeze": pool_freeze(), "slab_kick": slab_kick(), "walk_circle": walk_circle(),
    "circuit_plant": circuit_plant(), "circuit_close": circuit_close(), "stitch_throw": stitch_throw(), "stitch_pull": stitch_pull(),
    "blades_fall": blades_fall(), "blades_home": blades_home(),
})
PIVOT |= {"sun_toss", "pool_press", "pool_freeze", "walk_circle", "circuit_plant", "circuit_close", "stitch_throw", "stitch_pull", "blades_fall", "blades_home"}
UNPLANTED |= {"slab_kick", "walk_circle"}
