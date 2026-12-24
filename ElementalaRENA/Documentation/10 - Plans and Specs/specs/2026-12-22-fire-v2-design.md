# Fire v2: refined model with moving cloth

Approved by the owner 2026-12-22 ("Run with Fire plan"). Fire first; the others follow one at a time after he is approved.

**Why:** the fighters are plainer than [[Character Art Direction]] asks for, and hanging cloth and hair are fixed to body bones, so nothing lags, swings or settles.

**Goals**
- Sharper face and hands, clearer muscle planes, better boots, bigger layered scarf, longer split coat tails with modelled folds.
- Scarf tails, coat tails, sash and hair move with physics: trail in a run, whip on dashes, lift in a fall, settle. They collide with body and legs.
- Colours, spiky hair and the single left pauldron stay. Material names stay, so alternate colours keep working.

**Non-goals:** other fighters, a cape for Fire, gameplay or netcode changes, new animations.

**Constraints:** the current Fire stays the game's model until the owner approves v2 from before/after pictures and a motion clip. Same 65 body bones; only extra cloth bones are added.

**Approaches**
1. *Bone chains + Godot's SpringBoneSimulator3D* (picked): cheap for eight fighters, works with skinned meshes and the runtime retargeting, built in to 4.4.
2. SoftBody3D: truer cloth, but heavy, unstable at dash speeds and does not mix with skinning.
3. Baked animation: no cost, but wrong for anything not baked (dashes, knockback).

## Owner feedback, 2026-12-22 (during the build)
Said: the fighters "look lifeless", some clothing clips through, the torso looks too cartoonish, characters "don't have proper clothes", and they want the layout of the attached picture (a mannequin turnaround: small head, distinct ribcage / waist / pelvis, long tapered legs, large clean forms).

My reading, to be confirmed by the previews:
- The picture is for proportions and form layout, not the ball joints or bare look.
- Torso: broad planes, natural ribcage-to-waist-to-pelvis flow; drop the fussy ab and pec facets.
- Fire's cropped top becomes a full layered jacket: lapels, closed waist, belt.
- Clipping is measured across real clips, before against after.
