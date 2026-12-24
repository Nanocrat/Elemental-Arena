// Wind on whatever hangs or flies: `gale` 0 = a breeze, 1 = the squall; `wind` = the way it blows (x, z).
uniform float gale : hint_range(0.0, 1.0) = 0.0;
uniform vec2 wind = vec2(0.86, 0.5);

// How far a hanging line is blown aside where it hangs lowest (weight 1).
vec3 swung(vec3 at, float weight) {
	float sway = sin(TIME * mix(1.5, 5.2, gale) + at.x * 0.31 + at.z * 0.2);
	vec2 way = wind * gale * 0.55 + vec2(wind.y, -wind.x) * sway * mix(0.05, 0.16, gale) + wind * sway * mix(0.04, 0.20, gale);
	return vec3(way.x, gale * 0.22 + abs(sway) * 0.02, way.y) * weight;
}
