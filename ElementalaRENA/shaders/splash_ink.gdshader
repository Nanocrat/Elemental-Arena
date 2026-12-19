shader_type canvas_item;
// Element select splash (SplashArt): draws a cutout with a toon ink outline, or, with
// `silhouette` on, as a flat colour shape (the offset accent shadow behind the fighter).
// The texture needs a transparent border at least `width` texels wide.

uniform vec4 ink : source_color = vec4(0.07, 0.05, 0.09, 1.0);
uniform float width = 6.0;
uniform bool silhouette = false;
uniform vec4 fill : source_color = vec4(1.0);

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float edge = 0.0;
	for (int i = 0; i < 16; i++) {
		float angle = float(i) * 0.3926991;
		vec2 offset = vec2(cos(angle), sin(angle)) * width * TEXTURE_PIXEL_SIZE;
		edge = max(edge, texture(TEXTURE, UV + offset).a);
	}
	if (silhouette) {
		COLOR = vec4(fill.rgb, fill.a * max(edge, base.a));
	} else {
		vec3 rgb = mix(ink.rgb, base.rgb, base.a);
		COLOR = vec4(rgb, max(base.a, edge * ink.a));
	}
}
