shader_type canvas_item;
// Lettering that appears as if a brush wrote it from left to right, and dries away (InkText).

#include "ink_common.gdshaderinc"

uniform float written = 1.0;
// Where the words start and end inside the label (px).
uniform vec2 span = vec2(0.0, 100.0);
uniform float height = 60.0;

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float edge = height * 0.35;
	// The brush leans: the top of a letter is written before its foot, with ragged bristles.
	float reached = at.x - span.x + (at.y / height) * edge * 0.6 + (noise(vec2(at.y / 4.0, 3.0)) - 0.5) * edge;
	float front = written * (span.y - span.x + edge * 4.0) - edge * 1.5;
	COLOR.a *= 1.0 - smoothstep(front - edge * 0.3, front + edge * 0.3, reached);
	COLOR.a *= undried(at, clamp((at.x - span.x) / max(span.y - span.x, 1.0), 0.0, 1.0));
}
