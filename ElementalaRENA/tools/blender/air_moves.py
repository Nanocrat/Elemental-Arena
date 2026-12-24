"""Air strings, answers and airborne ultimates (D93), in kit_moves.py's notation. Run by build_bending_anims.py after it.

<el>_a1 _a2 _a3   three blows in the air at someone who was launched; the third drives them down
an_<element>      the answer to a dodge at the last moment
ua_<element>      the ultimate thrown from the air
vl_1 vl_2         Paper Sun's volleys: the ball struck in rhythm
"""

L_LOOSE = dict(rl="D F.3|D B.5", ll="D F.6|D B.2")
L_TUCK = dict(rl="F U.1|D.5 B", ll="F D.2|D.5 B")
L_SPLIT = dict(rl="B D.6|B D.1", ll="F.8 D.6|D B.6")
FLY = (0, 0.1, 0, 0, 0)

# ================================================================ fire: knee, turning heel, axe
clip("fi_a1",   # the knee goes up through the guard, the elbow follows it
     P(0.0, FLY, -14, 10, TUCK, "F.6 D.5|F U.6", **L_LOOSE),
     P(0.06, FLY, -22, 16, "D.7 B.6 O.3|F D.2", "F.8 U.3|F.4 U", rl="D B.7|D B", ll="D B.3|D B.6"),
     P(0.12, FLY, 20, -6, "D.6 B.8 O.3|D B.2", "D.7 B.5 O.4|F.3 D", rl="F U.45|D B.55", ll="D B.4|D B.4", hd=(-6, -10), z=0.05),
     P(0.19, FLY, 34, 6, "F.8 U.4 I.2|I.9 U.4|I", "D.6 B.7 O.4|D", rl="F U.2|D B.7", ll="D B.4|D B.4", hd=(0, -22), z=0.05),
     P(0.4, FLY, 0, 6, **L_LOOSE), air=True)
clip("fi_a2",   # round the hip, heel first
     P(0.0, FLY, 20, 6, "I.6 F.6|I U.3", TUCK, **L_TUCK),
     P(0.07, FLY, -26, 10, "I.7 F.5|I", "O.7 D.4|O U.3", rl="F.6 D.4|D B", ll="D F.2|D B.5", spin=yaw(-130)),
     P(0.15, FLY, -30, -14, "O.8 B.2|O U.2", "D.6 B.6 O.5|D", rl="O F.35 D.05|O F.3|O U.4", ll="D B.2|D B.6", spin=yaw(-275), hd=(0, 30)),
     P(0.24, FLY, -34, -16, "O.8 B.4|O U.2", "D.6 B.6 O.5|D", rl="O B.25|O B.2|O U.4", ll="D B.2|D B.6", spin=yaw(-335), hd=(0, 34)),
     P(0.44, FLY, 0, 6, spin=yaw(-360), **L_LOOSE), air=True)
clip("fi_a3",   # over the top of them, and the heel comes down like an axe
     P(0.0, FLY, 0, 20, "D.6 F.5|F U.3", "D.6 F.5|F U.3", spin=[("x", 0)], **L_TUCK),
     P(0.1, FLY, 0, 34, "D.5 F.7|D.4 I", "D.5 F.7|D.4 I", rl="F U.3|D.2 B", ll="F U.3|D.2 B", z=0.25, spin=[("x", 130)]),
     P(0.19, FLY, 0, 10, "O U.3|O U.5", "O U.3|O U.5", rl="F U.9|F.4 U|U", ll="D F.2|D B.6", z=0.3, spin=[("x", 262)]),
     P(0.28, FLY, 0, 18, "O B.4|O B.2", "O B.4|O B.2", rl="F D.25|F D.35|F D.2", ll="D B.4|D B.7", z=0.05, spin=[("x", 360)], hd=(-12, 0)),
     P(0.42, FLY, 0, 26, "O B.5|O B.3", "O B.5|O B.3", rl="F D.75|F.6 D|F D.5", ll="D B.5|D B.7", spin=[("x", 366)], hd=(-18, 0)),
     P(0.7, FLY, 0, 8, spin=[("x", 360)], **L_LOOSE), air=True)

# ================================================================ water: never stops turning
clip("wa_a1",   # the sleeve goes up across them
     P(0.0, FLY, -30, 12, "D B.5 I.3|D B.4|D", "F.6 I.4|I U.3", **L_LOOSE),
     P(0.12, FLY, 26, -10, "F U.3 O.2|F U.6|U F", "B.6 O.6|B D.3", rl="B D.6|B D.1", ll="D F.5|D B.4", hd=(-10, -16), z=0.05),
     P(0.22, FLY, 36, -18, "U O.4|U B.4|B", "B.6 O.7|B", rl="B D.5|B", ll="D F.5|D B.4", hd=(-16, -20), z=0.05),
     P(0.42, FLY, 10, 0, "O.8 U.4|U O.3", LOOSE, **L_LOOSE), air=True)
