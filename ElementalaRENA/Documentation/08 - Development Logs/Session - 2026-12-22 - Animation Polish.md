# Session - 2026-12-22 - Animation Polish

**Owner request:** the runs feel weird and walking backwards looks odd for everyone but Fire; fix idles (Air's feet float), refine attack animations with video references, and fix the rest of the suggestion list except sound and music. Another session works on effects. Decision D74.

**Found**
- `tools/anim_audit` read the pose before the model's own modifiers, so it never saw the drawn feet or Steel's gripping arm. It now reads during `skeleton_updated`; that exposed Steel's left arm going through his chest.
- Mixamo idles slide their feet (Air 12 cm, Earth 21 cm) and hover 1-5 cm.
- Overheating from inside a fire move ended the move halfway through its own frame: script errors in Inferno Vortex, Dragon's Breath and Blazing Orb.
- A Steel blade in the air when its thrower left the match raised an error every frame and never landed.
- Online enemies still wore the old Fire and Lightning models (`online_duel.gd` built the file name itself). It now reads the AI fighter's list.
- The AI only cast when it could not attack, so fighters with long-range autos (Air) hardly used abilities.

**Done**
- `bend/back_run`, simpler `RunStyle`, planted idles, new `earth_fist`, `bolt_jab`, `palm_strike`, `whip_*`, `overhead_slam`, `bolt_throw`, `sword_hurl` clips.
- `cast_start_seconds` / speeds of about 30 abilities, so the visible strike meets the hit.
- `HeroFace`; Steel's stop and turn with the sword; the AI holds up Air's Wind Barrier against shots.

**Tried and undone:** higher ability chances for Air's and Water's AI (no gain); casting before every combo (Air then won 14 of 18).

**Measured:** see [[Testing Strategy]]. Standing feet: hover 0, slide under 6 mm (Earth 3.5 cm). Nothing under the floor, no arm inside a body for any fighter.

**Afterwards:** Steel's seven painted ability icons, approved by the owner from a preview; `steel_test` checks each one loads. `tools/hud_capture` takes `--element=`.

**Not checked:** hand play; balance between AIs.
