// The bowhead's shadow gliding under the ice: xz = where its shoulders are, zw = the way it swims.
uniform vec4 whale = vec4(0.0, 0.0, 1.0, 0.0);
uniform float whale_dark : hint_range(0.0, 1.0) = 0.0;

float whale_shadow(vec2 at) {
	vec2 off = at - whale.xy;
	float along = dot(off, whale.zw);
	float beat = sin(TIME * 4.2 + along * 0.5) * 0.09 * max(-along, 0.0);
	float aside = abs(dot(off, vec2(-whale.w, whale.z)) + beat);
	float body = 1.95 * sqrt(max(1.0 - pow(max((along - 0.5) / 5.6, (-along + 0.5) / 7.4), 2.0), 0.0));
	float fin = 1.9 * smoothstep(1.4, 0.2, abs(along + 0.7 + aside * 0.45 - 1.2));
	float fluke = 2.7 * smoothstep(0.85, 0.1, abs(along + 6.4 - aside * 0.35));
	float wide = max(max(body, body + fin * step(0.2, body)), fluke);
	return smoothstep(0.75, -0.35, aside - wide) * step(0.05, wide) * whale_dark;
}