clip("wa_a2",   # a whole turn with both arms out, one after the other
     P(0.0, FLY, 24, 0, "O.8 U.5|U O.3", LOOSE, **L_LOOSE),
     P(0.08, FLY, 10, 4, "O U.2|O B.4|B", "I.7 F.6|I", rl="D B.4|D B.7", ll="D F.3|D B.7", spin=yaw(120)),
     P(0.15, FLY, 0, 6, "O F.5|O F.5|F", "O B.1|O B.3|B", rl="D B.4|D B.7", ll="D F.3|D B.7", spin=yaw(235)),
     P(0.24, FLY, 14, 6, "F I.4|I F.4|I", "O F.5|O F.4|F", rl="D B.4|D B.7", ll="D F.3|D B.7", spin=yaw(330)),
     P(0.44, FLY, 0, 4, LOOSE, LOOSE, spin=yaw(360), **L_LOOSE), air=True)
clip("wa_a3",   # gathers the whole wave overhead and lets it fall
     P(0.0, FLY, 0, 6, "D.8 O.4|D F.3", "D.8 O.4|D F.3", **L_LOOSE),
     P(0.14, FLY, 0, -34, "U B.4|U B.5|B", "U B.4|U B.5|B", rl="B D.7|B D.1|B", ll="B D.8|B U.1|B", hd=(-22, 0), z=0.2),
     P(0.2, FLY, 0, -36, "U B.4|U B.5|B", "U B.4|U B.5|B", rl="B D.7|B D.1|B", ll="B D.8|B U.1|B", hd=(-22, 0), z=0.22),
     P(0.28, FLY, 0, 34, "F D.4|F D.5|F D.5", "F D.4|F D.5|F D.5", rl="F D.5|D B.4", ll="F D.6|D B.5", hd=(-14, 0), z=0.05),
     P(0.42, FLY, 0, 46, "D F.5|D F.2|D", "D F.5|D F.2|D", rl="F D.4|D B.5", ll="F D.5|D B.6", hd=(-20, 0)),
     P(0.7, FLY, 0, 8, LOOSE, LOOSE, **L_LOOSE), air=True)

# ================================================================ earth: short, square, all shoulder
clip("ea_a1",   # an uppercut with the whole back in it
     P(0.0, FLY, -30, 24, "D.8 B.5|F.7 D.5|F", "F.7 D.4|F.4 U", rl="F.7 D.6|D B.6", ll="F.6 D.7|D B.6"),
     P(0.12, FLY, 26, -10, "F U.6|U F.25|U", "D.8 B.5 O.2|F D.4", rl="D B.3|D B.4", ll="F.7 D.6|D B.5", hd=(-12, -10), z=0.06),
     P(0.22, FLY, 32, -16, "F.5 U|U|U", "D.8 B.5 O.2|F D.4", rl="D B.3|D B.4", ll="F.6 D.7|D B.5", hd=(-16, -14), z=0.06),
     P(0.44, FLY, 0, 10, "F.6 D.7|F U.4", "F.6 D.7|F U.4", **L_TUCK), air=True)
clip("ea_a2",   # both forearms, side on, like shutting a gate
     P(0.0, FLY, 34, 8, "B.5 O.8|F.5 U.7|U", "F.7 I.4|I U.4", rl="F.5 D.8|D B.7", ll="F.6 D.7|D B.6"),
     P(0.07, FLY, 44, 8, "O.8 B.7 U.2|F.3 U|U", "O.4 F.7|I U.6", rl="F.5 D.8|D B.7", ll="F.6 D.7|D B.6"),
     P(0.15, FLY, -34, 14, "F I.1|I.4 U|U", "F I.2 D.2|I.3 U|U", rl="D F.4|D B.7", ll="D B.2|D B.7", hd=(0, 26)),
     P(0.25, FLY, -44, 16, "F.8 I.5|I.6 U|U", "F.7 I.3 D.4|I.4 U|U", rl="D F.4|D B.7", ll="D B.2|D B.7", hd=(0, 34)),
     P(0.46, FLY, 0, 10, "F.6 D.7|F U.4", "F.6 D.7|F U.4", **L_TUCK), air=True)
clip("ea_a3",   # hands locked over the head, folded in half
     P(0.0, FLY, 0, 10, "F.8 U.2|I U.4|U", "F.8 U.2|I U.4|U", **L_TUCK),
     P(0.13, FLY, 0, -30, "U B.2 I.1|B.8 U.4 I.2|B", "U B.2 I.1|B.8 U.4 I.2|B", rl="D B.7|B D.5", ll="D B.7|B D.5", hd=(-10, 0), z=0.22),
     P(0.21, FLY, 0, -34, "U B.3 I.1|B.8 U.3 I.2|B", "U B.3 I.1|B.8 U.3 I.2|B", rl="D B.7|B D.5", ll="D B.7|B D.5", hd=(-10, 0), z=0.24),
     P(0.28, FLY, 0, 44, "F D.4 I.2|F D.8 I.1|D F", "F D.4 I.2|F D.8 I.1|D F", rl="F U.05|D B.3", ll="F U.05|D B.3", hd=(-22, 0)),
     P(0.44, FLY, 0, 58, "D F.4 I.2|D I.1|D", "D F.4 I.2|D I.1|D", rl="F U.15|D B.3", ll="F U.15|D B.3", hd=(-30, 0)),
     P(0.72, FLY, 0, 12, "F.6 D.7|F U.4", "F.6 D.7|F U.4", **L_TUCK), air=True)

