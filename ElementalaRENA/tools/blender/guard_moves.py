"""Guards, parries and the master's gestures (D91), in kit_moves.py's notation. Run by build_bending_anims.py after it.

gd_<element>    the held guard: raised in 0.09 s, then it breathes (looped from GUARD_LOOP on by a long tail)
pr_<element>    the parry: contact on frame one, the blow led away, the answer sent back at 0.14 s
gd_hit          a blow lands on the guard: the arms give, the heels dig in
ms_*            the master in the lessons: bow, talk, point, beckon, nod, wait
"""

HELD = 12.0


def held_guard(name, hips, tw, ln, r, l, r2, l2, **k):
    keys = [ready(0.0), P(0.09, hips, tw, ln, r, l, **k)]
    t = 1.1
    while t < HELD:
        low = (hips[0] + 0.012, *hips[1:])
        keys += [P(t, low, tw + 1, ln + 1, r2, l2, **k), P(t + 1.0, hips, tw, ln, r, l, **k)]
        t += 2.0
    clip(name, *keys)


# Fire boxes: tight high guard, elbows in
held_guard("gd_fire", (0.14, 0.46, -0.03, -8, 6), -6, 12, "F.55 D.7|U F.35 I.15|U", "F.7 D.5|U F.4 I.12|U",
           "F.55 D.68|U F.4 I.12|U", "F.72 D.46|U F.36 I.15|U", hd=(8, 6))
# Water: two soft palms, one leading, never quite still
held_guard("gd_water", (0.16, 0.5, -0.05, -14, 0), -10, 2, "F.8 D.3 O.15|F.7 U.7|U F.4", "F.5 D.7 O.2|F.8 I.4|F.6 U.8",
           "F.8 D.22 O.25|F.6 U.8|U F.4", "F.5 D.62 O.3|F.8 I.5 U.1|F.6 U.8")
# Earth: forearms crossed, sunk into the floor
held_guard("gd_earth", (0.26, 0.66, 0.02, 0, 0), 0, 14, "F.8 D.35 I.25|U.85 I.6 F.3|U", "F.75 D.4 I.25|U.85 I.6 F.4|U",
           "F.8 D.4 I.25|U.85 I.6 F.34|U", "F.75 D.45 I.25|U.85 I.6 F.44|U", hd=(10, 0))
# Air: side on, one long arm out, the other hand behind the back
held_guard("gd_air", (0.12, 0.5, -0.06, 40, 0), 16, -4, "F.95 U.05|F U.2|U F.3", "D.6 B.7 O.2|B.4 I.8 D.2|I",
           "F.95 U.12|F U.28|U F.3", "D.6 B.7 O.24|B.4 I.8 D.2|I", hd=(0, -44))
# Lightning: tall and narrow, two fingers up before the face
held_guard("gd_lightning", (0.08, 0.36, -0.03, 26, 0), 12, -3, "F.7 D.45 I.2|U F.25 I.1|U", "O.35 D.85 B.2|F.5 D.4 I.4|I",
           "F.7 D.4 I.2|U F.3 I.1|U", "O.38 D.85 B.2|F.5 D.4 I.44|I", hd=(2, -24))
# Shadow: low, arms folded over like a cloak
held_guard("gd_shadow", (0.24, 0.56, -0.04, -20, 10), -14, 26, "F.8 D.1 O.1|I.9 U.25 F.2|I", "F.6 D.6|I.8 U.5 F.3|I",
           "F.8 D.05 O.12|I.9 U.3 F.2|I", "F.6 D.55 O.05|I.8 U.55 F.3|I", hd=(-14, 16))
# Steel: both hands on the grip at the right hip, the blade slanting up across the body
STEEL_GUARD = ("F.75 D.35 O.2", "I.85 U.6 F.25", "F I.2")


def steel_guard(t, sink=0.0, back=0.0):
    return G(t, (0.2 + sink, 0.6, -0.02 - back, -18, 0), -16 - back * 40, 8 - back * 50, *STEEL_GUARD, hd=(4, 16))


clip("gd_steel", G(0.0, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD), steel_guard(0.09),
     *[steel_guard(1.1 + k, 0.012 * (1 - k % 2)) for k in range(11)])

