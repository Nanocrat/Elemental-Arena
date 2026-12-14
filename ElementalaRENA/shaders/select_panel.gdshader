shader_type canvas_item;
// Element select panel (ElementSelectScreen.ElementTile): draws one slanted panel of the
// owner's artwork with a slow zoom/pan inside the fixed slant (the alpha mask is read at the
// untransformed UV, so the edges never move), a brightness for dim/lit states and a diagonal
// shine that sweeps across on a pick. Modulate (the intro fade) is kept via the vertex colour.

uniform float brightness = 1.0;
// Zoom > 1 pushes into the art around its centre; pan is in UV units.
uniform float zoom = 1.0;
uniform vec2 pan = vec2(0.0);
// Shine position across the panel, -0.3 (before) .. 1.3 (past); strength 0 = off.
uniform float shine = -1.0;
uniform float shine_strength = 0.0;
uniform vec4 shine_color : source_color = vec4(1.0);

varying vec4 modulate_color;

void vertex() {
	modulate_color = COLOR;
}

void fragment() {
	float mask = texture(TEXTURE, UV).a;
	vec2 moved = (UV - vec2(0.5, 0.45)) / zoom + vec2(0.5, 0.45) + pan;
	vec4 art = texture(TEXTURE, clamp(moved, vec2(0.0), vec2(1.0)));
	// Near the slant the moved sample can land outside the panel; fall back to the plain one.
	vec3 rgb = mix(texture(TEXTURE, UV).rgb, art.rgb, step(0.5, art.a));
	rgb *= brightness;
	// Diagonal band (steeper than the panel slant) travelling left to right.
	vec2 px = UV / TEXTURE_PIXEL_SIZE;
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	float across = (px.x + px.y * 0.55) / (size.x + size.y * 0.55);
	float band = smoothstep(0.09, 0.0, abs(across - shine));
	rgb += shine_color.rgb * band * shine_strength;
	COLOR = vec4(rgb, mask) * modulate_color;
}