# ================================================================ air: all legs
clip("ai_a1",   # one leg straight up in front of them
     P(0.0, FLY, 0, 8, WIDE, WIDE, rl="D B.5|D B.8", ll="D F.3|D B.5"),
     P(0.12, FLY, 10, -26, "B.6 O.8|O B.3", "O U.3|O U.5", rl="F.35 U|F.2 U|U", ll="D B.2|D B.3", hd=(6, 0), z=0.08),
     P(0.22, FLY, 14, -32, "B.6 O.8|O B.3", "O U.3|O U.5", rl="U F.1|U B.1|U", ll="D B.2|D B.3", hd=(8, 0), z=0.08),
     P(0.42, FLY, 0, 0, WIDE, WIDE, **L_LOOSE), air=True)
clip("ai_a2",   # flat on the air, legs going round like a wheel
     P(0.0, FLY, 0, 0, WIDE, WIDE, **L_LOOSE),
     P(0.08, FLY, 0, 20, "D O.6|D", "D O.6|D", rl="O.9 D.3|O D.2|O", ll="B D.3|B|B", spin=[("x", 70), ("z", -60)]),
     P(0.16, FLY, 0, 20, "D O.6|D", "D O.6|D", rl="O D.05|O|O", ll="O D.2|O|O", spin=[("x", 85), ("z", -200)]),
     P(0.25, FLY, 0, 16, "D O.6|D", "D O.6|D", rl="O D.05|O|O", ll="O D.2|O|O", spin=[("x", 70), ("z", -310)]),
     P(0.46, FLY, 0, 0, WIDE, WIDE, spin=[("x", 0), ("z", -360)], **L_LOOSE), air=True)
clip("ai_a3",   # stands on them for an instant, and pushes off
     P(0.0, FLY, 0, 10, WIDE, WIDE, **L_TUCK),
     P(0.15, FLY, 0, 34, "B O.7 U.3|B U.4", "B O.7 U.3|B U.4", rl="F U.5|D.6 B.6|F", ll="F U.5|D.6 B.6|F", z=0.3, hd=(-20, 0)),
     P(0.21, FLY, 0, 36, "B O.7 U.4|B U.5", "B O.7 U.4|B U.5", rl="F U.5|D.6 B.6|F", ll="F U.5|D.6 B.6|F", z=0.32, hd=(-20, 0)),
     P(0.28, FLY, 0, -6, "U O.6|U O.3", "U O.6|U O.3", rl="D F.35|D F.2|F D.4", ll="D F.35|D F.2|F D.4", z=0.02, hd=(-16, 0)),
     P(0.42, FLY, 0, -14, "U O.8|U O.5", "U O.8|U O.5", rl="D F.3|D F.15|F D.6", ll="D F.3|D F.15|F D.6", z=0.1, hd=(-18, 0)),
     P(0.7, FLY, 0, 0, WIDE, WIDE, **L_LOOSE), air=True)

# ================================================================ lightning: straight lines
clip("li_a1",   # two fingers, right, left
     P(0.0, FLY, -20, 0, "D.6 B.6|F U.2|F", "F.8 I.2|F U.2|F", **L_LOOSE),
     P(0.07, FLY, 26, 6, "F U.05|F|F", "D.5 B.8|F D.2|F", rl="D B.4|D B.5", ll="D F.4|D B.4", hd=(0, -20)),
     P(0.14, FLY, -28, 6, "D.5 B.8|F D.2|F", "F U.15|F U.05|F", rl="D F.4|D B.4", ll="D B.4|D B.5", hd=(0, 22)),
     P(0.22, FLY, -30, 4, "D.5 B.8|F D.2|F", "F U.2|F U.1|F", rl="D F.4|D B.4", ll="D B.4|D B.5", hd=(0, 24)),
     P(0.4, FLY, 0, 0, **L_LOOSE), air=True)
clip("li_a2",   # drawn across like striking a match
     P(0.0, FLY, -34, 0, "I F.4 D.4|I|I", "O.6 D.6|D F.4", **L_LOOSE),
     P(0.07, FLY, -44, 0, "I.9 B.2 F.2|I B.3|I", "O.6 D.6|D F.4", rl="D B.4|D B.5", ll="F.6 D.7|D B.3"),
     P(0.15, FLY, 30, -8, "O F.5 U.2|O F.2 U.1|O", "B.6 D.6|D", rl="B D.6|B D.2", ll="D F.4|D B.2", hd=(-4, -22)),
     P(0.25, FLY, 40, -10, "O B.2 U.3|O B.3 U.2|O", "B.6 D.6|D", rl="B D.6|B D.2", ll="D F.4|D B.2", hd=(-4, -26)),
     P(0.42, FLY, 0, 0, **L_LOOSE), air=True)
