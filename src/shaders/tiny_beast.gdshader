shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Toy animals on a planet: a herd wanders in a wide round, stops to graze and goes on.
// COLOR.a of the instance is where the herd is on its round. PlanetWork.roam() has the same sums.
uniform float clock = 0.0;
uniform float roam = 1.0;
uniform float fright = 0.0;
uniform float shine = 0.10;

void vertex() {
	float own = float(INSTANCE_ID) * 1.7;
	float t = clock * 0.55 + COLOR.a * 40.0 + sin(own) * 0.35;
	float pace = 0.5 + 0.5 * cos(t);
	float round_at = (t + sin(t) * 0.95) * 0.618;
	vec3 out_way = vec3(cos(round_at), 0.0, sin(round_at));
	vec3 on_way = vec3(-out_way.z, 0.0, out_way.x);
	float hop = abs(sin(clock * 6.0 + own)) * 0.16 * pace + abs(sin(clock * 11.0 + own)) * 0.45 * fright;
	// Grazing: the front goes down while the herd stands.
	float bow = max(0.0, VERTEX.z) * (1.0 - smoothstep(0.0, 0.25, pace)) * (1.0 - fright) * 0.75;
	vec3 there = out_way * (1.2 + VERTEX.x) + on_way * VERTEX.z + vec3(0.0, VERTEX.y + hop - bow * smoothstep(0.25, 0.6, VERTEX.y), 0.0);
	VERTEX = mix(VERTEX, there, roam);
	NORMAL = mix(NORMAL, out_way * NORMAL.x + on_way * NORMAL.z + vec3(0.0, NORMAL.y, 0.0), roam);
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * shine;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
}
