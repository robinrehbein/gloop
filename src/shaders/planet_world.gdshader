shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// A whole world on a plain ball: seas, coasts, ranges and ice grow from its own seed.
// Every planet kind is only a set of colours, so terraforming can shift them step by step.
uniform vec3 seed = vec3(0.0);
uniform float sea : hint_range(0.0, 1.0) = 0.5;
uniform float cap : hint_range(0.0, 1.2) = 0.86;
uniform float sea_glow : hint_range(0.0, 3.0) = 0.0;
uniform float sea_rough : hint_range(0.0, 1.0) = 0.22;
uniform float moving : hint_range(0.0, 1.0) = 0.0;
uniform vec3 deep_color : source_color = vec3(0.02, 0.22, 0.46);
uniform vec3 shallow_color : source_color = vec3(0.10, 0.62, 0.72);
uniform vec3 shore_color : source_color = vec3(0.88, 0.76, 0.54);
uniform vec3 low_color : source_color = vec3(0.32, 0.58, 0.24);
uniform vec3 high_color : source_color = vec3(0.10, 0.34, 0.22);
uniform vec3 rock_color : source_color = vec3(0.46, 0.40, 0.40);
uniform vec3 peak_color : source_color = vec3(0.92, 0.96, 1.0);

varying vec3 v_dir;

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

// How much of a pattern is left when its waves get as small as the pixels of the screen.
float kept(float waves, float step_size) {
	return 1.0 - smoothstep(0.10, 0.42, waves * step_size);
}

// Continents and ranges without the fine grain.
float coarse(vec3 p, float bend) {
	return noise3(p + bend * 0.9) * 0.62 + (1.0 - abs(noise3(p * 2.7 + bend) * 2.0 - 1.0)) * 0.17;
}

void vertex() {
	v_dir = VERTEX;
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec3 p = d * 1.45 + seed + 20.0;
	float pixel = length(fwidth(d)) * 0.7;
	float bend = noise3(p * 1.4 + 7.0);
	float ridge = 1.0 - abs(noise3(p * 2.7 + bend) * 2.0 - 1.0);
	// From far away only the large shapes stay: finer ones would turn into flickering dots.
	float fine = mix(0.5, noise3(p * 6.5), kept(9.4, pixel));
	float grain = mix(0.5, noise3(p * 15.0), kept(21.7, pixel));
	float h = coarse(p, bend) + fine * 0.15 + grain * 0.06;

	// Noise gathers around the middle, so the sea level is stretched to match its share.
	float level = mix(0.22, 0.74, sea);
	float up = h - level;
	float px = max(fwidth(up), 0.002);
	float soft = min(px * 0.8, 0.05);
	float dry = smoothstep(-px, px, up);

	float ripple = mix(0.5, noise3(d * 26.0 + vec3(0.0, TIME * 0.10, 0.0) * moving), kept(26.0, pixel));
	vec3 wet = mix(deep_color, shallow_color, smoothstep(-0.17, -0.01, up + (ripple - 0.5) * 0.02));
	float soil = up + (fine - 0.5) * 0.06;
	vec3 ground = mix(shore_color, low_color, smoothstep(0.008 - soft, 0.034 + soft * 0.4, soil));
	ground = mix(ground, high_color, smoothstep(0.07, 0.15, soil + (bend - 0.5) * 0.10));
	ground = mix(ground, rock_color, smoothstep(0.20 - soft, 0.26 + soft, soil));
	ground = mix(ground, peak_color, smoothstep(0.30 - soft, 0.335 + soft, soil));
	ground *= mix(0.80, 1.14, grain) * mix(0.90, 1.08, ridge);

	float ice = smoothstep(cap - 0.02, cap + 0.03, abs(d.y) + (fine - 0.5) * 0.16 + (bend - 0.5) * 0.10);
	vec3 col = mix(wet, ground, dry);
	col = mix(col, vec3(0.70, 0.79, 0.87) * mix(0.88, 1.04, grain), ice);
	float open_sea = (1.0 - dry) * (1.0 - ice);

	// Mountains catch the light: two more looks at the coarse shape give the slope.
	vec3 side = normalize(cross(d, abs(d.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	vec3 front = cross(d, side);
	float base = coarse(p, bend);
	float to_side = coarse(p + side * 0.05, bend) - base;
	float to_front = coarse(p + front * 0.05, bend) - base;
	vec3 lean = (side * to_side + front * to_front) * 5.0 * dry * (1.0 - ice * 0.6);
	NORMAL = normalize(NORMAL - (VIEW_MATRIX * MODEL_MATRIX * vec4(lean, 0.0)).xyz / length(MODEL_MATRIX[0].xyz));

	ALBEDO = col;
	EMISSION = shallow_color * sea_glow * open_sea * smoothstep(-0.20, 0.0, up) + col * 0.05;
	ROUGHNESS = mix(0.88, sea_rough + ripple * 0.10, open_sea);
	SPECULAR = mix(0.22, 0.30, open_sea);
}