clip("gd_hit",   # the blow goes through the arms into the back heel
     P(0.0, (0.16, 0.5, -0.04, -8, 0), -6, 8, "F.6 D.6|U F.4 I.2|U", "F.7 D.5|U F.4 I.2|U"),
     P(0.05, (0.26, 0.66, -0.16, -14, 0), -12, -6, "F.35 D.8 I.1|U.9 I.4|U", "F.4 D.75 I.1|U.9 I.4|U", hd=(12, 8)),
     P(0.14, (0.24, 0.66, -0.14, -12, 0), -10, 2, "F.45 D.75|U F.2 I.3|U", "F.5 D.7|U F.2 I.3|U", hd=(10, 6)),
     P(0.34, (0.16, 0.5, -0.04, -8, 0), -6, 10, "F.55 D.7|U F.35 I.15|U", "F.7 D.5|U F.4 I.12|U"))

# ---------------------------------------------------------------- parries

clip("pr_fire",   # slaps the fist down and is already hitting
     P(0.0, (0.14, 0.5, 0.02, 14, 0), 16, 12, TUCK, "F.8 D.4 I.2|F.6 D.6 I.4|D I"),
     P(0.06, (0.16, 0.54, 0.04, 20, 6), 22, 14, TUCK, "F.5 D.8 I.3|D.8 F.4 I.3|D"),
     P(0.14, (0.18, 0.7, 0.18, 34, 34), 36, 14, "F U.08|F U.04|F", FIST_HIP, hd=(-6, -30)),
     P(0.28, (0.18, 0.7, 0.18, 37, 34), 40, 16, "F I.1 U.08|F I.08|F", FIST_HIP, hd=(-6, -32)), ready(0.52))
clip("pr_water",   # takes the wrist round in a circle and gives it back
     P(0.0, (0.16, 0.5, -0.02, -10, 0), -12, 2, "F.7 U.3 O.2|F.6 U.6 I.4|I U", "F.6 D.4|F.7 U.4 I.4|U"),
     P(0.07, (0.24, 0.6, -0.14, -44, 0), -36, -8, "O.8 U.3 B.3|O.6 B.6 U.2|B O", "F.5 I.7 D.2|I.8 F.3|I", hd=(0, 44)),
     P(0.15, (0.18, 0.66, 0.14, 28, 26), 30, 14, "F O.1|F U.2|U F.3", "F O.15 D.15|F U.15|U F.3", hd=(-4, -26)),
     P(0.32, (0.18, 0.66, 0.16, 32, 26), 34, 16, "F U.06|F U.2|U F.3", "F O.12 D.1|F U.15|U F.3", hd=(-4, -30)), ready(0.6))
clip("pr_earth",   # it breaks on the forearm; the other fist comes up from the floor
     P(0.0, (0.26, 0.66, 0.04, -10, 0), -8, 10, FIST_HIP, "F.7 U.4|U I.5|U"),
     P(0.08, (0.3, 0.7, 0.04, -22, 0), -20, 8, "D.6 B.7 O.2|D F.5", "F.6 U.6 O.4|U.8 O.5|U", hd=(0, 20)),
     P(0.15, (0.2, 0.74, 0.14, 30, 24), 30, 0, "F.85 U.35|U.7 F.7|U", "D.7 B.6 O.4|F D.2", hd=(-6, -24)),
     P(0.34, (0.18, 0.74, 0.14, 34, 24), 34, -4, "F.7 U.6|U F.5|U", "D.7 B.6 O.4|F D.2", hd=(-8, -26)), ready(0.62))
clip("pr_air",   # turns with it, one full turn, and the wind goes back where it came from
     P(0.0, (0.1, 0.46, -0.04, 30, 0), 14, 0, "F.8 O.3|F O.4 U.3|U", WIDE),
     P(0.06, (0.12, 0.3, 0, 0, 10), 20, 0, "O U.2|O.8 U.6", WIDE, spin=yaw(120)),
     P(0.12, (0.12, 0.3, 0, 0, 10), 20, 2, "O U.2|O.8 F.4", "O U.1|O F.3", spin=yaw(265)),
     P(0.18, (0.12, 0.66, 0.12, 16, 22), 14, 8, "F U.1|F U.2|U F.5", "B.7 O.7 U.3|B O.4", spin=yaw(360), hd=(-4, -14)),
     P(0.36, (0.12, 0.66, 0.12, 20, 22), 18, 8, "F U.14|F U.26|U F.5", "B.7 O.7 U.4|B O.4", spin=yaw(360), hd=(-4, -18)), P(0.62, (0.05, 0.32, 0, 0, 0), spin=yaw(360)), air=True)
