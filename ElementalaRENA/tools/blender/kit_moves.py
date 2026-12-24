"""The second kit's clips (D90): every fighter's light string, openers, dodge, abilities and ultimate, in one short notation.
Run by build_bending_anims.py after signature_moves.py, in the same namespace.

A key is P(time, hips, tw, ln, r, l, ...):
  hips  (depth, stance length, weight forward, turn, back heel) as in drive(); + turn brings the right side forward
  tw/ln twist and lean of the spine; hd (pitch, turn) of the head; tilt to the side
  r/l   an arm as "upper|forearm|hand", each a sum of directions: F B U D, O out from the body, I across it, with weights
        ("F U.3" = forward and a little up). Left out = guard.
  rl/ll a leg as "thigh|calf|foot" (off the floor); left out = it stands
  z/y   the hips lifted / carried forward; spin [(axis, degrees)] turns the finished body (z yaw, + right side forward; x flip)
Each fighter has a body of their own: Fire boxes and kicks upright and tight, Water never stops circling, Earth sits low and
moves in blocks, Air opens wide and turns, Lightning stands tall and points, Shadow crouches and claws, Steel swings the
whole body round one long line.
"""

AXES = {"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}


def way(text, s):
    total = Vector((0, 0, 0))
    for token in text.split():
        base = {"F": F, "B": B, "U": U, "D": D, "O": side_vec(s), "I": -side_vec(s)}[token[0]]
        total = total + base * (float(token[1:]) if len(token) > 1 else 1.0)
    return total.normalized()


def limb(kind, text, s):
    parts = [way(part, s) for part in text.split("|")]
    kind(s, parts[0], parts[1] if len(parts) > 1 else parts[0], parts[2] if len(parts) > 2 else None)


def P(t, hips=(0.06, 0.36, 0.0, 0, 0), tw=0, ln=0, r=None, l=None, hd=None, rl=None, ll=None, z=0.0, y=0.0, spin=None, tilt=0):
    def pose():
        drive(*hips)
        if z or y:
            shift("pelvis", U * z + F * y)
        twist(tw)
        lean(ln)
        if tilt:
            side_tilt(tilt)
        if hd:
            head(*hd)
        for s, text in ((1, r), (-1, l)):
            if text:
                limb(arm, text, s)
            else:
                guard(s)
        for s, text in ((1, rl), (-1, ll)):
            if text:
                limb(leg, text, s)
        for axis, degrees in spin or []:
            rotate("pelvis", AXES[axis], degrees)
    return (t, pose)


def ready(t):
    return (t, stand_ready)


def yaw(degrees):
    return [("z", degrees)]


KIT = {}
AIRBORNE = set()


def clip(name, *keys, air=False):
    KIT[name] = list(keys)
    if air:
        AIRBORNE.add(name)


FIST_HIP = "D.6 B.7 O.3|F D.1"
TUCK = "D.8 F.3 O.2|U F.5 I.2"
WIDE = "O U.1|O.7 U.7"
LOOSE = "O.7 D.6 B.3|O.3 D.8 F.3"

# ================================================================ fire: short, tight, from the hips

clip("fi_l1",   # jab, cross
     ready(0.0), P(0.05, (0.1, 0.42, -0.03, 14, 0), 14, 6, TUCK, "D.6 B.4 O.3|F U.6"),
     P(0.12, (0.13, 0.5, 0.07, -14, 8), -20, 10, TUCK, "F I.12|F I.05|F"),
     P(0.18, (0.13, 0.5, 0.06, -10, 8), -14, 8, "D.7 B.5 O.4|F U.4", "F.6 D.5|F U.8"),
     P(0.25, (0.17, 0.6, 0.15, 30, 34), 32, 14, "F I.1|F I.08|F", TUCK, hd=(-4, -26)),
     P(0.33, (0.17, 0.6, 0.15, 33, 34), 35, 15, "F I.16|F I.14|F", TUCK, hd=(-4, -28)), ready(0.52))
clip("fi_l2",   # low roundhouse, shin first
     ready(0.0), P(0.09, (0.1, 0.5, 0.0, -28, 0), -20, 6, "O.6 D.5 F.3|F.4 U", "F.6 D.4|F U.5", hd=(0, 20)),
     P(0.2, (0.12, 0.3, 0.05, 48, 0), 12, -4, "D.6 B.8 O.4|D B.4", "D.3 F.7 I.3|U F.4", rl="F.75 D.5 I.2|F.8 D.35 I.5|F I.4", hd=(4, -30)),
     P(0.28, (0.12, 0.3, 0.05, 60, 0), 16, -6, "D.6 B.8 O.4|D B.5", "D.3 F.7 I.3|U F.4", rl="F.6 D.4 I.6|F.4 D.4 I.9|F.3 I", hd=(4, -38)), ready(0.56))
clip("fi_l3",   # turning back fist
     ready(0.0), P(0.09, (0.12, 0.3, 0, 0, 10), -30, 8, "I.8 F.4 D.2|I F.2", TUCK, spin=yaw(-70)),
     P(0.17, (0.12, 0.26, 0, 0, 10), -34, 4, "I.7 F.5|I U.2", TUCK, spin=yaw(-190)),
     P(0.26, (0.14, 0.42, 0.06, 0, 14), -22, 4, "O.9 F.35 U.1|O F.4|O", "D.6 B.6 O.5|F.2 D.8", spin=yaw(-305), hd=(0, 24)),
     P(0.35, (0.14, 0.42, 0.06, 0, 14), -34, 6, "O B.1 U.1|O B.2|O B.3", "D.6 B.6 O.5|F.2 D.8", spin=yaw(-338), hd=(0, 30)),
     P(0.62, (0.05, 0.32, 0, 0, 0), 0, 0, spin=yaw(-360)), air=True)
clip("fi_l4",   # knee, then the same leg drops as an axe
     ready(0.0), P(0.1, (0.16, 0.5, 0.0, -20, 0), -14, 16, "F.7 U.4|F.4 U", "F.7 U.4|F.4 U"),
     P(0.24, (0.0, 0.2, 0.1, 24, 0), 6, -10, "D B.4 O.3|D F.2", "D B.4 O.3|D F.2", rl="F U.45|D B.55|D F.3", z=0.14, y=0.1),
     P(0.36, (0.0, 0.2, 0.1, 20, 0), 4, -20, "O.8 U.4|U O.3", "O.8 U.4|U O.3", rl="F.5 U|F.3 U|U F.4", ll="D B.1|D B.35", z=0.24, y=0.1),
     P(0.48, (0.2, 0.62, 0.18, 24, 20), 10, 32, "B.8 O.5|B.6 D.6", "B.8 O.5|B.6 D.6", rl="F.9 D.5|F.5 D.9|F D.2", hd=(-14, 0)),
     P(0.62, (0.24, 0.62, 0.18, 24, 20), 10, 34, "B.8 O.5|B.6 D.7", "B.8 O.5|B.6 D.7", hd=(-14, 0)), ready(0.95), air=True)
clip("fi_rush",   # flying side kick
     P(0.0, (0.16, 0.6, 0.1, 0, 20), 0, 24), P(0.1, (0.0, 0.2, 0.1, 40, 0), 20, -6, "D B.5|D F.4", "F.6 U.2|F.3 U", rl="F.8 U.2|D.6 B.8", ll="D.4 F.6|D B.8", z=0.3),
     P(0.2, (0.0, 0.2, 0.1, 74, 0), 10, -14, "B.6 D.5|B.4 D.8", "F.3 D.8|F.4 U.8", rl="F U.05|F D.02|F U.5", ll="D.3 F.5|D.5 B.9", z=0.34, hd=(0, -58)),
     P(0.34, (0.0, 0.2, 0.1, 78, 0), 10, -16, "B.6 D.5|B.4 D.8", "F.3 D.8|F.4 U.8", rl="F U.02|F|F U.5", ll="D.3 F.5|D.5 B.9", z=0.28, hd=(0, -60)),
     P(0.5, (0.24, 0.6, 0.0, 20, 0), 6, 20, LOOSE, LOOSE), ready(0.75), air=True)
clip("fi_dodge",   # low sweep, hand on the floor
     P(0.0, (0.2, 0.4, 0, -20, 0), -20, 26), P(0.1, (0.4, 0.2, 0, 0, 0), 10, 44, "D O.3|D", "O.8 B.5|O U.5", rl="O.9 D.35 F.2|O D.4|O", spin=yaw(-30)),
     P(0.2, (0.42, 0.2, 0, 0, 0), 10, 44, "D O.3|D", "O.8 B.5|O U.5", rl="F.9 D.4 O.3|F.9 D.4|F O.3", spin=yaw(60)),
     P(0.3, (0.4, 0.2, 0, 0, 0), 10, 38, "D O.3|D", "O.8 B.5|O U.5", rl="F.6 D.45 I.8|F.5 D.45 I.9|I F", spin=yaw(120)),
     P(0.44, (0.16, 0.3, 0, 0, 0), 0, 14, spin=yaw(250)), P(0.62, (0.05, 0.32, 0, 0, 0), spin=yaw(360)), air=True)
clip("fi_air",   # fist straight down out of the air
     P(0.0, (0, 0.2, 0, -20, 0), -26, -10, "U O.3 B.3|U.6 B.7", "F.7 D.5|F D.5", rl="D B.4|D.4 B", ll="F.8 D.4|D B.4"),
     P(0.14, (0, 0.2, 0, 22, 0), 26, 30, "F.7 D.8|F.6 D.8|F.6 D.8", "B.7 O.5|B.3 U.7", rl="D.8 B.5|D.3 B", ll="F.7 D.6|D B.7"),
     P(0.28, (0, 0.2, 0, 26, 0), 30, 34, "F.6 D.9|F.5 D.9|F.5 D.9", "B.7 O.5|B.3 U.7", rl="D.8 B.4|D.4 B", ll="F.7 D.6|D B.7"),
     P(0.55, (0, 0.3, 0, 0, 0), 0, 6, LOOSE, LOOSE, rl="D B.2|D B.5", ll="D F.4|D B.3"), air=True)
clip("fi_flurry",   # elbow, uppercut, both palms
     P(0.0, (0.2, 0.6, 0.12, -20, 20), -16, 24, "O.4 F.7 D.3|I.7 U.6", "D.6 B.6|F D.2"),
     P(0.14, (0.15, 0.62, 0.16, 26, 26), 30, 12, "F.9 I.4 U.1|I B.4|I", TUCK, hd=(0, -20)),
     P(0.22, (0.22, 0.54, 0.04, 18, 10), 20, 22, "F.4 D.6|F U.5", "D.8 B.5|F.8 D.4"),
     P(0.32, (0.02, 0.5, 0.12, -24, 26), -28, -10, TUCK, "F.7 U.5|U F.15|U", hd=(-12, 16)),
     P(0.42, (0.16, 0.5, -0.1, 0, 0), 0, 8, FIST_HIP, FIST_HIP), P(0.52, (0.18, 0.74, 0.2, 0, 32), 0, 16, "F I.1|F|F.4 U", "F I.1|F|F.4 U"),
     P(0.7, (0.2, 0.74, 0.2, 0, 32), 0, 18, "F I.12|F|F.4 U", "F I.12|F|F.4 U"), ready(1.0))
clip("fi_flurry_end",   # jumping turn, heel up through the jaw
     P(0.0, (0.2, 0.4, 0, 0, 0), -30, 20, spin=yaw(-40)), P(0.12, (0, 0.2, 0, 0, 0), -20, -6, WIDE, WIDE, ll="D F.4|D B.7", rl="F.4 D.7|D.3 B", z=0.3, spin=yaw(-170)),
     P(0.24, (0, 0.2, 0, 0, 0), -10, -16, "O.8 B.4|O U.3", WIDE, rl="F.7 U.7|F.6 U.8|U F.3", ll="D|D B.4", z=0.42, spin=yaw(-330)),
     P(0.36, (0, 0.2, 0, 0, 0), -10, -14, "O.8 B.4|O U.3", WIDE, rl="F.4 U.6 I.6|F.3 U.5 I.7|U I.4", ll="D|D B.4", z=0.36, spin=yaw(-380)),
     P(0.54, (0.18, 0.4, 0, 0, 0), 0, 16, LOOSE, LOOSE, spin=yaw(-360)), P(0.74, (0.05, 0.32, 0, 0, 0), spin=yaw(-360)), air=True)
clip("fi_step",   # skimming low on one jet
     P(0.0, (0.2, 0.7, 0.1, -10, 30), -8, 30, "B.9 D.3 O.3|B D.3", "B.9 D.3 O.3|B D.3"), P(0.08, (0.3, 0.3, 0.1, -20, 0), -10, 46, "B O.4|B O.2 U.1|B", "B O.4|B O.2 U.1|B", rl="B D.4|B D.2|B", ll="F.8 D.5|D.8 B.4", hd=(-34, 0)),
     P(0.22, (0.3, 0.3, 0.1, -22, 0), -12, 44, "B O.4|B O.2 U.1|B", "B O.4|B O.2 U.1|B", rl="B D.4|B D.2|B", ll="F.8 D.5|D.8 B.4", hd=(-34, 0)),
     P(0.36, (0.18, 0.5, 0.0, 0, 10), 0, 18, LOOSE, LOOSE), ready(0.55), air=True)
clip("fi_kiln",   # arms wide, the circle drawn shut between two fists
     ready(0.0), P(0.16, (0.04, 0.4, 0, 0, 0), 0, -16, "O U.4 F.2|O U.5|U", "O U.4 F.2|O U.5|U", hd=(-10, 0)),
     P(0.5, (0.16, 0.44, 0.02, 0, 0), 0, 0, "O.6 F.8|F.6 I.4 U.3|F", "O.6 F.8|F.6 I.4 U.3|F"),
     P(0.86, (0.22, 0.46, 0.04, 0, 0), 0, 8, "F.8 O.3 D.1|F.3 I.9 U.2|I", "F.8 O.3 D.1|F.3 I.9 U.2|I"),
     P(0.96, (0.28, 0.5, 0.08, 0, 14), 0, 26, "F.8 D.6|I.6 D.5 F.5|D", "F.8 D.6|I.6 D.5 F.5|D", hd=(-16, 0)),
     P(1.12, (0.28, 0.5, 0.08, 0, 14), 0, 28, "F.8 D.7|I.6 D.6 F.4|D", "F.8 D.7|I.6 D.6 F.4|D", hd=(-16, 0)), ready(1.45))
clip("fi_inhale",   # the whole back opens and everything is drawn in
     ready(0.0), P(0.2, (0.1, 0.5, -0.08, 0, 0), 0, -14, "F.8 O.5|F U.3|F", "F.8 O.5|F U.3|F", hd=(-8, 0)),
     P(0.7, (0.18, 0.54, -0.16, 0, 0), 0, -24, "B.6 O.6 D.4|F.5 U.6|B U", "B.6 O.6 D.4|F.5 U.6|B U", hd=(-14, 0)),
     P(1.3, (0.22, 0.56, -0.18, 0, 0), 0, -28, "B.7 O.6 D.4|F.4 U.6|B U", "B.7 O.6 D.4|F.4 U.6|B U", hd=(-16, 0)), P(1.5, (0.22, 0.56, -0.18, 0, 0), 0, -28, "B.7 O.6 D.4|F.4 U.6|B U", "B.7 O.6 D.4|F.4 U.6|B U"))
clip("fi_exhale",
     P(0.0, (0.2, 0.56, -0.16, 0, 0), 0, -20, "B.6 O.6 D.4|F.5 U.6", "B.6 O.6 D.4|F.5 U.6"), P(0.1, (0.24, 0.8, 0.22, 0, 36), 0, 26, "F O.15|F|F.3 U", "F O.15|F|F.3 U", hd=(-14, 0)),
     P(0.3, (0.26, 0.82, 0.23, 0, 36), 0, 30, "F O.3|F O.1|F.3 U", "F O.3|F O.1|F.3 U", hd=(-16, 0)), ready(0.7))
clip("fi_comet_hold",   # one knee drawn up, the ember growing on the instep
     ready(0.0), P(0.16, (0.06, 0.2, 0, -20, 0), -16, -4, "O.7 U.1|F.3 U", "F.7 U.1|F.3 U", rl="F.7 U.35 O.2|D B.35|F D.4"),
     P(0.7, (0.08, 0.2, 0, -26, 0), -20, -8, "O.8 U.2|O.2 U", "F.8 U.1|F.3 U", rl="F.7 U.5 O.2|D B.45|F D.4"), P(1.2, (0.08, 0.2, 0, -27, 0), -20, -9, "O.8 U.2|O.2 U", "F.8 U.1|F.3 U", rl="F.7 U.5 O.2|D B.45|F D.4"))
clip("fi_comet",   # instep through the ball
     P(0.0, (0.08, 0.2, 0, -28, 0), -20, -8, "O.8 U.2|O.2 U", "F.8 U.1|F.3 U", rl="B.6 D.6 O.3|B D.1"),
     P(0.12, (0.02, 0.2, 0.08, 34, 0), 10, -18, "B.7 O.7|B.3 O.6 D.4", "F.6 I.3 U.2|U F.4", rl="F U.25|F U.3|F U.7", hd=(6, -20)),
     P(0.26, (0.02, 0.2, 0.08, 46, 0), 14, -20, "B.7 O.7|B.3 O.6 D.4", "F.6 I.3 U.2|U F.4", rl="F.8 U.6 I.3|F.7 U.7 I.3|F.4 U", hd=(6, -28)), ready(0.62))
clip("fi_phoenix",   # gathers, bursts up with wings open, dives fist first
     ready(0.0), P(0.3, (0.38, 0.3, 0, 0, 0), 0, 44, "F.5 D.4 I.8|I D.2", "F.5 D.4 I.8|I D.2", hd=(16, 0)), P(0.55, (0.42, 0.3, 0, 0, 0), 0, 48, "F.5 D.4 I.8|I D.2", "F.5 D.4 I.8|I D.2", hd=(18, 0)),
     P(0.68, (0, 0.1, 0, 0, 0), 0, -26, "O U.6|O U.7|O U", "O U.6|O U.7|O U", rl="D B.2|D B.4|D", ll="D F.5|D B.7", hd=(-24, 0)),
     P(1.0, (0, 0.1, 0, 0, 0), 0, -20, "O.9 U.4 B.3|O U.5|O U", "O.9 U.4 B.3|O U.5|O U", rl="D B.2|D B.4|D", ll="D F.5|D B.7", hd=(-6, 0)),
     P(1.14, (0, 0.1, 0, 20, 0), 20, 40, "D F.4|D F.3|D", "U.4 B O.4|U B.6", rl="U.2 B|B U.5", ll="F.3 D|B D.3"),
     P(1.3, (0.42, 0.5, 0.05, 20, 0), 14, 50, "D F.3|D F.1|D", "U.6 B.5 O.6|U B.3 O.3", hd=(-26, 0)), P(1.6, (0.4, 0.5, 0.05, 20, 0), 14, 46, "D F.3|D F.1|D", "U.6 B.5 O.6|U B.3 O.3", hd=(-26, 0)), ready(2.0), air=True)

# ================================================================ water: one circle that never closes

clip("wa_l1",   # the wrist turns over and the lash runs out
     ready(0.0), P(0.09, (0.1, 0.42, -0.06, -26, 0), -26, 2, "B.6 O.7 U.4|U B.4|B U", "F.7 D.3|F.5 I.6 U.3"),
     P(0.18, (0.14, 0.56, 0.1, 22, 20), 24, 10, "F O.2 U.05|F|F D.4", "O.6 D.6 B.3|O.4 D.3 F.3"), P(0.32, (0.15, 0.56, 0.11, 28, 22), 32, 12, "F I.3 D.2|F I.5 D.2|I F", "O.6 D.6 B.4|O.4 D.3 F.3"), ready(0.6))
clip("wa_l2",   # the other hand answers from below
     ready(0.0), P(0.09, (0.18, 0.46, -0.02, 24, 0), 28, 14, "F.5 I.4 D.4|I F.4", "D.8 B.6 O.2|D.6 B.7"),
     P(0.19, (0.08, 0.5, 0.08, -18, 14), -20, -2, "O.6 D.5|O.5 U.4", "F U.1 O.2|F U.35|U F.6"), P(0.33, (0.06, 0.5, 0.09, -24, 16), -28, -6, "O.7 D.4|O.6 U.4", "F.7 U.6 I.2|F.4 U I.3|U"), ready(0.62))
clip("wa_l3",   # a full turn, both arms trailing the water round
     ready(0.0), P(0.1, (0.16, 0.24, 0, 0, 10), -24, 6, "I.6 F.6|I F.3 D.2", "O.8 B.4|O D.2", spin=yaw(-80)),
     P(0.2, (0.14, 0.2, 0, 0, 10), -20, 4, "O.9 D.1|O|O", "I.5 F.7|I F.3", spin=yaw(-200)), P(0.3, (0.16, 0.42, 0.08, 0, 12), -14, 8, "O F.4 U.1|O F.5|O F", "F.6 I.5|I F.4", spin=yaw(-320)),
     P(0.44, (0.18, 0.44, 0.08, 0, 12), -26, 10, "O U.1|O B.2|O D.4", "F.6 I.6|I F.3", spin=yaw(-350)), P(0.76, (0.05, 0.32, 0, 0, 0), spin=yaw(-360)), air=True)
clip("wa_l4",   # both hands draw a swell up behind and lay it down in front
     ready(0.0), P(0.14, (0.22, 0.54, -0.14, -22, 0), -18, 10, "D.6 B.8 O.3|D.5 B.8|B", "D.7 R.1 F.2 I.5|D.6 B.3 I.7".replace("R.1 ", ""), hd=(0, 20)),
     P(0.28, (0.02, 0.5, 0.0, 0, 20), 0, -20, "U O.2 B.3|U B.3|B U", "U O.2 B.3|U B.3|B U", hd=(-12, 0)), P(0.4, (0.26, 0.78, 0.2, 8, 34), 4, 30, "F D.35 O.1|F D.5|F U.3", "F D.35 O.1|F D.5|F U.3", hd=(-18, 0)),
     P(0.58, (0.28, 0.78, 0.2, 8, 34), 4, 33, "F.8 D.6 O.4|F.7 D.6 O.3|F", "F.8 D.6 O.4|F.7 D.6 O.3|F", hd=(-18, 0)), ready(1.0))
clip("wa_rush",   # knees down, skimming in under a rising sheet
     P(0.0, (0.16, 0.6, 0.1, 0, 20), 0, 20), P(0.1, (0.46, 0.3, 0, -20, 0), -16, -20, "B.6 D.8|B D.5", "O.8 F.3|O F.5", rl="D.4 F.4 O.3|D.4 B", ll="F D.35|F D.3|F U.5"),
     P(0.24, (0.46, 0.3, 0, 14, 0), 20, -16, "F.7 U.5|F.4 U|U", "O.8 B.3|O D.3", rl="D.4 F.4 O.3|D.4 B", ll="F D.35|F D.3|F U.5"), P(0.4, (0.4, 0.3, 0, 20, 0), 26, -10, "F.3 U|U B.2|U", "O.8 B.3|O D.3", rl="D.5 F.4 O.3|D.4 B", ll="F D.35|F.8 D.5"),
     P(0.6, (0.18, 0.4, 0, 0, 0), 0, 14), ready(0.85), air=True)
clip("wa_dodge",   # out of the slide, scooping the wave up with her
     P(0.0, (0.34, 0.5, 0, -30, 0), -28, 30, "D B.4 O.3|D B.6", "F.4 D.8|I.7 D.6"), P(0.16, (0.06, 0.5, 0.1, 24, 26), 20, -8, "F U.4|F.4 U|U", "O.7 B.4|O.6 U.4"),
     P(0.32, (0.02, 0.5, 0.1, 30, 30), 28, -14, "U F.4 I.2|U I.4|U B.3", "O.8 B.4|O.6 U.5", hd=(-14, -16)), ready(0.7))
clip("wa_air",   # rolls over the shoulder and lets the arm crack down
     P(0.0, (0, 0.2, 0, -20, 0), -28, -14, "U B.5 O.3|B U.3", "F U.2|F U.4", rl="D B.3|D.3 B", ll="F.7 D.6|D B.6"), P(0.17, (0, 0.2, 0, 26, 0), 28, 26, "F.8 D.6|F.6 D.8|D F.6", "O.8 B.5|O U.3", rl="F.4 D.8|D B.5", ll="D B.3|D.4 B"),
     P(0.32, (0, 0.2, 0, 32, 0), 34, 32, "F.4 D I.4|D I.6|D", "O.8 B.5|O U.4", rl="F.5 D.8|D B.5", ll="D B.4|D.4 B"), P(0.6, (0, 0.3, 0, 0, 0), 0, 4, LOOSE, LOOSE, rl="D B.2|D B.5", ll="D F.4|D B.3"), air=True)
clip("wa_undertow",   # pushes the sea away, and with open hands asks for it back
     ready(0.0), P(0.14, (0.16, 0.5, -0.14, -14, 0), -10, -4, "B.4 D.7 O.3|F U.4", "B.4 D.7 O.3|F U.4"), P(0.28, (0.22, 0.78, 0.18, 0, 30), 0, 18, "F D.1|F|F.3 U", "F D.1|F|F.3 U"),
     P(0.6, (0.22, 0.78, 0.16, 0, 28), 0, 14, "F U.1 O.3|F U.1|F D.4", "F U.1 O.3|F U.1|F D.4"), P(0.8, (0.24, 0.6, -0.16, -10, 0), -6, -12, "B.5 D.4 O.6|F.7 U.5|U B.4", "B.5 D.4 O.6|F.7 U.5|U B.4"),
     P(1.0, (0.24, 0.6, -0.17, -10, 0), -6, -14, "B.6 D.4 O.6|F.6 U.6|U B.4", "B.6 D.4 O.6|F.6 U.6|U B.4"), ready(1.3))
clip("wa_slip",   # side-on on the crest of her own wave
     P(0.0, (0.2, 0.5, 0, -40, 0), -20, 14, LOOSE, "F.8 U.2|F U.3"), P(0.12, (0.26, 0.72, 0.0, -62, 0), -14, 8, "B U.35|B U.2|B D.3", "F U.1|F U.2|F D.3", hd=(0, 58)),
     P(0.45, (0.29, 0.74, 0.02, -64, 0), -12, 10, "B U.45|B U.3|B D.3", "F U.2|F U.1|F D.3", hd=(0, 58)), P(0.8, (0.26, 0.72, 0.0, -62, 0), -14, 8, "B U.35|B U.2|B D.3", "F U.1|F U.2|F D.3", hd=(0, 58)), ready(1.05))
clip("wa_leap",   # off the crest, heels over head
     P(0.0, (0.3, 0.4, 0, -20, 0), 0, 30, "B D.6|B D.4", "B D.6|B D.4"), P(0.12, (0, 0.1, 0, 0, 0), 0, 30, "F U.4|F.3 U", "F U.4|F.3 U", rl="F.9 U.2|D.4 B", ll="F.9 U.2|D.4 B", z=0.45, spin=[("x", 90)]),
     P(0.26, (0, 0.1, 0, 0, 0), 0, 30, "F D.2|I U.3", "F D.2|I U.3", rl="F.9 U.3|D.3 B", ll="F.9 U.3|D.3 B", z=0.6, spin=[("x", 220)]), P(0.42, (0, 0.1, 0, 0, 0), 0, 0, WIDE, WIDE, rl="D F.3|D B.3", ll="D F.1|D B.5", z=0.4, spin=[("x", 360)]),
     P(0.7, (0.1, 0.3, 0, 0, 0), 0, 6, LOOSE, LOOSE, spin=[("x", 360)]), air=True)
clip("wa_needles",   # one finger lifted to the sky; it comes down
     ready(0.0), P(0.18, (0.14, 0.44, -0.04, -16, 0), -18, 8, "D.8 O.5|D F.5 I.2", "F.5 D.5 I.4|I F.4"), P(0.36, (-0.01, 0.4, 0.02, 8, 16), 10, -14, "U O.1|U|U", "D.6 O.6 B.3|O.4 D.7", hd=(-24, -4)),
     P(0.62, (-0.01, 0.4, 0.02, 9, 16), 10, -15, "U O.1|U|U", "D.6 O.6 B.3|O.4 D.7", hd=(-24, -4)), P(0.74, (0.16, 0.6, 0.12, 18, 22), 18, 20, "F D.3|F D.6|D F.4", "B.6 O.6|B.3 U.6"), P(0.9, (0.17, 0.6, 0.12, 19, 22), 19, 22, "F D.4|F.8 D.7|D F.3", "B.6 O.6|B.3 U.6"), ready(1.2))
clip("wa_mirror",   # a flat palm wiped across the air leaves a pane of ice
     ready(0.0), P(0.08, (0.1, 0.4, 0, -20, 0), -26, 4, "I.7 F.6|I.8 U.6|U", TUCK), P(0.2, (0.14, 0.5, 0.05, 6, 0), 8, 4, "F.9 O.4 U.1|F.3 U I.1|U", "F.6 I.3 D.2|U F.4 I.2|U"),
     P(0.9, (0.16, 0.5, 0.05, 6, 0), 8, 5, "F.9 O.35 U.1|F.3 U I.1|U", "F.6 I.3 D.2|U F.4 I.2|U"), P(1.2, (0.15, 0.5, 0.05, 6, 0), 8, 4, "F.9 O.4 U.1|F.3 U I.1|U", "F.6 I.3 D.2|U F.4 I.2|U"), ready(1.4))
clip("wa_mirror_break",
     P(0.0, (0.14, 0.5, -0.06, -24, 0), -24, 0, "B.7 O.5|F.2 U.9", "F U.1|F.4 U|U"), P(0.1, (0.2, 0.76, 0.2, 32, 34), 32, 16, "F|F|F.3 U", "B.7 O.5 D.3|F.3 D.7", hd=(-4, -26)),
     P(0.26, (0.2, 0.76, 0.2, 34, 34), 34, 17, "F I.08|F|F.3 U", "B.7 O.5 D.3|F.3 D.7", hd=(-4, -26)), ready(0.6))
clip("wa_lance_hold",   # an archer with no bow: the lance grows between her hands
     ready(0.0), P(0.2, (0.12, 0.54, -0.04, -44, 0), -34, -2, "B.7 O.4 U.35|F.8 U.35 I.2|F", "F U.12|F U.1|F U.5", hd=(0, 72)), P(0.8, (0.16, 0.6, -0.1, -48, 0), -38, -5, "B U.4 O.2|F.9 U.15 I.2|F", "F U.12|F U.1|F U.5", hd=(0, 78)),
     P(1.4, (0.16, 0.6, -0.1, -48, 0), -38, -6, "B U.42 O.2|F.9 U.15 I.2|F", "F U.12|F U.1|F U.5", hd=(0, 78)))
clip("wa_lance",
     P(0.0, (0.16, 0.6, -0.1, -48, 0), -38, -5, "B U.4 O.2|F.9 U.15 I.2|F", "F U.12|F U.1|F U.5", hd=(0, 78)), P(0.08, (0.16, 0.7, 0.12, -10, 20), -4, 8, "O.7 B.7|O B.5|O", "F|F|F D.3", hd=(0, 12)),
     P(0.28, (0.17, 0.7, 0.13, -12, 20), -6, 9, "O.7 B.8|O B.7|B O", "F|F|F D.3", hd=(0, 14)), ready(0.66))
clip("wa_ninth",   # kneels to the tide, then stands and the sea stands up with her
     ready(0.0), P(0.3, (0.42, 0.5, 0, 0, 0), 0, 40, "D F.4|D F.2|F D", "D F.4|D F.2|F D", hd=(14, 0)), P(0.6, (0.44, 0.5, 0, 0, 0), 0, 44, "D F.3 O.3|D O.3|F D", "D F.3 O.3|D O.3|F D", hd=(16, 0)),
     P(0.95, (0.0, 0.5, -0.1, 0, 0), 0, -24, "U O.4|U B.3|B U.4", "U O.4|U B.3|B U.4", hd=(-20, 0)), P(1.12, (0.26, 0.9, 0.26, 0, 40), 0, 28, "F O.2|F|F.3 U", "F O.2|F|F.3 U", hd=(-18, 0)),
     P(1.7, (0.28, 0.9, 0.27, 0, 40), 0, 32, "F O.3|F|F.3 U", "F O.3|F|F.3 U", hd=(-20, 0)), ready(2.1))

# ================================================================ earth: low, square, in blocks

clip("ea_l1",   # a horse-stance punch; the ground answers
     ready(0.0), P(0.12, (0.24, 0.5, -0.08, -24, 0), -20, 6, FIST_HIP, "F D.1|F U.4"), P(0.22, (0.3, 0.7, 0.08, 20, 0), 20, 10, "F I.05|F|F", FIST_HIP), P(0.36, (0.32, 0.7, 0.09, 22, 0), 22, 12, "F I.05|F|F", FIST_HIP), ready(0.7))
clip("ea_l2",   # backhand block that is already a hammer
     ready(0.0), P(0.12, (0.26, 0.5, 0.0, 26, 0), 34, 8, "F.4 D.7|I F.4 D.3", "I.6 F.4 U.4|I.4 U.9|U"), P(0.23, (0.3, 0.64, 0.06, -20, 0), -24, 10, FIST_HIP, "F.8 O.6|F.7 O.7 D.2|F O"),
     P(0.38, (0.32, 0.64, 0.06, -26, 0), -32, 12, FIST_HIP, "F.6 O.8 D.1|F.5 O.8 D.3|O"), ready(0.74))
clip("ea_l3",   # knee high, and the foot comes down like a pile
     ready(0.0), P(0.18, (0.04, 0.2, -0.04, 6, 0), 0, -6, "O.7 F.4 U.1|F.3 U", "O.7 F.4 U.1|F.3 U", rl="F U.4 O.2|D F.05|F"), P(0.3, (0.32, 0.8, 0.12, 14, 0), 8, 18, "O.6 D.6|F.3 D.9|D", "O.6 D.6|F.3 D.9|D"),
     P(0.46, (0.36, 0.8, 0.12, 14, 0), 8, 22, "O.6 D.7|F.2 D|D", "O.6 D.7|F.2 D|D", hd=(-14, 0)), ready(0.85))
clip("ea_l4",   # both fists overhead, the whole back brings them down
     ready(0.0), P(0.2, (0.02, 0.44, -0.12, 0, 0), 0, -24, "U B.3 I.1|U B.8 I.3|B", "U B.3 I.1|U B.8 I.3|B", hd=(-10, 0)), P(0.3, (0.04, 0.5, -0.1, 0, 0), 0, -26, "U B.3 I.1|U B.8 I.3|B", "U B.3 I.1|U B.8 I.3|B", hd=(-10, 0)),
     P(0.42, (0.36, 0.84, 0.18, 0, 20), 0, 46, "F.7 D.8 I.1|F.3 D I.2|D", "F.7 D.8 I.1|F.3 D I.2|D", hd=(-26, 0)), P(0.66, (0.38, 0.84, 0.18, 0, 20), 0, 50, "F.6 D.9 I.1|F.2 D I.2|D", "F.6 D.9 I.1|F.2 D I.2|D", hd=(-28, 0)), ready(1.15))
clip("ea_rush",   # shoulder first
     P(0.0, (0.2, 0.7, 0.1, 0, 20), 0, 24), P(0.12, (0.26, 0.76, 0.16, 50, 30), 24, 28, "F.4 D.7 I.4|I D.3|I", "B.7 D.5 O.3|F D.4", hd=(-10, -50)), P(0.36, (0.28, 0.8, 0.2, 58, 30), 28, 30, "F.4 D.7 I.4|I D.2|I", "B.7 D.5 O.3|F D.4", hd=(-10, -56)), ready(0.8))
clip("ea_dodge",   # rises out of the shoulder with an elbow
     P(0.0, (0.36, 0.6, 0.0, -20, 0), -20, 26, "D.7 F.4|F.4 U.7 I.4", FIST_HIP), P(0.16, (0.12, 0.66, 0.16, 34, 24), 34, 0, "F.8 U.6|I.5 U.5 B.6|I", FIST_HIP, hd=(-8, -24)),
     P(0.32, (0.12, 0.66, 0.16, 38, 24), 38, -2, "F.7 U.7|I.4 U.5 B.7|I", FIST_HIP, hd=(-8, -26)), ready(0.75))
clip("ea_air",   # knees up, then two heels
     P(0.0, (0, 0.2, 0, 0, 0), 0, 20, WIDE, WIDE, rl="F.9 U.4 O.1|D B.3|F D", ll="F.9 U.4 O.1|D B.3|F D"), P(0.18, (0, 0.2, 0, 0, 0), 0, -10, "U O.5|U", "U O.5|U", rl="D F.3|D F.2|F D.3", ll="D F.3|D F.2|F D.3"),
     P(0.34, (0, 0.2, 0, 0, 0), 0, -8, "U O.6|U O.2", "U O.6|U O.2", rl="D F.3|D F.2|F D.3", ll="D F.3|D F.2|F D.3"), P(0.62, (0.1, 0.3, 0, 0, 0), 0, 10, LOOSE, LOOSE), air=True)
clip("ea_monolith",   # hauls something very heavy up by its collar
     ready(0.0), P(0.18, (0.4, 0.56, 0.06, 0, 0), 0, 44, "F.4 D|D F.2|F D", "F.4 D|D F.2|F D", hd=(-20, 0)), P(0.32, (0.4, 0.56, 0.05, 0, 0), 0, 42, "F.4 D|D F.2|I", "F.4 D|D F.2|I", hd=(-20, 0)),
     P(0.48, (0.1, 0.56, -0.08, 0, 0), 0, -12, "F U.4|F.3 U I.2|U", "F U.4|F.3 U I.2|U", hd=(-14, 0)), P(0.68, (0.08, 0.56, -0.1, 0, 0), 0, -18, "F.7 U.7|F.1 U I.3|U", "F.7 U.7|F.1 U I.3|U", hd=(-16, 0)), ready(1.0))
clip("ea_monolith_kick",   # flat heel, straight through
     ready(0.0), P(0.12, (0.08, 0.2, -0.04, 10, 0), 0, -8, "O.7 D.4|F.4 U.6", "O.7 D.4|F.4 U.6", rl="F U.5|D B.3|F D.2"), P(0.22, (0.12, 0.3, 0.1, 30, 0), 8, -22, "B.7 O.5 D.4|D.7 B.4", "F.7 I.2|U F.3", rl="F U.08|F U.02|U F.2"),
     P(0.4, (0.12, 0.3, 0.1, 32, 0), 8, -24, "B.7 O.5 D.4|D.7 B.4", "F.7 I.2|U F.3", rl="F U.05|F|U F.2"), ready(0.8))
clip("ea_mole",   # hands together, and down into the ground like a diver
     ready(0.0), P(0.12, (0.02, 0.3, 0, 0, 0), 0, -14, "U I.2|U I.3|U", "U I.2|U I.3|U", hd=(-12, 0)), P(0.26, (0.44, 0.3, 0, 0, 0), 0, 64, "F.4 D I.2|D I.2|D", "F.4 D I.2|D I.2|D", hd=(20, 0)),
     P(0.5, (0.5, 0.3, 0, 0, 0), 0, 70, "F.3 D I.2|D I.2|D", "F.3 D I.2|D I.2|D", hd=(24, 0)))
clip("ea_burst",   # out of the ground, both fists first
     P(0.0, (0.46, 0.3, 0, 0, 0), 0, 40, "U F.4|U", "U F.4|U"), P(0.1, (0, 0.1, 0, 0, 0), 0, -12, "U O.15|U|U", "U O.15|U|U", rl="D B.3|D B.2|D", ll="D F.4|D B.6", hd=(-20, 0)),
     P(0.32, (0, 0.1, 0, 0, 0), 0, -14, "U O.3|U O.1|U", "U O.3|U O.1|U", rl="D B.3|D B.2|D", ll="D F.4|D B.6", hd=(-20, 0)), P(0.65, (0.2, 0.44, 0, 0, 0), 0, 20, LOOSE, LOOSE), ready(0.95), air=True)
def drum(t, side, last=False):
    up = {"rl" if side > 0 else "ll": "F U.35 O.3|D F.05|F"}
    low = 0.38 if last else 0.3
    return [P(t - 0.16, (0.08, 0.2, 0, 8 * side, 0), 6 * side, -4, "O.8 U.4|U O.2", "O.8 U.4|U O.2", **up),
            P(t, (low, 0.6, 0.02, 0, 0), 0, 20 + 8 * last, "O.6 D.8|D F.2|D", "O.6 D.8|D F.2|D", hd=(-14, 0)), P(t + 0.12, (low + 0.02, 0.6, 0.02, 0, 0), 0, 22 + 8 * last, "O.6 D.8|D F.2|D", "O.6 D.8|D F.2|D", hd=(-14, 0))]
clip("ea_drum", ready(0.0), *drum(0.32, 1), *drum(0.72, -1), *drum(1.16, 1, True), P(1.45, (0.38, 0.6, 0.02, 0, 0), 0, 30, "O.6 D.8|D F.2|D", "O.6 D.8|D F.2|D"), ready(1.8))
clip("ea_shell",   # forearms crossed and locked
     ready(0.0), P(0.12, (0.1, 0.4, 0, 0, 0), 0, -10, WIDE, WIDE), P(0.24, (0.3, 0.5, 0.0, 0, 0), 0, 14, "F.7 D.3 I.2|U.8 I.7|U I.3", "F.8 D.3 I.2|U.8 I.7|U I.3", hd=(12, 0)), P(0.6, (0.32, 0.5, 0.0, 0, 0), 0, 16, "F.7 D.3 I.2|U.8 I.7|U I.3", "F.8 D.3 I.2|U.8 I.7|U I.3", hd=(12, 0)), ready(0.9))
clip("ea_shell_burst",
     P(0.0, (0.34, 0.5, 0, 0, 0), 0, 26, "F.6 D.4 I.4|I U.6", "F.6 D.4 I.4|I U.6", hd=(16, 0)), P(0.1, (0.24, 0.64, 0, 0, 0), 0, -18, "O D.1|O|O", "O D.1|O|O", hd=(-14, 0)), P(0.32, (0.26, 0.64, 0, 0, 0), 0, -20, "O B.2|O B.2|O", "O B.2|O B.2|O", hd=(-14, 0)), ready(0.7))
clip("ea_millstone",   # bowls it from the hip, whole body behind it
     ready(0.0), P(0.2, (0.3, 0.6, -0.16, -46, 0), -34, 24, "B.7 D.7 O.2|B.5 D.8|B", "F.6 D.4 I.3|F D.4", hd=(-10, 50)), P(0.36, (0.36, 0.9, 0.18, 26, 30), 26, 36, "F.8 D.6|F D.3|F U.2", "B.7 O.6|B.4 O.6", hd=(-22, -16)),
     P(0.54, (0.34, 0.9, 0.19, 34, 32), 34, 30, "F U.2 I.1|F U.5|U F", "B.7 O.6|B.4 O.6", hd=(-20, -22)), ready(0.95))
clip("ea_hands",   # two arms rise as if they weighed a hillside, and clap
     ready(0.0), P(0.3, (0.44, 0.6, 0, 0, 0), 0, 40, "O.6 D.8|D O.2|D", "O.6 D.8|D O.2|D", hd=(-10, 0)), P(0.75, (0.24, 0.62, -0.08, 0, 0), 0, -14, "O F.3 U.3|U O.3|U", "O F.3 U.3|U O.3|U", hd=(-14, 0)),
     P(1.1, (0.22, 0.62, -0.1, 0, 0), 0, -18, "O U.4|U O.4|U", "O U.4|U O.4|U", hd=(-14, 0)), P(1.22, (0.34, 0.76, 0.14, 0, 16), 0, 24, "F I.1 O.0|F I.2|F U", "F I.1 O.0|F I.2|F U", hd=(-18, 0)), P(1.7, (0.36, 0.76, 0.14, 0, 16), 0, 26, "F I.12|F I.2|F U", "F I.12|F I.2|F U", hd=(-18, 0)), ready(2.1))

# ================================================================ air: wide, turning, hardly touching down

clip("ai_l1",   # an open hand flicked like a fan
     ready(0.0), P(0.07, (0.04, 0.36, -0.04, -24, 0), -28, -2, "I.6 F.6 U.2|I U.4|I", LOOSE), P(0.14, (0.05, 0.42, 0.06, 14, 24), 16, 4, "F.9 O.35 U.1|F O.4|O F.6", "B.6 O.7|O U.3"), P(0.27, (0.05, 0.42, 0.06, 18, 26), 22, 4, "F.5 O.9 U.1|O F.3|O", "B.6 O.7|O U.4"), ready(0.48))
clip("ai_l2",
     ready(0.0), P(0.07, (0.05, 0.36, -0.02, 22, 0), 26, 0, LOOSE, "I.7 F.5 D.2|I F.2"), P(0.15, (0.03, 0.42, 0.06, -20, 20), -20, 0, "B.6 O.7|O U.4", "F.9 O.35 U.2|F O.4 U.2|O U.4"), P(0.28, (0.03, 0.42, 0.06, -26, 22), -28, -2, "B.6 O.7|O U.4", "F.4 O.9 U.4|O U.5|U O"), ready(0.5))
clip("ai_l3",   # turning crescent kick
     ready(0.0), P(0.1, (0.04, 0.2, 0, 0, 0), -20, 0, WIDE, WIDE, spin=yaw(-90)), P(0.2, (0.0, 0.2, 0, 0, 0), -10, -8, WIDE, WIDE, rl="F.7 D.5 O.4|F.8 D.2", z=0.12, spin=yaw(-230)),
     P(0.3, (0, 0.2, 0, 0, 0), 0, -14, "O B.3|O", "O F.2|O", rl="F U.35 O.1|F U.3|U F.5", z=0.18, spin=yaw(-340)), P(0.42, (0, 0.2, 0, 0, 0), 0, -10, "O B.3|O", "O F.2|O", rl="F.5 U.2 I.8|F.4 U.1 I.9|I U", z=0.12, spin=yaw(-375)), P(0.72, (0.05, 0.32, 0, 0, 0), spin=yaw(-360)), air=True)
clip("ai_l4",   # leaps back off the blow, both sleeves thrown forward
     ready(0.0), P(0.14, (0.2, 0.4, 0, 0, 0), 0, 18, "B D.4 O.4|B D.2", "B D.4 O.4|B D.2"), P(0.28, (0, 0.2, 0, 0, 0), 0, 14, "F I.05|F|F", "F I.05|F|F", rl="B.7 D.6|B D.4", ll="D F.4|D B.7", z=0.34, y=-0.1),
     P(0.46, (0, 0.2, 0, 0, 0), 0, -4, "F O.6|O F.5|O", "F O.6|O F.5|O", rl="B.6 D.7|B D.6", ll="D F.4|D B.7", z=0.4, y=-0.16), P(0.72, (0.16, 0.4, 0, 0, 0), 0, 12, LOOSE, LOOSE), ready(0.95), air=True)
clip("ai_rush",   # a long glide with one arm like a blade
     P(0.0, (0.1, 0.6, 0.1, 0, 20), 0, 20), P(0.12, (0, 0.3, 0.1, -30, 0), -20, 24, "B O.5|B O.3|B", "F U.2|F U.1|F", rl="B D.25|B D.1|B", ll="F.6 D.6|D B.7", z=0.16), P(0.24, (0, 0.3, 0.1, 30, 0), 26, 20, "F O.2|F O.3|F", "B O.6|B O.4", rl="B D.25|B D.1|B", ll="F.6 D.6|D B.7", z=0.14),
     P(0.4, (0.05, 0.3, 0.1, 36, 0), 30, 14, "O F.4|O|O", "B O.6|B O.4", rl="B D.4|B D.3|B", ll="F.4 D.8|D B.5", z=0.05), ready(0.7), air=True)
clip("ai_dodge",   # hangs upside down for a moment and kicks out of it
     P(0.0, (0, 0.2, 0, 0, 0), 0, 0, WIDE, WIDE, rl="O.6 D.7|O.4 D", ll="O.6 D.7|O.4 D", z=0.2, spin=[("y", 60)]), P(0.16, (0, 0.2, 0, 0, 0), 0, 0, "O U.2|O", "O U.2|O", rl="O.9 F.6|O.8 F.7", ll="O.5 D.8|D B.4", z=0.4, spin=[("y", 170)]),
     P(0.3, (0, 0.2, 0, 0, 0), 0, 0, "O U.2|O", "O U.2|O", rl="F O.5|F O.3", ll="O.5 D.8|D B.4", z=0.3, spin=[("y", 290)]), P(0.5, (0.1, 0.4, 0, 0, 0), 0, 8, LOOSE, LOOSE, spin=[("y", 360)]), P(0.7, (0.05, 0.32, 0, 0, 0), spin=[("y", 360)]), air=True)
clip("ai_air",   # both feet fan the air down
     P(0.0, (0, 0.2, 0, 0, 0), -20, 0, WIDE, WIDE, rl="F.7 D.4 O.3|D.5 B.6", ll="D B.3|D B.6", spin=yaw(-60)), P(0.14, (0, 0.2, 0, 0, 0), 0, -14, WIDE, WIDE, rl="F.9 D.3|F.9 D.4|F", ll="D B.2|D B.7", spin=yaw(-210)),
     P(0.26, (0, 0.2, 0, 0, 0), 0, -10, WIDE, WIDE, rl="F.8 D.2 I.4|F.7 D.2 I.6|F", ll="D|D B.7", spin=yaw(-350)), P(0.5, (0, 0.2, 0, 0, 0), 0, 0, WIDE, WIDE, rl="D F.3|D B.3", ll="D B.1|D B.5", spin=yaw(-360)), air=True)
clip("ai_disc",   # a plate spun off the fingertips, sidearm
     ready(0.0), P(0.14, (0.1, 0.5, -0.1, -50, 0), -40, 4, "I.8 F.4|I B.3 D.1|I", "O.6 F.4|F U.4", hd=(0, 70)), P(0.26, (0.08, 0.6, 0.12, 20, 28), 26, 8, "F O.3|F O.2|F O.4", "B.7 O.6|B O.4"), P(0.42, (0.08, 0.6, 0.12, 30, 30), 36, 8, "O.8 F.5|O.9 F.3|O", "B.7 O.6|B O.4"), ready(0.75))
clip("ai_disc_home",
     ready(0.0), P(0.1, (0.05, 0.4, 0.04, 14, 0), 14, 4, "F U.2|F U.1|F D.3", LOOSE), P(0.24, (0.05, 0.3, -0.06, 0, 0), -30, -4, "I.6 U.5|I B.5 U.3|B", "O U.1|O", spin=yaw(-60)), P(0.5, (0.05, 0.32, 0, 0, 0)), air=True)
clip("ai_thermal",   # arms open, the wind has her by the ribs
     P(0.0, (0.26, 0.4, 0, 0, 0), 0, 28, "D B.5 O.3|D", "D B.5 O.3|D"), P(0.1, (0, 0.2, 0, 0, 0), 0, -8, "O.4 D.8 B.4|D O.3|D", "O.4 D.8 B.4|D O.3|D", rl="D B.3|D B.2|D", ll="D F.4|D B.6", hd=(-20, 0)),
     P(0.28, (0, 0.2, 0, 0, 0), 0, -16, "O U.1|O D.1|O", "O U.1|O D.1|O", rl="D B.4|D B.5|D", ll="D F.3|D B.5", hd=(-20, 0)), P(0.6, (0, 0.3, 0, 0, 0), 0, 0, WIDE, WIDE, rl="D B.2|D B.5", ll="D F.4|D B.3"), air=True)
clip("ai_jar",   # palms round an invisible globe, the lid set on last
     ready(0.0), P(0.16, (0.08, 0.4, -0.04, -20, 0), -16, 0, "F.5 U.7|I.6 F.5|I D", "F.6 D.6|I.6 F.5|I U"), P(0.36, (0.12, 0.44, 0.04, 20, 0), 16, 4, "F.6 D.6|I.6 F.5|I U", "F.5 U.7|I.6 F.5|I D"),
     P(0.52, (0.18, 0.6, 0.12, 0, 16), 0, 14, "F U.2 O.3|F I.4 D.2|D", "F D.4 O.3|F I.4 U.2|U"), P(0.72, (0.18, 0.6, 0.12, 0, 16), 0, 15, "F U.1 O.2|F I.4 D.2|D", "F D.3 O.2|F I.4 U.2|U"), ready(1.05))
clip("ai_tail",   # throws the wind one way and herself the other
     ready(0.0), P(0.1, (0.2, 0.4, -0.04, 0, 0), 0, 6, "B.4 I.2 D.6|F I.5", "B.4 I.2 D.6|F I.5"), P(0.2, (0, 0.2, 0, 0, 0), 0, 26, "F D.1|F|F.3 U", "F D.1|F|F.3 U", rl="F.6 D.7|F.6 D.8|F", ll="F.8 D.5|F.7 D.6|F", z=0.2),
     P(0.42, (0, 0.2, 0, 0, 0), 0, 10, "F O.4|F O.5|F", "F O.4|F O.5|F", rl="F.6 D.7|D.9 F.1", ll="F.9 D.3|D.8 B.3", z=0.24), P(0.7, (0.2, 0.4, 0, 0, 0), 0, 18, LOOSE, LOOSE), ready(0.9), air=True)
clip("ai_needle_hold",   # two fingers, one breath
     ready(0.0), P(0.2, (0.05, 0.44, -0.06, -40, 0), -26, 0, "O.4 B.6 U.5|F.8 U.4 I.4|F", "F U.1|F|F", hd=(0, 60)), P(1.0, (0.07, 0.48, -0.1, -44, 0), -30, -3, "O.4 B.7 U.6|F.8 U.3 I.4|F", "F U.1|F|F", hd=(0, 66)), P(1.2, (0.07, 0.48, -0.1, -44, 0), -30, -3, "O.4 B.7 U.6|F.8 U.3 I.4|F", "F U.1|F|F", hd=(0, 66)))
clip("ai_needle",
     P(0.0, (0.07, 0.48, -0.1, -44, 0), -30, -3, "O.4 B.7 U.6|F.8 U.3 I.4|F", "F U.1|F|F", hd=(0, 66)), P(0.08, (0.05, 0.6, 0.12, 36, 40), 30, 8, "F U.03|F|F", "B O.4|B O.2|B", hd=(0, -40)), P(0.28, (0.05, 0.6, 0.12, 40, 42), 34, 8, "F U.06|F U.05|F", "B O.4|B O.3|B", hd=(0, -44)), ready(0.6))
clip("ai_cranes",   # folds the air small, and opens both arms to let them go
     ready(0.0), P(0.25, (0.2, 0.3, 0, 0, 0), 0, 24, "F.5 D.4 I.5|I U.5|I", "F.5 D.4 I.5|I U.5|I", hd=(20, 0)), P(0.6, (0.22, 0.3, 0, 0, 0), 0, 27, "F.5 D.3 I.5|I U.6|I", "F.5 D.3 I.5|I U.6|I", hd=(22, 0)),
     P(0.75, (-0.02, 0.2, 0, 0, 24), 0, -22, "O U.5|O U.6|O U", "O U.5|O U.6|O U", hd=(-22, 0), z=0.05), P(1.3, (-0.02, 0.2, 0, 0, 24), 0, -18, "O U.2|O U.3|O", "O U.2|O U.3|O", hd=(-16, 0), z=0.12), P(1.9, (-0.02, 0.2, 0, 0, 24), 0, -22, "O U.5|O U.6|O U", "O U.5|O U.6|O U", hd=(-20, 0), z=0.05), ready(2.2), air=True)

# ================================================================ lightning: tall, still, then somewhere else

clip("li_l1",   # one finger
     ready(0.0), P(0.04, (0.03, 0.3, -0.02, -16, 0), -14, 0, "D.6 O.4 B.3|F U.7", "B.5 D.7 O.2|D F.3"), P(0.1, (0.03, 0.38, 0.06, 24, 14), 22, 2, "F|F|F", "B.5 D.7 O.2|B.3 D.6", hd=(0, -20)), P(0.2, (0.03, 0.38, 0.06, 24, 14), 22, 2, "F U.12|F U.18|F U.2", "B.5 D.7 O.2|B.3 D.6", hd=(0, -20)), ready(0.36))
clip("li_l2",
     ready(0.0), P(0.04, (0.03, 0.3, -0.02, 16, 0), 14, 0, "B.5 D.7 O.2|D F.3", "D.6 O.4 B.3|F U.7"), P(0.1, (0.03, 0.38, 0.06, -26, 14), -24, 2, "B.5 D.7 O.2|B.3 D.6", "F|F|F", hd=(0, 22)), P(0.2, (0.03, 0.38, 0.06, -26, 14), -24, 2, "B.5 D.7 O.2|B.3 D.6", "F U.12|F U.18|F U.2", hd=(0, 22)), ready(0.36))
clip("li_l3",   # snaps both hands open, thumb to thumb
     ready(0.0), P(0.08, (0.08, 0.36, -0.06, 0, 0), 0, -4, "D.4 F.4 I.3|U.7 I.5", "D.4 F.4 I.3|U.7 I.5"), P(0.16, (0.08, 0.5, 0.08, 0, 20), 0, 8, "F I.18|F|F U.3", "F I.18|F|F U.3"), P(0.28, (0.07, 0.5, 0.05, 0, 18), 0, 2, "F U.25 I.1|F U.35|U F", "F U.25 I.1|F U.35|U F"), ready(0.5))
clip("li_l4",   # over the shoulder, a bolt thrown like a javelin
     ready(0.0), P(0.14, (0.08, 0.5, -0.14, -50, 0), -34, -12, "B.6 U.7 O.3|B.4 U.7|U F.3", "F U.3|F U.2|F", hd=(0, 68)), P(0.26, (0.1, 0.74, 0.18, 34, 40), 32, 18, "F D.08|F D.12|F", "B.7 D.6|B.4 D.6", hd=(-4, -30)), P(0.44, (0.12, 0.74, 0.18, 40, 42), 38, 24, "F.8 D.5 I.3|F.6 D.7 I.4|D F", "B.7 D.5|B.4 D.6", hd=(-4, -32)), ready(0.85))
clip("li_rush",   # slides to a stop already pointing
     P(0.0, (0.12, 0.6, 0.1, 0, 20), 0, 20), P(0.12, (0.26, 0.86, 0.0, -30, 0), -16, -6, "B O.4|B O.2", "F U.05|F|F", hd=(0, 40)), P(0.32, (0.26, 0.86, -0.02, -32, 0), -18, -8, "B O.4|B O.2", "F U.2|F U.2|F U.3", hd=(0, 42)), ready(0.62))
clip("li_dodge",   # a palm where the elbow was a moment ago
     P(0.0, (0.14, 0.5, 0.0, -30, 0), -26, 6, "B.6 D.5 O.4|F U.3", TUCK), P(0.1, (0.12, 0.72, 0.18, 32, 34), 30, 10, "F|F|F.3 U", "B O.3|B O.2", hd=(0, -28)), P(0.26, (0.12, 0.72, 0.18, 34, 34), 32, 11, "F|F|F.3 U", "B O.3|B O.2", hd=(0, -28)), ready(0.55))
clip("li_air",   # hangs crooked and points down
     P(0.0, (0, 0.2, 0, -20, 0), -20, 0, "U O.3|U F.4", LOOSE, rl="D B.3|D.4 B", ll="F.8 D.2|D B.4"), P(0.12, (0, 0.2, 0, 20, 0), 20, 20, "F D.6|F D.7|F D.7", "U.6 B.5 O.5|U B.4", rl="D B.5|D.3 B", ll="F.8 U.1|D B.5"), P(0.26, (0, 0.2, 0, 22, 0), 22, 18, "F D.45|F D.5|F D.4", "U.6 B.5 O.5|U B.4", rl="D B.5|D.3 B", ll="F.8 U.1|D B.5"), P(0.5, (0, 0.3, 0, 0, 0), 0, 4, LOOSE, LOOSE, rl="D B.2|D B.5", ll="D F.4|D B.3"), air=True)
clip("li_poles",   # one to that side, one to this
     ready(0.0), P(0.12, (0.08, 0.46, -0.06, -34, 0), -30, 2, "B.7 O.6 U.2|F.2 U|U", LOOSE, hd=(0, 40)), P(0.22, (0.1, 0.6, 0.1, 24, 24), 24, 12, "F D.15|F D.2|F", "B.6 O.5|F.2 U.8"), P(0.34, (0.1, 0.6, 0.1, 26, 24), 26, 13, "F I.2 D.2|F I.3 D.2|F I", "B.6 O.5|F.2 U.8"), ready(0.62))
clip("li_poles_snap",   # claps the two together
     P(0.0, (0.06, 0.4, 0, 0, 0), 0, -6, "O U.15|O F.4 U.2|F", "O U.15|O F.4 U.2|F"), P(0.1, (0.14, 0.56, 0.08, 0, 14), 0, 12, "F O.2|F I.4|F", "F O.2|F I.4|F"), P(0.28, (0.14, 0.56, 0.08, 0, 14), 0, 13, "F O.2|F I.42|F", "F O.2|F I.42|F"), ready(0.6))
clip("li_flicker",   # arrives in a crouch, one hand still smoking
     P(0.0, (0.3, 0.6, 0.1, -20, 0), -14, 36, "B O.4|B O.2|B", "F.4 D.8|D F.2|D", hd=(-26, 0)), P(0.14, (0.26, 0.6, 0.06, -20, 0), -14, 28, "B O.5|B O.2 U.2|B", "F.4 D.8|D F.2|D", hd=(-22, 0)), ready(0.42))
clip("li_cage",   # drives a stake into the floor with the heel of the hand
     ready(0.0), P(0.18, (0.0, 0.36, -0.02, 0, 14), 0, -16, "U I.1|U F.2|U", "U I.1|U F.2|U", hd=(-16, 0)), P(0.36, (0.4, 0.6, 0.06, 0, 0), 0, 48, "D F.4|D|F D.2", "D F.4|D|F D.2", hd=(-24, 0)), P(0.58, (0.4, 0.6, 0.06, 0, 0), 0, 46, "D F.4|D|F D.2", "D F.4|D|F D.2", hd=(-26, 0)), ready(0.95))
clip("li_double",   # two fingers to the temple, and the world slows down
     ready(0.0), P(0.16, (0.12, 0.3, 0, 0, 0), 0, 16, "F.6 O.3|I.5 U.9 B.2|I", "D O.3|D F.2|D", hd=(16, 0)), P(0.4, (0.13, 0.3, 0, 0, 0), 0, 18, "F.6 O.3|I.5 U.9 B.2|I", "D O.3|D F.2|D", hd=(18, 0)), P(0.52, (0.05, 0.5, 0.0, 0, 0), 0, -10, "O D.4|O D.5|O", "O D.4|O D.5|O", hd=(-10, 0)), ready(0.85))
clip("li_rail_hold",   # one arm the barrel, the other the sight
     ready(0.0), P(0.18, (0.1, 0.56, -0.02, 34, 0), 30, 2, "F|F|F", "F.6 D.3 I.5|F I.3 U.2|F", hd=(0, -40)), P(1.0, (0.14, 0.6, -0.08, 36, 0), 32, -3, "F U.02|F|F", "F.6 D.2 I.5|F I.3 U.2|F", hd=(0, -44)), P(1.5, (0.14, 0.6, -0.09, 36, 0), 32, -4, "F U.02|F|F", "F.6 D.2 I.5|F I.3 U.2|F", hd=(0, -44)))
clip("li_rail",   # the arm kicks up and he rides it back
     P(0.0, (0.12, 0.6, 0.0, 36, 0), 32, 4, "F|F|F", "F.6 D.3 I.5|F I.3 U.2|F", hd=(0, -42)), P(0.07, (0.12, 0.66, -0.2, 44, 0), 38, -20, "F U.6|F.6 U.8|U F", "F.4 D.6 I.3|F D.3", hd=(0, -40)), P(0.26, (0.16, 0.7, -0.24, 40, 0), 34, -16, "F U.45|F U.6|U F", "F.4 D.6 I.3|F D.3", hd=(0, -40)), ready(0.8))
clip("li_zipper",   # draws a line down the sky with one hand, and tears it open with both
     ready(0.0), P(0.3, (0.0, 0.36, -0.04, -10, 14), -8, -20, "U F.2|U|U", "D O.4|D F.2", hd=(-26, 0)), P(0.6, (0.0, 0.36, -0.04, -10, 14), -8, -22, "U F.2|U|U", "D O.4|D F.2", hd=(-28, 0)), P(0.74, (0.22, 0.7, 0.14, 20, 24), 18, 26, "F D.5|F D.7|D F", "B.7 O.5|B U.4", hd=(-18, 0)),
     P(1.2, (0.24, 0.6, 0.06, 0, 0), 0, 12, "F D.3|F I.4|F", "F D.3|F I.4|F"), P(1.4, (0.14, 0.6, 0.0, 0, 0), 0, -14, "O F.2|O F.2|O", "O F.2|O F.2|O", hd=(-12, 0)), P(1.7, (0.14, 0.6, 0.0, 0, 0), 0, -16, "O F.1|O F.1|O", "O F.1|O F.1|O", hd=(-12, 0)), ready(2.1))

# ================================================================ shadow: folded low, all fingers

CLAW = "O.4 D.6 F.4|F U.3 I.2|F D.4"
clip("sh_l1",
     P(0.0, (0.16, 0.44, 0, 0, 0), 0, 24, CLAW, CLAW, hd=(-14, 0)), P(0.07, (0.2, 0.5, -0.04, -32, 0), -32, 24, "B.4 O.8 U.4|U.6 B.4 O.3|B U", CLAW, hd=(-14, 24)), P(0.15, (0.22, 0.66, 0.14, 26, 24), 30, 34, "F D.3|F D.5 I.3|D F", "B.7 O.5|B.2 D.6", hd=(-24, -20)),
     P(0.26, (0.23, 0.66, 0.14, 34, 26), 40, 38, "F.5 D.7 I.6|D.6 I.8|D", "B.7 O.5|B.2 D.6", hd=(-26, -26)), P(0.46, (0.14, 0.44, 0, 0, 0), 0, 20, CLAW, CLAW, hd=(-12, 0)))
clip("sh_l2",   # the other claw, from the floor up
     P(0.0, (0.16, 0.44, 0, 10, 0), 10, 24, CLAW, CLAW, hd=(-14, 0)), P(0.07, (0.32, 0.5, 0.0, 28, 0), 32, 40, CLAW, "D B.5|D B.3|D", hd=(-26, -20)), P(0.16, (0.12, 0.6, 0.14, -24, 24), -28, 10, "B.6 O.6|D.7 B.3", "F U.2|F.4 U|U F.4", hd=(-14, 20)),
     P(0.27, (0.08, 0.6, 0.14, -32, 28), -38, 2, "B.6 O.6|D.7 B.3", "F.4 U I.2|U B.3 I.3|U B", hd=(-14, 26)), P(0.47, (0.14, 0.44, 0, 0, 0), 0, 20, CLAW, CLAW, hd=(-12, 0)))
clip("sh_l3",   # both hands through and apart
     P(0.0, (0.16, 0.44, 0, 0, 0), 0, 24, CLAW, CLAW), P(0.1, (0.26, 0.5, -0.06, 0, 0), 0, 30, "I.7 F.4 D.3|I F.2 U.3", "I.7 F.4 U.1|I F.2 U.3", hd=(-18, 0)), P(0.2, (0.2, 0.7, 0.16, 0, 26), 0, 26, "F O.6|O F.8|O", "F O.6|O F.8|O", hd=(-20, 0)),
     P(0.33, (0.2, 0.7, 0.16, 0, 26), 0, 20, "O F.2|O|O D.4", "O F.2|O|O D.4", hd=(-18, 0)), P(0.56, (0.14, 0.44, 0, 0, 0), 0, 20, CLAW, CLAW, hd=(-12, 0)))
clip("sh_l4",   # folds up, tumbles over, and comes down with both
     P(0.0, (0.3, 0.4, 0, 0, 0), 0, 40, CLAW, CLAW), P(0.12, (0, 0.1, 0, 0, 0), 0, 40, "U.6 F.6|U B.4", "U.6 F.6|U B.4", rl="F U.3|D.3 B", ll="F U.3|D.3 B", z=0.35, spin=[("x", 100)]), P(0.24, (0, 0.1, 0, 0, 0), 0, 40, "U|U B.6", "U|U B.6", rl="F U.2|D.3 B", ll="F U.2|D.3 B", z=0.45, spin=[("x", 240)]),
     P(0.38, (0.32, 0.7, 0.14, 0, 10), 0, 42, "F.7 D.7|F.3 D|D", "F.7 D.7|F.3 D|D", hd=(-26, 0), spin=[("x", 360)]), P(0.56, (0.36, 0.7, 0.14, 0, 10), 0, 50, "F.3 D.9 O.3|D O.4 B.2|D", "F.3 D.9 O.3|D O.4 B.2|D", hd=(-30, 0), spin=[("x", 360)]), P(0.92, (0.14, 0.44, 0, 0, 0), 0, 20, CLAW, CLAW, spin=[("x", 360)]), air=True)
clip("sh_rush",   # on all fours, then off the ground at the throat
     P(0.0, (0.3, 0.6, 0.1, 0, 20), 0, 50, "D F.4|D F.2", "D F.4|D F.2", hd=(-36, 0)), P(0.12, (0, 0.1, 0.1, 0, 0), 0, 26, "F U.4|F U.5|F D.4", "F U.4|F U.5|F D.4", rl="B D.5|B D.2|B", ll="B.7 D.7|B D.3", z=0.22, hd=(-26, 0)),
     P(0.25, (0, 0.1, 0.1, 0, 0), 0, 38, "F.7 D.6 I.2|F.3 D I.3|D", "F.7 D.6 I.2|F.3 D I.3|D", rl="F.4 D.8|D B.7", ll="F.6 D.7|D B.7", z=0.2, hd=(-26, 0)), P(0.42, (0.34, 0.5, 0, 0, 0), 0, 44, "D F.3|D", "D F.3|D", hd=(-30, 0)), P(0.7, (0.14, 0.44, 0, 0, 0), 0, 20, CLAW, CLAW), air=True)
clip("sh_dodge",   # up out of the floor behind the claw
     P(0.0, (0.44, 0.5, 0, -30, 0), -30, 54, "D B.4|D B.2", "D F.2|D", hd=(-30, 0)), P(0.13, (0.06, 0.64, 0.16, 30, 30), 30, -4, "F.6 U.7|U F.3|U F.3", "B.7 D.5|B.3 D.7", hd=(-18, -20)), P(0.28, (0.04, 0.64, 0.16, 36, 32), 38, -12, "U F.2 I.3|U B.4 I.3|B", "B.7 D.5|B.3 D.7", hd=(-16, -24)), P(0.56, (0.14, 0.44, 0, 0, 0), 0, 20, CLAW, CLAW))
clip("sh_air",   # wrapped round itself, unwinding downward
     P(0.0, (0, 0.1, 0, 0, 0), -30, 30, "I F.3|I", "I F.3|I", rl="F.8 D.3|D B.8", ll="F.7 D.4|D B.8", spin=yaw(-60)), P(0.14, (0, 0.1, 0, 0, 0), 0, 34, "F.7 D.7 O.2|F.5 D.9|D", "O.9 B.4|O U.3", rl="B D.5|B U.2", ll="F.5 D.7|D B.7", spin=yaw(-230)),
     P(0.27, (0, 0.1, 0, 0, 0), 14, 36, "D F.3 I.5|D I.5|D", "F.7 D.6|F.4 D.9|D", rl="B D.5|B U.2", ll="F.5 D.7|D B.7", spin=yaw(-360)), P(0.5, (0, 0.3, 0, 0, 0), 0, 10, LOOSE, LOOSE, rl="D B.2|D B.5", ll="D F.4|D B.3", spin=yaw(-360)), air=True)
clip("sh_feathers",   # a cloak swept open, and what was under it
     P(0.0, (0.14, 0.44, 0, 0, 0), 0, 16, CLAW, CLAW), P(0.13, (0.22, 0.5, -0.1, -40, 0), -36, 20, "I.8 F.4|I B.3 U.3|I", "I.6 F.5|I U.3", hd=(0, 50)), P(0.25, (0.18, 0.7, 0.14, 24, 26), 28, 20, "F O.4|F O.6|F O", "B O.6|B O.3", hd=(-14, -14)), P(0.42, (0.18, 0.7, 0.14, 30, 26), 36, 18, "O F.4|O F.1|O", "B O.6|B O.3", hd=(-14, -20)), P(0.7, (0.1, 0.4, 0, 0, 0), 0, 14, CLAW, CLAW))
clip("sh_behind",   # one hand over the mouth, one through the ribs
     P(0.0, (0.16, 0.5, 0, -24, 0), -26, 14, "B.6 D.6|F D.2", "F.8 U.5 O.2|F.5 I.7 U.2|I"), P(0.1, (0.16, 0.66, 0.16, 26, 26), 26, 14, "F D.2|F D.1|F", "F.7 U.5 O.3|I.8 B.3 U.2|I", hd=(-8, -20)), P(0.3, (0.16, 0.66, 0.16, 28, 26), 28, 16, "F D.2|F D.1|F", "F.7 U.5 O.3|I.8 B.5 U.2|I", hd=(-8, -20)), P(0.6, (0.12, 0.44, 0, 0, 0), 0, 16, CLAW, CLAW))
clip("sh_moon",   # poured past, flat to the floor
     P(0.0, (0.3, 0.7, 0.1, -10, 20), 0, 50, "B O.3|B U.2", "B O.3|B U.2", hd=(-30, 0)), P(0.08, (0.4, 0.8, 0.1, 0, 30), 0, 64, "B U.5 O.2|B U.4|B", "B U.5 O.2|B U.4|B", hd=(-46, 0)), P(0.24, (0.4, 0.8, 0.1, 0, 30), 0, 62, "B U.5 O.2|B U.4|B", "B U.5 O.2|B U.4|B", hd=(-46, 0)), P(0.4, (0.24, 0.5, 0, 0, 0), 0, 34, CLAW, CLAW, hd=(-20, 0)), P(0.56, (0.12, 0.44, 0, 0, 0), 0, 16, CLAW, CLAW))
clip("sh_grave",   # ten fingers dug into nothing, and hauled
     P(0.0, (0.14, 0.44, 0, 0, 0), 0, 16, CLAW, CLAW), P(0.18, (0.06, 0.4, -0.08, 0, 0), 0, -16, "U O.5 F.2|U I.2|F U", "U O.5 F.2|U I.2|F U", hd=(-10, 0)), P(0.36, (0.4, 0.62, 0.1, 0, 0), 0, 54, "F.4 D|D F.1|D", "F.4 D|D F.1|D", hd=(-32, 0)), P(0.62, (0.4, 0.62, 0.1, 0, 0), 0, 52, "F.4 D|D F.1|D", "F.4 D|D F.1|D", hd=(-32, 0)),
     P(0.82, (0.14, 0.6, -0.12, 0, 0), 0, 4, "B.3 O.4 D.6|F U.5|U", "B.3 O.4 D.6|F U.5|U", hd=(-12, 0)), P(1.15, (0.12, 0.44, 0, 0, 0), 0, 16, CLAW, CLAW))
clip("sh_skin",   # steps back out of his own shape
     P(0.0, (0.14, 0.44, 0, 0, 0), 0, 16, "I.8 F.4|I U.3", "I.8 F.4|I U.3"), P(0.14, (0.2, 0.3, -0.12, 0, 0), 0, 30, "I F.2|I|I", "I F.2|I|I", hd=(24, 0)), P(0.3, (0.1, 0.5, -0.1, 0, 0), 0, -14, "O B.3|O B.4|B", "O B.3|O B.4|B", hd=(-10, 0)), P(0.6, (0.12, 0.44, 0, 0, 0), 0, 16, CLAW, CLAW))
clip("sh_arm_hold",   # one arm wound back, the shadow running up it
     P(0.0, (0.14, 0.44, 0, 0, 0), 0, 16, CLAW, CLAW), P(0.2, (0.22, 0.6, -0.12, -46, 0), -34, 16, "B D.2 O.3|B U.3|B", "F D.1|F U.2|F U", hd=(-10, 66)), P(1.1, (0.26, 0.64, -0.18, -52, 0), -40, 20, "B D.1 O.2|B U.3|B", "F D.1|F U.2|F U", hd=(-12, 74)))
clip("sh_arm",   # thrown to its full length, caught, and dragged in
     P(0.0, (0.24, 0.64, -0.18, -50, 0), -40, 18, "B D.1 O.2|B U.3|B", "F D.1|F U.2|F U", hd=(-12, 74)), P(0.09, (0.2, 0.84, 0.22, 36, 38), 34, 24, "F|F|F D.3", "B O.4|B O.2", hd=(-14, -34)), P(0.3, (0.2, 0.84, 0.22, 36, 38), 34, 24, "F|F|F D.5", "B O.4|B O.2", hd=(-14, -34)),
     P(0.46, (0.24, 0.6, -0.16, -30, 0), -28, 4, "B.6 O.4 D.4|F.6 U.5|U", "F.8 D.2|F.6 U.5|F", hd=(-8, 40)), P(0.8, (0.12, 0.44, 0, 0, 0), 0, 16, CLAW, CLAW))
clip("sh_last",   # snuffs the light between two fingers; then he is everywhere
     P(0.0, (0.1, 0.4, 0, 0, 0), 0, 10, CLAW, CLAW), P(0.3, (0.06, 0.36, 0, 0, 0), 0, -4, "F.8 U.4 O.1|F.3 U I.2|F U", "D O.3|D F.1", hd=(6, 0)), P(0.6, (0.06, 0.36, 0, 0, 0), 0, -2, "F.8 U.3 I.1|F.3 U I.3|I", "D O.3|D F.1", hd=(12, 0)), P(0.75, (0.3, 0.6, 0.1, 0, 20), 0, 44, "B O.4|B U.2", "B O.4|B U.2", hd=(-30, 0)), P(0.95, (0.3, 0.6, 0.1, 0, 20), 0, 44, "B O.4|B U.2", "B O.4|B U.2", hd=(-30, 0)))

# ================================================================ steel: the sword leads and the body goes after it

def G(t, hips, tw, ln, out, fore, blade, **more):
    """Both hands on the grip: where the arms point, the forearms, and the blade."""
    side = {"out": way(out, 1), "fore": way(fore, 1), "blade": way(blade, 1)}
    text_keys = {k: more.pop(k) for k in ("r", "l") if k in more}
    base = P(t, hips, tw, ln, **more, **text_keys)[1]
    def pose():
        base_spin = more.get("spin")
        base()
        if "r" not in text_keys:
            grip(side["out"], side["fore"], side["blade"])
        del base_spin
    return (t, pose)

HOLD = ("F.6 D.6", "F U.3", "F.6 U.8")
clip("st_l1",   # from the right shoulder down across
     G(0.0, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD), G(0.2, (0.1, 0.54, -0.12, -38, 0), -34, -4, "U.6 O.7 B.2", "U B.4", "U.5 B O.2", hd=(0, 56)), G(0.36, (0.22, 0.76, 0.16, 20, 28), 18, 22, "F D.25", "F D.4", "F D.3", hd=(-10, -10)),
     G(0.52, (0.26, 0.76, 0.16, 30, 28), 32, 28, "F.4 D.7 I.5", "D.7 I.7", "I D.5 B.3", hd=(-10, -20)), G(0.8, (0.14, 0.5, 0, 10, 0), 10, 12, "F.4 D.7 I.4", "F.5 D.4 I.6", "I D.2"))
clip("st_l2",   # the same line, coming back up
     G(0.0, (0.16, 0.5, 0, 16, 0), 20, 14, "F.4 D.7 I.5", "D.6 I.8", "I D.4"), G(0.14, (0.26, 0.56, -0.06, 30, 0), 38, 24, "D.7 I.7 B.1", "D.4 I.9 B.3", "I B.6 D.2", hd=(0, -40)), G(0.3, (0.14, 0.72, 0.14, -14, 22), -14, 4, "F D.05", "F U.1", "F U.1", hd=(-6, 10)),
     G(0.46, (0.08, 0.72, 0.14, -34, 26), -34, -6, "O.8 U.4 F.2", "O.6 U.8", "O U.5 B.5", hd=(-6, 32)), G(0.76, (0.1, 0.46, 0, -10, 0), -10, 4, "O.5 F.4 U.1", "F.3 U.9", "U O.3"))
clip("st_l3",   # round once, blade flat, low
     G(0.0, (0.12, 0.46, 0, -10, 0), -10, 6, "O.5 F.4", "F.3 U.8", "U B.4"), G(0.13, (0.18, 0.4, 0, 0, 0), -30, 10, "O.8 D.2", "O B.3", "O B.6", spin=yaw(-20)), G(0.26, (0.22, 0.4, 0, 0, 0), 14, 14, "F.8 O.4 D.2", "F.8 O.4", "F O.3", spin=yaw(90)),
     G(0.39, (0.22, 0.4, 0, 0, 0), 24, 14, "F D.2", "F I.3", "F I.4", spin=yaw(220)), G(0.52, (0.24, 0.6, 0.06, 0, 0), 30, 16, "F.7 I.6 D.2", "I F.4", "I B.1", spin=yaw(330)), G(0.92, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD, spin=yaw(360)), air=True)
clip("st_l4",   # up on the toes, then all of it, straight down
     G(0.0, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD), G(0.24, (-0.02, 0.4, -0.08, 0, 26), 0, -26, "U B.2", "U B.6", "B U.2", hd=(-14, 0)), G(0.36, (-0.02, 0.44, -0.04, 0, 30), 0, -28, "U B.2", "U B.6", "B U.1", hd=(-14, 0)),
     G(0.48, (0.34, 0.86, 0.2, 0, 24), 0, 40, "F.8 D.5", "F D.7", "F D.35", hd=(-24, 0)), G(0.78, (0.36, 0.86, 0.2, 0, 24), 0, 44, "F.7 D.6", "F.9 D.8", "F D.4", hd=(-26, 0)), G(1.25, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))
clip("st_rush",   # a lance made of a whole man
     G(0.0, (0.18, 0.7, 0.1, -20, 20), -20, 20, "O.4 B.4 D.5", "F D.1", "F"), G(0.12, (0.22, 0.7, 0.05, -34, 10), -30, 18, "O.4 B.7 D.4", "F.8 U.1", "F", hd=(-8, 50)), G(0.26, (0.22, 0.96, 0.26, 26, 40), 24, 24, "F D.05", "F", "F", hd=(-14, -20)), G(0.48, (0.24, 0.96, 0.26, 28, 40), 26, 26, "F D.08", "F", "F", hd=(-14, -22)), G(0.85, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))
clip("st_dodge",   # the pivot becomes the cut
     G(0.0, (0.22, 0.4, 0, 0, 0), -26, 12, "O.7 D.4", "O B.4", "O B.7", spin=yaw(-30)), G(0.12, (0.24, 0.4, 0, 0, 0), 0, 14, "O.7 F.6", "F.6 O.7", "O F.6", spin=yaw(60)), G(0.24, (0.22, 0.6, 0.04, 0, 0), 30, 12, "F I.2 U.1", "F.6 I.7", "I F.5", spin=yaw(200)), G(0.4, (0.2, 0.6, 0.04, 0, 0), 34, 10, "I.7 F.6 U.1", "I", "I B.4", spin=yaw(320)), G(0.75, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD, spin=yaw(360)), air=True)
clip("st_wheel",   # three turns on the heel, the blade held out by its own weight
     G(0.0, (0.14, 0.46, 0, -20, 0), -26, 6, "O.8 D.1", "O B.3", "O B.5"), *[G(0.16 + 0.11 * i, (0.2, 0.36, 0, 0, 0), 12, 10, "F O.5", "F O.4", "F O.3", spin=yaw(90 + 120 * i)) for i in range(9)],
     G(1.28, (0.26, 0.7, 0.1, 0, 0), 26, 20, "F.7 I.6 D.2", "I F.4", "I B.1", spin=yaw(1110)), G(1.6, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD, spin=yaw(1080)), air=True)
clip("st_vault",   # the point in the ground, and over the top of it
     G(0.0, (0.2, 0.6, 0.1, 0, 20), 0, 30, "F D.5", "F.4 D", "D F.2"), G(0.12, (0, 0.1, 0, 0, 0), 0, 30, "D F.3", "D", "D", rl="B U.1|B U.2", ll="B D.2|B U.2", z=0.4, spin=[("x", 60)]), G(0.28, (0, 0.1, 0, 0, 0), 0, 10, "F U.3", "F U.4", "U F.2", rl="F U.2|D.5 B.6", ll="F U.3|D.5 B.5", z=0.6, spin=[("x", 200)]),
     G(0.42, (0, 0.1, 0, 0, 0), 0, -20, "U", "U B.5", "B U.3", rl="D F.3|D B.5", ll="F.7 D.5|D B.4", z=0.5, spin=[("x", 345)]), G(0.6, (0, 0.1, 0, 0, 0), 0, -22, "U", "U B.5", "B U.3", rl="D F.3|D B.5", ll="F.7 D.5|D B.4", z=0.3, spin=[("x", 360)]), air=True)
clip("st_vault_land",
     G(0.0, (0.1, 0.5, 0, 0, 0), 0, -10, "U F.3", "U B.2", "U B.4"), G(0.07, (0.38, 0.86, 0.18, 0, 20), 0, 42, "F.8 D.5", "F D.8", "F D.4", hd=(-24, 0)), G(0.34, (0.38, 0.86, 0.18, 0, 20), 0, 44, "F.8 D.6", "F D.8", "F D.45", hd=(-26, 0)), G(0.75, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))
clip("st_harvest",   # the blade upright before his face, humming; then round
     G(0.0, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD), G(0.2, (0.2, 0.5, 0, 0, 0), 0, 0, "F D.2", "F.4 U.9", "U", hd=(-6, 0)), G(0.62, (0.24, 0.54, 0, 0, 0), 0, 0, "F.9 D.1", "F.3 U.9", "U", hd=(-8, 0)), G(0.72, (0.22, 0.46, 0, 0, 0), -30, 8, "O.8 D.1", "O B.3", "O B.6", spin=yaw(-20)),
     G(0.84, (0.24, 0.46, 0, 0, 0), 14, 14, "F O.4", "F O.3", "F O.2", spin=yaw(100)), G(0.96, (0.24, 0.46, 0, 0, 0), 24, 14, "F", "F I.3", "F I.4", spin=yaw(230)), G(1.08, (0.26, 0.6, 0.06, 0, 0), 30, 16, "F.7 I.6", "I F.4", "I", spin=yaw(345)), G(1.5, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD, spin=yaw(360)), air=True)
clip("st_splinter",   # strikes the flat with a knuckle; it answers in seven pieces
     G(0.0, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD), P(0.18, (0.14, 0.5, -0.02, -16, 0), -14, 2, "F.7 D.4 O.1|F.2 U.9|U", "O.6 F.4 U.2|I.5 U.7|I"), P(0.3, (0.14, 0.5, 0.0, -10, 0), -8, 4, "F.7 D.4 O.1|F.2 U.9|U", "F.8 U.3 O.1|I.9 F.3 U.2|I"), P(0.5, (0.08, 0.5, 0.0, -10, 0), -10, -10, "F.7 D.2 O.2|F.2 U|U", "O.9 U.4|O U.6|O", hd=(-12, 0)), G(0.85, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))
clip("st_splinter_go",
     G(0.0, (0.1, 0.5, -0.06, -24, 0), -22, 0, "O.5 U.5", "U B.3", "U B.4"), G(0.12, (0.16, 0.76, 0.16, 20, 28), 18, 16, "F U.05", "F", "F"), G(0.32, (0.16, 0.76, 0.16, 20, 28), 18, 17, "F U.05", "F", "F"), G(0.65, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))
clip("st_long_hold",   # drawn back along the hip, longer than it should be
     G(0.0, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD), G(0.22, (0.22, 0.62, -0.12, -46, 0), -34, 10, "O.6 D.5 B.3", "B.5 D.3 O.5", "B O.2", hd=(-6, 64)), G(1.1, (0.28, 0.66, -0.16, -52, 0), -40, 13, "O.6 D.5 B.4", "B.6 D.3 O.5", "B O.1", hd=(-8, 74)))
clip("st_long",
     G(0.0, (0.28, 0.66, -0.16, -52, 0), -40, 13, "O.6 D.5 B.4", "B.6 D.3 O.5", "B O.1", hd=(-8, 74)), G(0.1, (0.24, 0.86, 0.14, 0, 24), 0, 16, "F O.4", "F O.4", "F O.3", hd=(-10, 0)), G(0.2, (0.24, 0.86, 0.18, 34, 30), 34, 18, "F I.5", "I F.6", "I F.2", hd=(-10, -34)), G(0.42, (0.24, 0.86, 0.18, 40, 30), 42, 18, "I.8 F.5", "I B.2", "I B.5", hd=(-10, -40)), G(0.85, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))
clip("st_thousand",   # the sword raised to call the others, and pointed
     G(0.0, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD), P(0.3, (0.0, 0.4, -0.04, -8, 10), -6, -16, "U F.1|U|U", "D O.4|D F.1", hd=(-24, 0)), P(0.7, (0.0, 0.4, -0.04, -8, 10), -6, -18, "U F.1|U|U", "D O.4|D F.1", hd=(-26, 0)), P(0.86, (0.2, 0.8, 0.18, 26, 28), 24, 18, "F U.05|F|F", "B.7 O.6|B U.4", hd=(-10, -20)),
     P(1.7, (0.22, 0.8, 0.18, 28, 28), 26, 20, "F U.05|F|F", "B.7 O.6|B U.4", hd=(-10, -22)), G(1.95, (0.0, 0.5, -0.06, 0, 20), 0, -22, "U B.2", "U B.5", "B U.3", hd=(-12, 0)), G(2.08, (0.36, 0.86, 0.2, 0, 24), 0, 42, "F.8 D.6", "F D.8", "F D.4", hd=(-24, 0)), G(2.4, (0.36, 0.86, 0.2, 0, 24), 0, 44, "F.8 D.6", "F D.8", "F D.4", hd=(-24, 0)), G(2.8, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))

# ================================================================ stepping out of the way

clip("dg_fire", P(0.0, (0.24, 0.6, 0.1, -20, 20), -10, 34, "B D.4|B D.2", "F.5 U.3|F.3 U"), P(0.09, (0.26, 0.4, 0.1, -26, 0), -16, 38, "B D.3 O.3|B D.1|B", "F.6 D.2 I.3|F.2 U I.2", rl="B D.45|B D.2|B", ll="F.8 D.5|D B.4", hd=(-24, 10)), P(0.24, (0.26, 0.4, 0.1, -26, 0), -16, 36, "B D.3 O.3|B D.1|B", "F.6 D.2 I.3|F.2 U I.2", rl="B D.45|B D.2|B", ll="F.8 D.5|D B.4", hd=(-24, 10)), ready(0.42), air=True)
clip("dg_water", P(0.0, (0.24, 0.6, 0, -20, 0), 0, 14, LOOSE, LOOSE), P(0.1, (0.5, 0.2, -0.05, -14, 0), 0, -22, "B.5 D.8|B.6 D.8|B", "F.7 U.2 O.3|F U.3|F D.3", rl="F.4 D.3 O.3|D.4 B", ll="F D.3|F D.28|F U.6", hd=(14, 0)), P(0.36, (0.5, 0.2, -0.05, -14, 0), 0, -18, "B.5 D.8|B.6 D.8|B", "F.7 U.2 O.3|F U.3|F D.3", rl="F.4 D.3 O.3|D.4 B", ll="F D.3|F D.28|F U.6", hd=(12, 0)), P(0.5, (0.22, 0.4, 0, 0, 0), 0, 18, LOOSE, LOOSE), ready(0.66), air=True)
clip("dg_earth", P(0.0, (0.24, 0.6, 0.06, 20, 10), 12, 22), P(0.1, (0.32, 0.8, 0.14, 48, 24), 24, 30, "F.4 D.7 I.4|I U.3|I", "F.6 D.3 I.4|I U.4|I", hd=(6, -46)), P(0.3, (0.32, 0.8, 0.14, 50, 24), 26, 30, "F.4 D.7 I.4|I U.3|I", "F.6 D.3 I.4|I U.4|I", hd=(6, -46)), ready(0.52))
clip("dg_air", P(0.0, (0.1, 0.4, 0, 0, 0), 0, 10, WIDE, WIDE), P(0.12, (0, 0.2, 0, 0, 0), 0, 0, "O U.4|O U.2", "O U.4|O U.2", rl="O.8 D.6|O.6 D.8", ll="O.8 D.6|O.6 D.8", z=0.2, spin=[("x", 100)]), P(0.24, (0, 0.2, 0, 0, 0), 0, 0, "O U.4|O U.2", "O U.4|O U.2", rl="F.7 O.5|F.3 D.8", ll="O.8 D.6|O.6 D.8", z=0.25, spin=[("x", 230)]), P(0.38, (0, 0.2, 0, 0, 0), 0, 0, WIDE, WIDE, rl="D F.4|D B.3", ll="D B.2|D B.5", z=0.1, spin=[("x", 350)]), P(0.58, (0.05, 0.32, 0, 0, 0), spin=[("x", 360)]), air=True)
clip("dg_lightning", P(0.0, (0.14, 0.7, 0.12, 0, 30), 0, 30, "B O.2|B|B", "B O.2|B|B", hd=(-22, 0)), P(0.1, (0.12, 0.84, 0.14, 0, 34), 0, 34, "B O.15|B|B", "B O.15|B|B", hd=(-26, 0)), P(0.18, (0.24, 0.6, -0.08, -10, 0), -8, 4, "O.7 D.5|O F.4 D.3", "O.7 D.5|O F.4 D.3"), ready(0.36))
clip("dg_shadow", P(0.0, (0.3, 0.6, 0.06, 0, 20), 0, 44, "B O.3|B", "B O.3|B", hd=(-28, 0)), P(0.08, (0.44, 0.7, 0.08, 0, 24), 0, 66, "B U.4 O.4|B U.2|B", "B U.4 O.4|B U.2|B", hd=(-46, 0)), P(0.2, (0.44, 0.7, 0.08, 0, 24), 0, 64, "B U.4 O.4|B U.2|B", "B U.4 O.4|B U.2|B", hd=(-46, 0)), P(0.4, (0.14, 0.44, 0, 0, 0), 0, 18, CLAW, CLAW))
clip("dg_steel", P(0.0, (0.18, 0.4, 0, 0, 0), -20, 14, "O.7 D.5|O D.3", "F.5 I.4 D.3|I U.3"), P(0.12, (0.26, 0.36, 0, 0, 0), -12, 18, "O D.2|O D.2 B.3|O", "F.4 I.6|I", spin=yaw(-120)), P(0.24, (0.24, 0.36, 0, 0, 0), -8, 16, "O D.2|O D.2 B.3|O", "F.4 I.6|I", spin=yaw(-250)), P(0.36, (0.16, 0.46, 0, 0, 0), 0, 10, LOOSE, LOOSE, spin=yaw(-350)), P(0.52, (0.05, 0.32, 0, 0, 0), spin=yaw(-360)), air=True)
clip("long_jump", P(0.0, (0.2, 0.7, 0.1, 0, 30), 0, 24, "B D.5|B D.2", "F U.2|F U.4"), P(0.12, (0, 0.2, 0, -10, 0), -8, 14, "B O.6|B O.4", "F U.6 O.3|F U.5", rl="B D.45|B D.35|B", ll="F U.05|F D.35|F U.3", hd=(-14, 0)), P(0.45, (0, 0.2, 0, -10, 0), -8, 16, "O B.4|O B.2", "F U.3 O.6|F U.3", rl="B D.5|B D.4|B", ll="F D.15|F.7 D.5|F U.3", hd=(-14, 0)), P(0.72, (0, 0.3, 0, 0, 0), 0, 12, LOOSE, LOOSE, rl="D F.3|D B.4", ll="D F.5|D F.1"), air=True)
clip("vault", P(0.0, (0, 0.2, 0, 0, 0), 0, 26, "F.8 U.3|F D.3|F D", "F.8 U.3|F D.3|F D", rl="D B.2|D B.7", ll="F.6 D.6|D B.6"), P(0.14, (0, 0.2, 0, 20, 0), 14, 40, "D F.4|D|F D", "O U.4|O U.5", rl="F.9 U.2 O.3|F.5 D.7", ll="O.6 D.6 B.3|D.4 B", hd=(-24, 0)), P(0.3, (0, 0.2, 0, 24, 0), 14, 26, "D B.5|D", "O U.3|O U.4", rl="F D.1|F.4 D.8", ll="F.8 D.3|D B.7"), P(0.52, (0.16, 0.4, 0, 0, 0), 0, 18, LOOSE, LOOSE), air=True)

MOVES.update(KIT)
UNPLANTED |= AIRBORNE
PIVOT |= set(KIT) - AIRBORNE
