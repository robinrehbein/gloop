shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Mineral chimney: dark layered rock whose seams and throat glow from within.
// UV.x angle, UV2.x seed, UV2.y height 0..1 (above 1.5 = glowing throat or crystal).
uniform vec3 rock_color : source_color = vec3(0.36, 0.33, 0.38);
uniform vec3 crust_color : source_color = vec3(0.80, 0.70, 0.56);
uniform vec3 mineral_color : source_color = vec3(1.0, 0.56, 0.14);
uniform vec3 pool_color : source_color = vec3(0.10, 0.74, 0.80);
uniform float glow = 1.0;

varying vec3 v_obj;
varying float v_flat;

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
	v_flat = NORMAL.y;
	// Stone is never turned on a lathe. COLOR.a marks the pools, whose rims must stay above the brine.
	VERTEX += NORMAL * (noise3(VERTEX * 11.0 + 5.0) - 0.5) * 0.06 * (1.0 - step(1.5, UV2.y)) * (1.0 - COLOR.a);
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
	// Pale sinter gathers on every ledge.
	float ledge = smoothstep(0.55, 0.90, v_flat);
	col = mix(col, crust_color * mix(0.75, 1.1, n), ledge * mix(0.35, 0.85, noise3(v_obj * 6.0 + 3.0)) * (1.0 - lamp));
	float swirl = noise3(v_obj * vec3(14.0, 3.0, 14.0) + vec3(TIME * 0.25, 0.0, 0.0));
	ALBEDO = mix(mix(col, mineral_color * 0.45, seam), mineral_color * 0.55, lamp);
	EMISSION = mineral_color * glow * (seam * mix(0.35, 1.0, hot) + hot * hot * 0.03 + lamp * mix(0.35, 1.05, swirl));
	// Hot springs: clear blue water in the middle, minerals at the rim.
	float pool = lamp * step(0.5, COLOR.a);
	vec3 brine = mix(mineral_color, pool_color, smoothstep(0.925, 0.942, UV.y + (swirl - 0.5) * 0.012));
	ALBEDO = mix(ALBEDO, brine * 0.55, pool);
	EMISSION = mix(EMISSION, brine * glow * 0.45, pool);
	ROUGHNESS = mix(0.84, 0.40, lamp);
	SPECULAR = 0.28;
}