clip("pr_lightning",   # two fingers meet it; it runs through him and out of the other hand
     P(0.0, (0.08, 0.4, -0.02, 24, 0), 14, -2, "F U.1|F U.05|F", "O.4 D.8|F.4 D.5 I.4"),
     P(0.06, (0.1, 0.44, -0.04, 0, 0), 0, -8, "F.9 U.2 O.2|F.8 U.4|U", "O.8 U.3|U.8 O.3|U", hd=(-8, 0)),
     P(0.13, (0.1, 0.6, 0.08, -34, 16), -30, 4, "B.8 O.5 D.2|B O.3", "F U.08|F U.04|F", hd=(-4, 32)),
     P(0.3, (0.1, 0.6, 0.08, -36, 16), -33, 4, "B.8 O.5 D.1|B O.3", "F U.1|F U.06|F", hd=(-4, 34)), ready(0.52))
clip("pr_shadow",   # it passes through where he was; the hand is already at their throat
     P(0.0, (0.24, 0.5, -0.06, -30, 0), -22, 24, "F.6 D.4 I.4|I.8 U.4", "F.6 D.6|I.8 U.5"),
     P(0.07, (0.36, 0.6, -0.04, -52, 10), -38, 36, "B.6 D.6 O.3|B D.3", "F.4 D.6 I.4|I D.3", hd=(-20, 50)),
     P(0.14, (0.26, 0.86, 0.2, 40, 32), 34, 26, "F U.25|F U.35|F U", "B.8 O.5 U.2|B U.3", hd=(-26, -36)),
     P(0.32, (0.26, 0.86, 0.2, 42, 32), 36, 26, "F U.3|F U.4|F U", "B.8 O.5 U.3|B U.3", hd=(-26, -38)), ready(0.6))
clip("pr_steel",   # it rings off the flat; the blade rolls over it and comes back along the same line
     steel_guard(0.0), G(0.06, (0.24, 0.64, -0.12, -40, 0), -34, -4, "O.6 U.35 F.2", "B.5 U.8 I.3", "I", hd=(0, 40)),
     G(0.15, (0.24, 0.84, 0.18, 34, 28), 30, 18, "F D.1", "F I.3 U.1", "I F.2", hd=(-8, -30)),
     G(0.38, (0.24, 0.84, 0.18, 40, 28), 40, 18, "F.9 I.4 D.2", "I F.35 D.1", "I B.4", hd=(-8, -36)), G(0.7, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))

# ---------------------------------------------------------------- the master (and the student's answer)

BEHIND = "D.8 B.5 O.25|B.35 I.9 D.25|I"
SALUTE_R = "F.7 D.45 O.1|F.35 I.75 U.35|I U.2"   # fist into open palm before the chest
SALUTE_L = "F.7 D.45 O.1|F.35 I.75 U.35|U I.3"


def still(t, **k):
    return P(t, (0.0, 0.12, -0.02, 0, 0), 0, -2, BEHIND, BEHIND, **k)


clip("ms_wait",
     still(0.0), P(2.0, (0.006, 0.12, -0.02, 0, 0), 0, 0, BEHIND, BEHIND, hd=(2, 0)), still(4.0, hd=(0, 8)), P(6.0, (0.006, 0.12, -0.02, 0, 0), 0, 0, BEHIND, BEHIND, hd=(2, 4)),
     still(8.0, hd=(0, -6)), P(10.0, (0.006, 0.12, -0.02, 0, 0), 0, 0, BEHIND, BEHIND, hd=(2, 0)), still(12.0))
