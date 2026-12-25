shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Layered ink-slate stone with moss on top and thin Gloop seams in the cracks.
// COLOR.rgb is a baked tint with occlusion.
uniform vec3 dark_stone : source_color = vec3(0.38, 0.45, 0.49);
uniform vec3 light_stone : source_color = vec3(0.72, 0.72, 0.68);
uniform vec3 warm_stone : source_color = vec3(0.68, 0.51, 0.40);
uniform vec3 moss_dark : source_color = vec3(0.07, 0.28, 0.24);
uniform vec3 moss_light : source_color = vec3(0.26, 0.46, 0.26);
uniform vec3 vein_color : source_color = vec3(0.16, 0.86, 0.76);
uniform float moss_amount = 1.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_pos;
varying vec3 v_nrm;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 e = vec2(0.0, 1.0);
	return mix(
		mix(mix(hash31(i), hash31(i + e.yxx), f.x), mix(hash31(i + e.xyx), hash31(i + e.yyx), f.x), f.y),
		mix(mix(hash31(i + e.xxy), hash31(i + e.yxy), f.x), mix(hash31(i + e.xyy), hash31(i + e.yyy), f.x), f.y),
		f.z);
}

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(v_nrm);
	float broad = noise3(v_pos * 0.9);
	vec3 gp = v_pos * 5.5;
	float grain = noise3(gp);
	float fine = noise3(v_pos * 17.0);

	// Tilted sediment bands of uneven thickness.
	float layer = (v_pos.y + v_pos.x * 0.22 - v_pos.z * 0.13) * 3.4 + (broad - 0.5) * 2.2;
	float band = noise3(vec3(floor(layer) * 3.7, 1.0, 2.0));
	float seam = smoothstep(0.80, 1.0, abs(fract(layer) * 2.0 - 1.0));
	vec3 col = mix(dark_stone, light_stone, clamp(band * 0.45 + broad * 0.35 + grain * 0.30, 0.0, 1.0));
	col *= mix(0.86, 1.12, fine);
	col = mix(col, warm_stone, smoothstep(0.66, 0.90, band) * 0.45);
	col *= mix(1.0, 0.72, seam * (1.0 - n.y * 0.6));

	float moss = smoothstep(0.66, 0.80, n.y + (broad - 0.5) * 0.9 + (grain - 0.5) * 0.45 + (fine - 0.5) * 0.40) * moss_amount;
	col = mix(col, mix(moss_dark, moss_light, grain * 0.4 + fine * 0.4 + max(n.y, 0.0) * 0.25), moss);
	col *= COLOR.rgb;

	float crack = abs(noise3(v_pos * 1.3 + 19.0) - 0.5);
	float vein = (1.0 - smoothstep(0.002, 0.013, crack)) * smoothstep(0.45, 0.65, broad) * (1.0 - moss);

	// Grain relief from the noise slope.
	vec3 slope = vec3(noise3(gp + vec3(0.35, 0.0, 0.0)), noise3(gp + vec3(0.0, 0.35, 0.0)), noise3(gp + vec3(0.0, 0.0, 0.35))) - grain;
	vec3 bumped = normalize(n - (slope - n * dot(slope, n)) * 0.55);
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
	ALBEDO = col;
	EMISSION = vein_color * vein * mix(0.22, 1.0, night);
	ROUGHNESS = mix(0.78, 0.94, moss);
	SPECULAR = 0.26;
}
