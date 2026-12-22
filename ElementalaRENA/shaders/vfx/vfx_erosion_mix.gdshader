shader_type spatial;
// Mixed (darkening) erosion effect: soot, ink, smoke underlays. See vfx_erosion_body.gdshaderinc.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/vfx/vfx_erosion_body.gdshaderinc"