clip("ms_bow",
     ready(0.0), P(0.35, (0.0, 0.1, 0, 0, 0), 0, 0, SALUTE_R, SALUTE_L), P(0.55, (0.0, 0.1, 0, 0, 0), 0, 2, SALUTE_R, SALUTE_L),
     P(1.0, (0.02, 0.1, -0.06, 0, 0), 0, 36, SALUTE_R, SALUTE_L, hd=(20, 0)), P(1.45, (0.02, 0.1, -0.06, 0, 0), 0, 37, SALUTE_R, SALUTE_L, hd=(20, 0)),
     P(1.95, (0.0, 0.1, 0, 0, 0), 0, 0, SALUTE_R, SALUTE_L), P(2.2, (0.0, 0.1, 0, 0, 0), 0, -1, SALUTE_R, SALUTE_L), ready(2.6))
clip("ms_talk",   # one open hand, turned up, weighing the words
     still(0.0), P(0.4, (0.02, 0.16, 0, 6, 0), 6, 2, "F.45 D.85 O.2|F.85 U.3 O.15|F U.2", BEHIND, hd=(2, -4)),
     P(0.95, (0.02, 0.16, 0, 8, 0), 8, 4, "F.5 D.8 O.35|F.7 U.25 O.5|O F.5", BEHIND, hd=(6, -6)), P(1.5, (0.02, 0.16, 0, 5, 0), 5, 1, "F.45 D.85 O.2|F.8 U.45 O.1|F U.4", BEHIND, hd=(-2, 0)),
     P(2.1, (0.02, 0.16, 0, 6, 0), 6, 3, "F.5 D.8 O.3|F.75 U.3 O.35|O.4 F", BEHIND, hd=(3, -4)), still(2.8))
clip("ms_both",   # both hands: this, and this
     still(0.0), P(0.4, (0.03, 0.2, 0.01, 0, 0), 0, 3, "F.5 D.8 O.3|F.8 U.3 I.1|F U.5", "F.5 D.8 O.3|F.8 U.3 I.1|F U.5"),
     P(0.9, (0.03, 0.2, 0.01, 12, 0), 12, 4, "F.6 D.7 O.3|F.9 U.4|U F.4", "F.35 D.9 O.3|F.6 D.1 O.2|F", hd=(0, -10)),
     P(1.45, (0.03, 0.2, 0.01, -12, 0), -12, 4, "F.35 D.9 O.3|F.6 D.1 O.2|F", "F.6 D.7 O.3|F.9 U.4|U F.4", hd=(0, 10)),
     P(2.0, (0.03, 0.2, 0.01, 0, 0), 0, 2, "F.5 D.8 O.35|F.7 U.2 O.4|O.4 F U.3", "F.5 D.8 O.35|F.7 U.2 O.4|O.4 F U.3"), still(2.7))
clip("ms_point",
     still(0.0), P(0.28, (0.04, 0.24, 0.02, 14, 0), 16, 2, "F.5 D.6 O.3|U F.4", BEHIND, hd=(0, -12)), P(0.45, (0.05, 0.3, 0.05, 20, 8), 22, 5, "F U.06|F U.05|F", BEHIND, hd=(-4, -18)),
     P(1.3, (0.05, 0.3, 0.05, 20, 8), 22, 5, "F U.04|F U.04|F", BEHIND, hd=(-4, -18)), still(1.8))
clip("ms_beckon",   # side on, palm up: come
     ready(0.0), P(0.3, (0.12, 0.5, -0.04, 38, 0), 14, -2, "F.95 D.1|F U.15|F D.2", BEHIND, hd=(0, -44)), P(0.6, (0.12, 0.5, -0.04, 38, 0), 14, -2, "F.95 D.1|F U.2|U B.4", BEHIND, hd=(0, -44)),
     P(0.8, (0.12, 0.5, -0.04, 38, 0), 14, -2, "F.95 D.1|F U.15|F D.1", BEHIND, hd=(0, -44)), P(1.0, (0.12, 0.5, -0.04, 38, 0), 14, -2, "F.95 D.1|F U.2|U B.5", BEHIND, hd=(0, -44)),
     P(1.6, (0.12, 0.5, -0.04, 38, 0), 14, -2, "F.95 D.1|F U.18|U F.4", BEHIND, hd=(0, -44)), ready(2.0))
clip("ms_nod", still(0.0), still(0.2, hd=(-4, 0)), still(0.42, hd=(20, 0)), still(0.62, hd=(18, 0)), still(0.95, hd=(0, 0)), still(1.2))

MOVES.update(KIT)
UNPLANTED |= AIRBORNE
PIVOT |= set(KIT) - AIRBORNE
