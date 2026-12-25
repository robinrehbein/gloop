shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Mineral chimney: dark layered rock whose seams and throat glow from within.
// UV.x angle, UV2.x seed, UV2.y height 0..1 (above 1.5 = glowing throat or crystal).
uniform vec3 rock_color : source_color = vec3(0.27, 0.29, 0.38);
uniform vec3 crust_color : source_color = vec3(0.62, 0.56, 0.50);
uniform vec3 mineral_color : source_color = vec3(1.0, 0.56, 0.14);
uniform float glow = 1.0;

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
	float h = UV2.y;
	float lamp = step(1.5, h);
	float n = noise3(v_obj * 9.0 + UV2.x * 5.0);
	float layer = v_obj.y * 9.0 + n * 1.3 + UV2.x;
	float band = abs(fract(layer) - 0.5);
	float seam = (1.0 - smoothstep(0.03, 0.10, band)) * smoothstep(0.48, 0.70, noise3(v_obj * 5.0 + 11.0));
	float hot = smoothstep(0.35, 1.0, h);

	vec3 col = mix(rock_color, crust_color, smoothstep(0.45, 0.80, n) * 0.7);
	col *= mix(0.72, 1.08, fract(floor(layer) * 0.37));
	ALBEDO = mix(mix(col, mineral_color * 0.45, seam), mineral_color * 0.55, lamp);
	EMISSION = mineral_color * glow * (seam * mix(0.35, 1.0, hot) + hot * hot * 0.03 + lamp * 1.15);
	ROUGHNESS = mix(0.84, 0.40, lamp);
	SPECULAR = 0.28;
}