clip("li_a3",   # the arm straight up, then straight down: he is the rod
     P(0.0, FLY, 0, 0, "D F.3|F U.4", "D.7 O.4|D", **L_LOOSE),
     P(0.12, FLY, -10, -14, "U|U|U", "D O.3|D|D", rl="D|D B.1|D", ll="F.7 D.5|D B.8", hd=(-24, 0), z=0.15),
     P(0.21, FLY, -10, -16, "U|U|U", "D O.3|D|D", rl="D|D B.1|D", ll="F.7 D.5|D B.8", hd=(-24, 0), z=0.16),
     P(0.28, FLY, 22, 26, "F.5 D.9|F.3 D|D", "U B.5 O.3|U B.4|U", rl="D B.3|D B.3", ll="F U.05|D B.5", hd=(-22, -16)),
     P(0.44, FLY, 26, 30, "F.4 D|F.2 D|D", "U B.5 O.3|U B.4|U", rl="D B.3|D B.3", ll="F U.1|D B.5", hd=(-24, -18)),
     P(0.7, FLY, 0, 0, **L_LOOSE), air=True)

# ================================================================ shadow: claws, then a throw
clip("sh_a1",
     P(0.0, FLY, 24, 30, "D B.4|D F.3|D", CLAW, rl="F.7 D.5|D B.8", ll="F.5 D.7|D B.9"),
     P(0.12, FLY, -22, 0, "B.6 O.6|D.6 B.4", "F U.6|U F.5|U F", rl="D B.5|D B.8", ll="F.6 D.7|D B.6", hd=(-14, 16), z=0.05),
     P(0.21, FLY, -32, -8, "B.6 O.6|D.6 B.4", "U F.4 I.3|U B.2|B", rl="D B.5|D B.8", ll="F.6 D.7|D B.6", hd=(-14, 24), z=0.05),
     P(0.42, FLY, 0, 20, CLAW, CLAW, **L_TUCK), air=True)
clip("sh_a2",   # a corkscrew with ten blades on it
     P(0.0, FLY, -20, 26, "I.7 F.6|I", "I.7 F.6|I", **L_TUCK),
     P(0.08, FLY, -10, 30, "O.8 F.5|O F.6|F", "I.7 F.6|I", rl="B D.4|B D.2", ll="B D.6|B D.1", spin=yaw(120), tilt=16),
     P(0.16, FLY, 10, 30, "F O.3|F I.5|I", "O.8 F.6|O F.3|F", rl="B D.4|B D.2", ll="B D.6|B D.1", spin=yaw(280), tilt=16),
     P(0.26, FLY, 20, 30, "I.8 F.5 D.4|I D.4", "F O.2 D.3|F I.6|I", rl="B D.4|B D.2", ll="B D.6|B D.1", spin=yaw(350)),
     P(0.46, FLY, 0, 20, CLAW, CLAW, spin=yaw(360), **L_TUCK), air=True)
clip("sh_a3",   # takes hold with both hands, goes over, and lets go at the bottom
     P(0.0, FLY, 0, 26, "F U.2|F I.3|F D", "F U.2|F I.3|F D", **L_TUCK),
     P(0.1, FLY, 0, 10, "F U.3|F.6 U.6|F D", "F U.3|F.6 U.6|F D", rl="F.6 D.6|D B.8", ll="F.6 D.6|D B.8", z=0.12, spin=[("x", -60)]),
     P(0.2, FLY, 0, -20, "U F.3|U F.2|F", "U F.3|U F.2|F", rl="F.8 D.3|D B", ll="F.8 D.3|D B", z=0.25, spin=[("x", -210)]),
     P(0.28, FLY, 0, 36, "F D.7|F.3 D|D", "F D.7|F.3 D|D", rl="D B.6|B D.4", ll="D B.4|B D.5", hd=(-26, 0), spin=[("x", -350)]),
     P(0.44, FLY, 0, 46, "D F.4 O.3|D O.3|D", "D F.4 O.3|D O.3|D", rl="D B.6|B D.4", ll="D B.4|B D.5", hd=(-30, 0), spin=[("x", -360)]),
     P(0.72, FLY, 0, 20, CLAW, CLAW, spin=[("x", -360)], **L_TUCK), air=True)

# ================================================================ steel: the same sword, no floor
clip("st_a1",   # up through them
     G(0.0, FLY, 24, 18, "D.7 I.6", "D I.5 B.3", "I D.5 B.4", **L_LOOSE),
     G(0.13, FLY, -12, -2, "F U.1", "F U.4", "F U.5", rl="B D.6|B D.2", ll="D F.4|D B.4", hd=(-8, 10), z=0.05),
     G(0.24, FLY, -30, -14, "O.6 U.7 F.2", "O.3 U", "U B.5 O.3", rl="B D.6|B D.2", ll="D F.4|D B.4", hd=(-10, 24), z=0.05),
     G(0.44, FLY, -10, 4, "O.5 F.5 U.1", "F.3 U.9", "U O.3", **L_LOOSE), air=True)
