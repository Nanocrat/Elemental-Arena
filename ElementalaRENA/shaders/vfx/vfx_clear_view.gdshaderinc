// Clear view: effects between the camera and a fighter tear open round that fighter's body, so the
// player always sees who the flames are hitting. ClearView (scripts/vfx/clear_view.gd) writes the
// bodies each frame: xyz the middle of the body, w 0 = off.
global uniform vec4 clear_view_self;
global uniform vec4 clear_view_enemy_0;
global uniform vec4 clear_view_enemy_1;
global uniform vec4 clear_view_enemy_2;

// 0 = this effect never opens, 1 = fully.
uniform float clear_view : hint_range(0.0, 1.0) = 0.0;
// Opens only where the effect is this many metres nearer the camera than the enemy, so what burns
// on the body itself (hit bursts, burn flames) stays whole.
uniform float clear_margin = 1.0;
// The same for the player's own body; lower opens what stands close round the player.
uniform float clear_self_margin = 0.7;

// How far the effect at `vertex` (view space) is opened for one body: 0 whole .. 1 open.
// `order` (the dissolve noise) tears the hole's edge.
float clear_hole(vec3 vertex, mat4 view, vec4 body, float radius, float margin, float order) {
	if (body.w <= 0.0) {
		return 0.0;
	}
	vec3 centre = (view * vec4(body.xyz, 1.0)).xyz;
	float nearer = smoothstep(margin, margin + 0.5, vertex.z - centre.z);
	if (nearer <= 0.0) {
		return 0.0;
	}
	// Where the line of sight through this pixel passes the body, measured from its upright axis.
	vec3 offset = vertex * (centre.z / vertex.z) - centre;
	vec3 up = view[1].xyz;
	offset -= up * clamp(dot(offset, up), -0.55, 0.55);
	float away = length(offset.xy) + (order - 0.5) * 0.45;
	return (1.0 - smoothstep(radius * 0.75, radius, away)) * nearer * body.w;
}

float clear_view_open(vec3 vertex, mat4 view, float order) {
	if (clear_view <= 0.0) {
		return 0.0;
	}
	float open = clear_hole(vertex, view, clear_view_enemy_0, 0.8, clear_margin, order);
	open = max(open, clear_hole(vertex, view, clear_view_enemy_1, 0.8, clear_margin, order));
	open = max(open, clear_hole(vertex, view, clear_view_enemy_2, 0.8, clear_margin, order));
	// The player's own body: wider, but the flames stay half there.
	open = max(open, clear_hole(vertex, view, clear_view_self, 1.5, clear_self_margin, order) * 0.65);
	return open * clear_view;
}
