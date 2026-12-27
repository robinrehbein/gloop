shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Settled ground of a city: pale paving that stands out from meadow and desert, with avenues
// between the slots in the colour of the owner.
// UV.x angle 0..1, UV.y distance from the centre 0..1.
uniform vec4 accent : source_color = vec4(0.24, 0.90, 0.82, 1.0);
uniform vec3 stone_color : source_color = vec3(0.80, 0.76, 0.66);
uniform vec3 edge_color : source_color = vec3(0.34, 0.42, 0.26);

varying vec3 v_obj;

vec2 hash22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	vec2 p = v_obj.xz * 7.0;
	vec2 c = floor(p);
	float d1 = 9.0;
	float d2 = 9.0;
	float shade = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 rnd = hash22(c + o + 40.0);
			float d = length(o + rnd - fract(p));
			if (d < d1) {
				d2 = d1;
				d1 = d;
				shade = rnd.x;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float joint = 1.0 - smoothstep(0.02, 0.12, d2 - d1);
	vec3 col = stone_color * mix(0.90, 1.06, shade) * (1.0 - joint * 0.16);
	col = mix(col, edge_color, smoothstep(0.90, 1.0, UV.y + (shade - 0.5) * 0.14));

	// Eight canals run between the building slots and fade out towards the rim.
	float bend = sin(UV.y * 7.0) * 0.045;
	float spoke = abs(fract((UV.x + bend) * 8.0) - 0.5) / 8.0 * TAU * max(UV.y, 0.05);
	float canal = (1.0 - smoothstep(0.020, 0.034, spoke)) * smoothstep(0.42, 0.46, UV.y) * (1.0 - smoothstep(0.82, 0.88, UV.y));

	ALBEDO = mix(col, accent.rgb * 0.62, canal * 0.8);
	EMISSION = accent.rgb * canal * 0.10;
	ROUGHNESS = 0.86;
	SPECULAR = 0.22;
}