clip("st_a2",   # round once with the blade flat
     G(0.0, FLY, -20, 4, "O.7 F.3", "O U.4", "O B.5", **L_LOOSE),
     G(0.08, FLY, -10, 8, "O.8 F.4", "O F.2", "O B.1", spin=yaw(70), **L_TUCK),
     G(0.16, FLY, 10, 8, "F O.3", "F O.2", "F O.1", spin=yaw(215), **L_TUCK),
     G(0.27, FLY, 28, 10, "F.7 I.7", "I F.4", "I B.1", spin=yaw(330), **L_TUCK),
     G(0.5, FLY, 0, 6, *HOLD, spin=yaw(360), **L_LOOSE), air=True)
clip("st_a3",   # over with it, and all of it straight down
     G(0.0, FLY, 0, 6, *HOLD, **L_TUCK),
     G(0.12, FLY, 0, 10, "U F.4", "U B.1", "B U.4", z=0.22, spin=[("x", 120)], **L_TUCK),
     G(0.22, FLY, 0, -20, "U B.2", "U B.6", "B U.2", z=0.3, spin=[("x", 300)], **L_TUCK),
     G(0.3, FLY, 0, 32, "F D.4", "F D.6", "F D.3", rl="F D.3|D B.5", ll="D B.4|D B.7", hd=(-20, 0), spin=[("x", 360)]),
     G(0.46, FLY, 0, 46, "D.9 F.5", "D F.5", "D F.8", rl="F D.2|D B.5", ll="D B.4|D B.7", hd=(-26, 0), spin=[("x", 360)]),
     G(0.76, FLY, 0, 6, *HOLD, spin=[("x", 360)], **L_LOOSE), air=True)

# ================================================================ the answers
clip("an_fire",   # under the blow, through them shoulder first, and stands with his back to it
     P(0.0, (0.34, 0.6, -0.06, -30, 0), -28, 34, FIST_HIP, "F.5 D.6|F U.5", hd=(-12, 30)),
     P(0.09, (0.36, 0.86, 0.16, -10, 30), -20, 40, FIST_HIP, "F.5 D.6|F U.4", hd=(-20, 18)),
     P(0.17, (0.26, 0.96, 0.26, 34, 40), 36, 26, "F U.05|F U.05|F", FIST_HIP, hd=(-12, -30)),
     P(0.34, (0.28, 0.9, 0.2, 40, 36), 44, 18, "F.9 O.4|O F.5|O", "D.6 B.7 O.4|D F.3", hd=(-6, -34)),
     P(0.48, (0.08, 0.34, 0, 10, 0), 6, -4, "D O.45|D O.2|D", "D O.45|D O.2|D", hd=(4, 24)),
     P(0.72, (0.08, 0.34, 0, 10, 0), 6, -4, "D O.45|D O.2|D", "D O.45|D O.2|D", hd=(4, 24)), ready(0.95))
clip("an_water",   # one hand turns the blow over, the other lifts the floor
     P(0.0, (0.26, 0.6, -0.1, -34, 0), -30, -4, "O.7 D.5|O F.4", "F.6 I.6|I U.3", hd=(0, 34)),
     P(0.12, (0.4, 0.7, 0.0, -6, 0), -10, 30, "D F.3 O.2|F D.3|F U", "D F.4 O.2|F D.3|F U", hd=(-16, 8)),
     P(0.27, (0.02, 0.6, 0.12, 14, 28), 12, -14, "F.6 U|U F.2|U B.4", "F.7 U.8|U F.3|U B.4", hd=(-14, -8)),
     P(0.46, (0.02, 0.6, 0.1, 16, 28), 14, -20, "U F.3 O.3|U|B U", "U F.4 O.3|U|B U", hd=(-18, -8)), ready(0.8))
clip("an_earth",   # a heel, and then both fists haul it up
     P(0.0, (0.14, 0.5, -0.1, 0, 0), 0, -10, "F.5 D.6|F U.5", "F.5 D.6|F U.5", rl="F U.3|D F.1|F", hd=(6, 0)),
     P(0.1, (0.4, 0.8, 0.02, 0, 0), 0, 38, "D F.4|D F.3|D", "D F.4|D F.3|D", hd=(-20, 0)),
     P(0.2, (0.42, 0.8, 0.02, 0, 0), 0, 42, "D F.4|D F.3|D", "D F.4|D F.3|D", hd=(-20, 0)),
     P(0.3, (0.12, 0.76, 0.06, 0, 0), 0, -12, "F.7 U.6 O.2|U F.3|U", "F.7 U.6 O.2|U F.3|U", hd=(-10, 0)),
     P(0.55, (0.12, 0.76, 0.06, 0, 0), 0, -16, "F.5 U.8 O.2|U F.1|U", "F.5 U.8 O.2|U F.1|U", hd=(-12, 0)), ready(0.9))
clip("an_air",   # round behind the blow, and takes them up with the turn
     P(0.0, (0.12, 0.4, 0, 0, 0), -20, 6, "I.7 F.6|I", "O.8 D.4|O", spin=yaw(0)),
     P(0.1, (0.22, 0.3, 0, 0, 10), -24, 14, "I.7 F.4 D.4|I D.3", "O D.3|O B.3", spin=yaw(-130)),
     P(0.2, (0.24, 0.3, 0, 0, 10), -10, 18, "D F.4|D F.6|F", "O B.3|O", spin=yaw(-270)),
     P(0.29, (0.0, 0.6, 0.08, 0, 24), 16, -14, "U F.4|U|U", "B.6 O.8|B O.4", spin=yaw(-360), hd=(-16, -10)),
     P(0.5, (0.0, 0.6, 0.08, 0, 24), 20, -20, "U B.1|U B.2|U", "B.6 O.8|B O.4", spin=yaw(-360), hd=(-20, -12)),
     P(0.85, (0.05, 0.32, 0, 0, 0), spin=yaw(-360)), air=True)
