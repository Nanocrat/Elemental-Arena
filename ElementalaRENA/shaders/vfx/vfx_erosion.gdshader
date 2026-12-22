shader_type spatial;
// Additive erosion effect (flames, energy, glows). See vfx_erosion_body.gdshaderinc.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/vfx/vfx_erosion_body.gdshaderinc"
