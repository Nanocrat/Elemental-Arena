shader_type spatial;
// Painted flipbook cards (flame licks, ink splats, the hit shard star) on billboards or particles.
// Sheet channels: R = ramp value, G = dissolve order, A = coverage. The frame comes from the
// particle's age (INSTANCE_CUSTOM.y) or the instance `age`, so one-shot cards play once over their
// life; `held_frames` snaps to whole frames (crisp 2D accents), otherwise frames cross-fade.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/vfx/vfx_flipbook_body.gdshaderinc"