clip("an_lightning",   # one, two, three, and the click of the fingers
     P(0.0, (0.14, 0.7, 0.1, 0, 26), 10, 24, "F|F|F", "B O.2|B|B", hd=(-16, -8)),
     P(0.1, (0.14, 0.76, 0.12, 30, 30), 30, 16, "F U.05|F|F", "B O.3|B|B", hd=(-10, -26)),
     P(0.2, (0.14, 0.76, 0.12, -30, 30), -30, 16, "B O.3|B|B", "F U.05|F|F", hd=(-10, 28)),
     P(0.3, (0.14, 0.76, 0.12, 30, 30), 30, 14, "F U.05|F|F", "B O.3|B|B", hd=(-10, -26)),
     P(0.42, (0.04, 0.36, 0, 24, 0), 14, -4, "F.9 U.5|U F.2|U", "D O.2|D", hd=(0, -24)),
     P(0.62, (0.04, 0.36, 0, 24, 0), 14, -5, "F.9 U.55|U F.1|U", "D O.2|D", hd=(0, -24)), ready(0.85))
clip("an_shadow",   # out of their shadow, both claws crossing down the back
     P(0.0, (0.44, 0.6, 0, 0, 0), 0, 56, "D B.3|D B.2", "D B.3|D B.2", hd=(-34, 0)),
     P(0.14, (0.0, 0.5, 0.0, 0, 26), 0, -22, "U O.6|U B.3 I.2|B", "U O.6|U B.3 I.2|B", hd=(-10, 0)),
     P(0.21, (0.0, 0.5, 0.0, 0, 28), 0, -26, "U O.6|U B.3 I.2|B", "U O.6|U B.3 I.2|B", hd=(-10, 0)),
     P(0.3, (0.3, 0.8, 0.16, 0, 26), 0, 40, "F.6 D.7 I.6|D I.8|D", "F.6 D.7 I.6|D I.8|D", hd=(-26, 0)),
     P(0.5, (0.32, 0.8, 0.16, 0, 26), 0, 46, "D I.6 B.2|D I.5 B.4", "D I.6 B.2|D I.5 B.4", hd=(-30, 0)),
     P(0.9, (0.14, 0.44, 0, 0, 0), 0, 20, CLAW, CLAW, hd=(-12, 0)))
clip("an_steel",   # the blade low behind; one step; it is already on the other side
     G(0.0, (0.3, 0.6, -0.1, -44, 0), -34, 16, "O.5 D.7 B.4", "B.6 D.4 O.4", "B D.1", hd=(-6, 60)),
     G(0.13, (0.34, 0.7, -0.08, -50, 0), -40, 20, "O.5 D.7 B.5", "B.7 D.4 O.4", "B", hd=(-8, 66)),
     G(0.2, (0.26, 1.0, 0.24, 30, 40), 26, 24, "F.8 I.5", "I F.6", "I F.3", hd=(-10, -26)),
     G(0.32, (0.26, 1.0, 0.24, 44, 40), 46, 22, "I.8 F.5 U.1", "I B.3 U.2", "I B.7", hd=(-10, -40)),
     G(0.62, (0.24, 0.98, 0.22, 44, 38), 46, 22, "I.8 F.5 U.1", "I B.3 U.2", "I B.7", hd=(-10, -40)), G(1.0, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD))

# ================================================================ ultimates from the air
KICK = dict(rl="F D.12|F D.1|F U.3", ll="F.6 D.4|B.5 D.7")
clip("ua_fire",   # the comet: leg drawn up to the chest, then all of him behind one heel
     P(0.0, FLY, 0, 10, "D.6 O.4|F U.3", "D.6 O.4|F U.3", **L_TUCK),
     P(0.22, FLY, -26, 16, "B O.6 U.2|B U.3", "F.7 U.4|F.3 U", rl="F U.15|D.8 B.6|F D.3", ll="D B.5|D B.7", z=0.2, spin=yaw(-20), hd=(-4, 14)),
     P(0.46, FLY, -30, 20, "B O.6 U.3|B U.4", "F.7 U.4|F.3 U", rl="F U.22|D.7 B.7|F D.3", ll="D B.6|D B.7", z=0.26, spin=yaw(-24), hd=(-4, 16)),
     P(0.54, FLY, 26, -34, "B O.4 U.3|B U.3", "B O.5|B U.3", spin=yaw(20), hd=(22, -10), **KICK),
     P(0.62, FLY, 28, -36, "B O.4 U.3|B U.3", "B O.5|B U.3", spin=yaw(22), hd=(22, -10), **KICK),
     P(0.72, (0.42, 0.9, 0.0, 0, 0), 0, 46, "D F.3|D", "B.6 U.5|B", hd=(-24, 0)), P(1.05, (0.42, 0.9, 0.0, 0, 0), 0, 46, "D F.3|D", "B.6 U.5|B", hd=(-24, 0)), ready(1.4), air=True)
