# Lightning v2: storm runner

Approved by the owner 2026-12-22 ("Go with storm runner"). Second fighter to get the v2 treatment, after Fire (D68, D70).

**Why:** next to the new Fire he looks plain: blocky torso, flat face, stiff boots, a flat vest, and cloth and hair that don't move.

**Goals**
- Body: Fire v2's proportions, slightly leaner.
- Jacket: fitted, sleeveless, high gold collar, navy; its gold-edged diagonal closing forms the lightning bolt.
- Short split skirt with violet lining; legs stay clear. Two long, thin streamers trail from the collar.
- Steel shoulder with gold fins and the banded gauntlet stay, cleaner. Slim runner's boots with glowing bands.
- Hair: white, spiky, electric tips, swept back as if by speed, tips move. Several styles for the owner to pick from.
- Face: sculpted like Fire's; sharp, calm, slight smirk. A few options for the owner to pick from.
- Skirt, streamers and hair tips use `ClothPhysics`.

**Non-goals:** colours, alternate colour sets, moves, balance, netcode, new animations, other fighters.

**Constraints**
- The current Lightning stays the game's model until the owner approves before/after pictures and a motion clip. New files only.
- Same 65 body bones; only `cloth_*` bones are added. Material names stay, so alternate colours keep working.
- Then: swap in the model, the AI rival and the splash art.

**Approaches**
1. *Storm runner* (picked): least cloth, light and fragile outline, streamers sell the dashes.
2. Duelist: cropped jacket and half-cape. Hides an arm, likelier to clip in punches.
3. Long coat: closest to Fire's build, but the two would look alike.

**Left to the builder:** exact shapes, triangle count (Fire is 21.2k), number of cloth chains (Fire has 17), physics tuning.
