# VFX 2D rework: design and plan

_2026-12-22. Approved by the owner in chat ("go ahead, make sure its not cartoony and make sure it matches the references"). Replaces the look in 2026-12-22-vfx-revamp-design.md (its hitbox rules in §5 still hold)._

## Intent
Every effect should look like high-end 2D anime effects animation, matching `references/vfx/` and the three reference videos (Pew fire, Pew wind, LX combat pack). Not cartoony: no fat outlines, blobs or flat clip-art flames. Sharp tapered shapes, torn edges, rich value range (white-hot, saturated mid, dark edge), soft glow, dark backing, thin streaks, lingering wisps.
Shadow is liquid ink: glossy black, thin violet edge, brush strokes, splats, drips, tendrils, pools.
Keep the current white shard hit burst; each element gets its own version.

## Constraints
- Damage, range, timing unchanged; BODY layers still equal the hitbox.
- Original art made by our scripts. Owner sees Fire + Shadow in-game before the other five.
- No commits until the owner says so.

## Approaches
- **A (picked): simulated/painted field flipbooks + one premultiplied-alpha paint shader.** Sheets store smooth fields (shape, heat, dissolve, halo); the shader cuts crisp edges, so 256 px frames stay sharp and morph between frames. One draw gives dark backing, body and glow, so it reads on bright arenas.
- B: hand-placed vector shapes per frame (old PhotoCraft sheets): the look the owner called cartoony.
- C: keep 3D shells and restyle: washes out, not 2D.

## Runtime
- `VfxPlayer` pooled per recipe; no material/process duplication per play; everything warmed before the match.
- Budgets: at most 4 draws for a light hit, 8 for an ability, 12 for an ultimate; far fewer particles than before. Measure a 3v3 before and after.

## Order
1. Bake tool + shader + pooled player.
2. Fire (all existing recipe ids) and Shadow (new recipes, wired into its executors).
3. Affected suites, in-game captures, owner gate.
4. Water, Air, Earth, Lightning, Steel, movement FX, statuses; coverage checklist; perf; full suites; exe; vault.

## Owner additions (2026-12-22, mid-build)
- "make sure the art and effects match the hitboxes": every recipe with a gameplay shape gets a test comparing its drawn size to the ability's radius/range/angle.
- "follow the game's artstyle": palettes sit with ToonStyle's cool shadows and warm lights; no photoreal smoke, no fat outlines.
- "change ultimate abilities to make them feel like they're ultimate": presentation only (my reading): build-up, signature moment, aftermath, screen treatment and camera. Damage, radius, timing unchanged.