clip("ua_water",   # lifts nothing into the sky, and asks for it back
     P(0.0, FLY, 0, 6, LOOSE, LOOSE, **L_LOOSE),
     P(0.35, FLY, 0, -18, "O.6 U.9|U F.1|U", "O.6 U.9|U F.1|U", rl="D B.2|D B.3", ll="D F.3|D B.5", z=0.15, hd=(-26, 0)),
     P(0.68, FLY, 0, -22, "U O.3|U|U", "U O.3|U|U", rl="D B.2|D B.3", ll="D F.3|D B.5", z=0.22, hd=(-30, 0)),
     P(0.82, FLY, 0, 28, "F.6 D.9|D F.3|F", "F.6 D.9|D F.3|F", rl="D B.5|D B.7", ll="F.6 D.6|D B.7", hd=(4, 0)),
     P(1.9, FLY, 0, 32, "F.5 D|D F.2|F", "F.5 D|D F.2|F", rl="D B.5|D B.7", ll="F.6 D.6|D B.7", hd=(8, 0)),
     P(2.25, FLY, 0, 6, LOOSE, LOOSE, **L_LOOSE), air=True)
clip("ua_earth",   # calls it with both hands, takes the weight, and puts it down
     P(0.0, FLY, 0, 14, "F.6 D.7|F U.4", "F.6 D.7|F U.4", **L_TUCK),
     P(0.3, FLY, 0, -14, "U O.5|U I.2|U B", "U O.5|U I.2|U B", rl="D F.3|D B.7", ll="D F.3|D B.7", hd=(-24, 0), z=0.1),
     P(0.72, FLY, 0, -26, "U B.2 O.4|U B.3|B", "U B.2 O.4|U B.3|B", rl="D B.4|B D.6", ll="D B.4|B D.6", hd=(-14, 0), z=0.2),
     P(0.86, FLY, 0, 46, "F D.5|F D.6|F U.3", "F D.5|F D.6|F U.3", rl="F D.1|D B.4", ll="F D.1|D B.4", hd=(-6, 0)),
     P(1.3, FLY, 0, 50, "F D.7|F D.8|F U.3", "F D.7|F D.8|F U.3", rl="F D.1|D B.4", ll="F D.1|D B.4", hd=(0, 0)),
     P(1.7, FLY, 0, 12, "F.6 D.7|F U.4", "F.6 D.7|F U.4", **L_TUCK), air=True)
clip("ua_air",   # a spinning top; then both hands open downward
     P(0.0, FLY, 0, 0, WIDE, WIDE, **L_LOOSE),
     P(0.2, FLY, 0, -4, "I.8 F.4 U.5|I U", "I.8 F.4 U.5|I U", rl="D|D B.1|D", ll="D I.1|D B.2|D", spin=yaw(-200)),
     *[P(0.2 + 0.16 * i, FLY, 0, -4, "O U.25|O U.2", "O U.25|O U.2", rl="D|D B.1|D", ll="D F.3|D B.8|D", spin=yaw(-200 - 230 * i), z=0.03 * i) for i in range(1, 7)],
     P(1.32, FLY, 0, -20, "U O.5|U", "U O.5|U", rl="D B.4|D B.6", ll="D B.4|D B.6", spin=yaw(-1800), hd=(-20, 0), z=0.25),
     P(1.44, FLY, 0, 36, "D F.6 O.4|D F.3|F", "D F.6 O.4|D F.3|F", rl="B D.5|B D.2", ll="F.5 D.6|D B.8", spin=yaw(-1800), hd=(6, 0)),
     P(1.75, FLY, 0, 34, "D F.6 O.4|D F.3|F", "D F.6 O.4|D F.3|F", rl="B D.5|B D.2", ll="F.5 D.6|D B.8", spin=yaw(-1800), hd=(6, 0)),
     P(2.1, FLY, 0, 0, WIDE, WIDE, spin=yaw(-1800), **L_LOOSE), air=True)
clip("ua_lightning",   # folded round it, then he cannot hold it any longer
     P(0.0, FLY, 0, 20, "I.7 F.5|I U.3", "I.7 F.5|I U.3", **L_TUCK),
     P(0.4, FLY, 0, 44, "I.8 F.4 D.3|I|I", "I.8 F.4 D.3|I|I", rl="F U.6|D B.7", ll="F U.6|D B.7", hd=(30, 0), z=0.12),
     P(0.62, FLY, 0, 48, "I.8 F.4 D.3|I|I", "I.8 F.4 D.3|I|I", rl="F U.6|D B.7", ll="F U.6|D B.7", hd=(34, 0), z=0.16),
     P(0.7, FLY, 0, -34, "O U.5|O U.6|O", "O U.5|O U.6|O", rl="D B.4 O.3|D B.5|D", ll="D B.2 O.4|D B.6|D", hd=(-34, 0), z=0.16),
     P(1.8, FLY, 0, -38, "O U.6|O U.7|O", "O U.6|O U.7|O", rl="D B.4 O.3|D B.5|D", ll="D B.2 O.4|D B.6|D", hd=(-38, 0), z=0.16),
     P(2.15, FLY, 0, 4, **L_LOOSE), air=True)
