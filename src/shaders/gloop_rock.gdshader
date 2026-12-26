shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Weathered layered stone: streaks, lichen, moss on top and Gloop seams that glow at night.
// COLOR.rgb is a baked tint with occlusion.
uniform vec3 dark_stone : source_color = vec3(0.36, 0.37, 0.37);
uniform vec3 light_stone : source_color = vec3(0.70, 0.68, 0.62);
uniform vec3 warm_stone : source_color = vec3(0.60, 0.48, 0.36);
uniform vec3 moss_dark : source_color = vec3(0.12, 0.22, 0.07);
uniform vec3 moss_light : source_color = vec3(0.38, 0.48, 0.16);
uniform vec3 vein_color : source_color = vec3(0.16, 0.86, 0.76);
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;
uniform float water_level = -1000.0;
uniform float moss_amount = 1.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;

// Large lands: R snow, G canyon, B ash. Stone belongs to the ground it lies on.
uniform sampler2D kinds_map : filter_linear, repeat_disable;
uniform vec2 map_center = vec2(0.0);
uniform float land_half = 0.0;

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

// Broad and fine painted noise, projected from the sides and from above.
vec4 stone_tex(vec3 p, vec3 w) {
	return texture(ground_noise, p.zy) * w.x + texture(ground_noise, p.xz) * w.y + texture(ground_noise, p.xy) * w.z;
}

float relief(vec3 p, vec3 w) {
	return stone_tex(p * 0.33 + 0.1, w).r * 0.75 + stone_tex(p * 0.80 + 0.6, w).r * 0.25;
}

void fragment() {
	vec3 n = normalize(v_nrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float broad = noise3(v_pos * 0.9);
	vec4 mid = stone_tex(v_pos * 0.23, w);
	vec4 small = stone_tex(v_pos * 0.52 + 0.37, w);
	float grain = small.a;

	// Bedding: soft tilted layers, only here and there weathered out into a dark joint.
	float layer = (v_pos.y + v_pos.x * 0.22 - v_pos.z * 0.13) * 2.6 + (broad - 0.5) * 2.6 + (mid.r - 0.5) * 1.6;
	float bed = noise3(vec3(floor(layer) * 3.7, 1.0, 2.0));
	float to_next = smoothstep(0.35, 1.0, fract(layer));
	bed = mix(bed, noise3(vec3((floor(layer) + 1.0) * 3.7, 1.0, 2.0)), to_next);
	float seam = smoothstep(0.86, 0.99, abs(fract(layer + 0.5) * 2.0 - 1.0)) * smoothstep(0.42, 0.62, mid.a);
	vec3 col = mix(dark_stone, light_stone, clamp(bed * 0.40 + mid.r * 0.40 + (grain - 0.5) * 0.35 + 0.10, 0.0, 1.0));
	col = mix(col, warm_stone, smoothstep(0.50, 0.80, mid.a * 0.6 + bed * 0.4) * 0.38);
	col *= mix(0.80, 1.16, small.g);
	// Rain leaves dark streaks on steep faces, lichen pale freckles.
	float streak = texture(ground_noise, vec2((v_pos.x + v_pos.z) * 0.13, v_pos.y * 0.035)).a;
	col *= 1.0 - smoothstep(0.52, 0.74, streak) * (1.0 - abs(n.y)) * 0.26;
	float lichen = smoothstep(0.70, 0.78, small.r * 0.55 + mid.g * 0.45);
	col = mix(col, vec3(0.62, 0.62, 0.42), lichen * 0.45);
	col *= mix(1.0, 0.62, seam);

	float cover = n.y + (broad - 0.5) * 0.7 + (mid.a - 0.5) * 0.9 + (small.a - 0.5) * 0.7;
	vec3 kind = vec3(0.0);
	if (land_half > 0.0) {
		kind = texture(kinds_map, (v_pos.xz - map_center) / (2.0 * land_half) + 0.5).rgb;
		col = mix(col, col * vec3(1.45, 0.72, 0.46), kind.g);
		col = mix(col, col * vec3(0.26, 0.23, 0.23), kind.b);
	}
	float moss = smoothstep(0.62, 0.98, cover) * moss_amount * (1.0 - max(max(kind.r, kind.g), kind.b));
	vec3 moss_col = mix(moss_dark, moss_light, clamp(small.g * 0.7 + mid.r * 0.5 - 0.1, 0.0, 1.0)) * mix(0.70, 1.20, small.a);
	col = mix(col, moss_col, smoothstep(0.15, 0.75, moss + (small.g - 0.5) * 0.5));
	col = mix(col, vec3(0.62, 0.71, 0.84), smoothstep(0.45, 0.80, cover) * kind.r);
	col *= COLOR.rgb;
	// At the sea: a dark wet band, a broken foam collar, and sand settled on what lies below.
	float above = v_pos.y - water_level - sin(TIME * 0.62 + v_pos.x * 0.4) * 0.035;
	float wet = 0.0;
	float collar = 0.0;
	if (above < 0.8 && water_level > -900.0) {
		wet = 1.0 - smoothstep(0.10, 0.42, above + (small.a - 0.5) * 0.30);
		col *= mix(1.0, 0.50, wet);
		col = mix(col, vec3(0.42, 0.36, 0.25), smoothstep(0.02, -0.22, above) * 0.85);
		float lace = stone_tex(v_pos * vec3(0.75, 1.4, 0.75) + vec3(0.0, TIME * 0.02, 0.0), w).a;
		collar = smoothstep(0.075, 0.0, abs(above - 0.02 - (lace - 0.5) * 0.10)) * smoothstep(0.36, 0.60, lace);
		col = mix(col, vec3(0.80, 0.83, 0.83), collar * 0.85);
	}

	// Gloop seams only wake up in the dark.
	float crack = abs(noise3(v_pos * 1.3 + 19.0) - 0.5);
	float vein = (1.0 - smoothstep(0.001, 0.008, crack)) * smoothstep(0.45, 0.65, broad) * (1.0 - moss);

	// Relief from the slope of the painted noise.
	vec3 e = vec3(0.05, 0.0, 0.0);
	vec3 slope = vec3(relief(v_pos + e.xyy, w), relief(v_pos + e.yxy, w), relief(v_pos + e.yyx, w)) - relief(v_pos, w);
	vec3 bumped = normalize(n - (slope - n * dot(slope, n)) * 3.4);
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
	ALBEDO = col;
	EMISSION = vein_color * vein * 0.9 * night * night;
	ROUGHNESS = mix(mix(0.80, 0.95, moss), 0.42, wet * (1.0 - collar));
	SPECULAR = 0.22;
}
