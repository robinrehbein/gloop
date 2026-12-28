shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// A small volcano: dark rock with streams of lava. COLOR.r = throat, COLOR.g = height.
varying vec3 v_obj;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	vec2 way = normalize(v_obj.xz + vec2(0.0001));
	float grain = noise3(v_obj * 11.0 + 30.0);
	float bed = noise3(vec3(way * 2.6, v_obj.y * 1.3) + 12.0);
	float stream = smoothstep(0.62, 0.72, bed) * smoothstep(0.02, 0.35, COLOR.g);
	float hot = max(COLOR.r, stream * (0.65 + 0.35 * sin(TIME * 1.6 - v_obj.y * 9.0)));
	vec3 rock = mix(vec3(0.05, 0.035, 0.04), vec3(0.22, 0.15, 0.13), grain);
	ALBEDO = mix(rock, vec3(0.5, 0.08, 0.01), hot);
	EMISSION = mix(vec3(0.9, 0.12, 0.01), vec3(1.4, 0.62, 0.12), hot * grain) * hot * 1.3;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