clip("ua_shadow",   # hangs as if from strings, and closes both hands
     P(0.0, FLY, 0, 20, CLAW, CLAW, **L_TUCK),
     P(0.35, FLY, 0, -16, "O U.2|O D.5|D", "O U.2|O D.5|D", rl="D|D B.2|D", ll="D F.1|D B.4|D", hd=(26, 0), z=0.1),
     P(0.6, FLY, 0, -18, "O U.3|O D.4|D", "O U.3|O D.4|D", rl="D|D B.2|D", ll="D F.1|D B.4|D", hd=(28, 0), z=0.14),
     P(1.5, FLY, 0, -10, "O F.5 U.1|F O.3 D.3|D F", "O F.5 U.1|F O.3 D.3|D F", rl="D|D B.2|D", ll="D F.1|D B.4|D", hd=(20, 0), z=0.14),
     P(1.66, FLY, 0, 30, "F I.4 D.4|I F.4 D.3|I", "F I.4 D.4|I F.4 D.3|I", rl="D B.4|D B.8", ll="F.4 D.7|D B.8", hd=(-6, 0)),
     P(1.95, FLY, 0, 30, "F I.4 D.4|I F.4 D.3|I", "F I.4 D.4|I F.4 D.3|I", rl="D B.4|D B.8", ll="F.4 D.7|D B.8", hd=(-6, 0)),
     P(2.3, FLY, 0, 18, CLAW, CLAW, **L_TUCK), air=True)
clip("ua_steel",   # the blade over his head until it is as long as the sky, then down with it
     G(0.0, FLY, 0, 6, *HOLD, **L_LOOSE),
     G(0.35, FLY, 0, -22, "U B.1", "U B.2", "U B.1", rl="D B.4|D B.6", ll="F.5 D.7|D B.7", hd=(-18, 0), z=0.15),
     G(0.66, FLY, 0, -30, "U B.3", "U B.6", "B U.7", rl="D B.6|B D.4", ll="D B.4|B D.5", hd=(-16, 0), z=0.22),
     G(0.76, FLY, 0, 34, "F D.3", "F D.2", "F D.05", rl="F D.4|D B.5", ll="D B.5|D B.6", hd=(-18, 0)),
     G(0.84, FLY, 0, 40, "F D.45", "F D.35", "F D.1", rl="F D.4|D B.5", ll="D B.5|D B.6", hd=(-20, 0)),
     G(0.94, (0.4, 0.9, 0.16, 0, 24), 0, 44, "F.7 D.8", "F D.8", "F D.25", hd=(-24, 0)),
     G(1.36, (0.4, 0.9, 0.16, 0, 24), 0, 46, "F.7 D.8", "F D.8", "F D.25", hd=(-24, 0)), G(1.75, (0.1, 0.46, 0, 0, 0), 0, 6, *HOLD), air=True)

# ================================================================ the volleys
clip("vl_1",   # straight off the instep
     ready(0.0), P(0.05, (0.08, 0.4, -0.04, -26, 0), -20, -6, "O.8 B.3|O U.3", "F.7 O.4|F U.4", rl="B D.6|B D.1", hd=(0, 14)),
     P(0.12, (0.02, 0.3, 0.02, 26, 0), 16, -18, "B.7 O.6|B D.2", "O F.3 U.2|O U.4", rl="F U.25|F U.3|F U.2", hd=(4, -14)),
     P(0.24, (0.02, 0.3, 0.02, 30, 0), 20, -22, "B.7 O.6|B D.2", "O F.3 U.2|O U.4", rl="F U.6|F.6 U|U", hd=(6, -16)), ready(0.5))
clip("vl_2",   # over his own head
     P(0.0, (0.2, 0.44, 0, 0, 0), 0, 16, LOOSE, LOOSE),
     P(0.06, FLY, 0, -20, "O B.5|O B.3", "O B.5|O B.3", rl="D B.3|D B.6", ll="F U.4|D.5 F.3", z=0.3, spin=[("x", -70)]),
     P(0.12, FLY, 0, -10, "O D.5|O D.3", "O D.5|O D.3", rl="U F.3|U F.4|F", ll="F D.3|D B.3", z=0.45, spin=[("x", -120)]),
     P(0.26, FLY, 0, 20, "O D.4|O D.3", "O D.4|O D.3", rl="F U.2|D F.3", ll="F U.2|D F.3", z=0.35, spin=[("x", -270)]),
     P(0.4, (0.3, 0.6, 0, 0, 0), 0, 30, LOOSE, LOOSE, spin=[("x", -360)]), P(0.65, (0.05, 0.32, 0, 0, 0), spin=[("x", -360)]), air=True)

MOVES.update(KIT)
UNPLANTED |= AIRBORNE
PIVOT |= set(KIT) - AIRBORNE
