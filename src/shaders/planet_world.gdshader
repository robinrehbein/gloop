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
// Wind-blown bands across open sand.
uniform float dunes : hint_range(0.0, 1.0) = 0.0;
// Whether the summits carry snow or bare stone.
uniform float frost : hint_range(0.0, 1.0) = 1.0;
uniform vec3 deep_color : source_color = vec3(0.02, 0.22, 0.46);
uniform vec3 shallow_color : source_color = vec3(0.10, 0.62, 0.72);
uniform vec3 shore_color : source_color = vec3(0.88, 0.76, 0.54);
uniform vec3 low_color : source_color = vec3(0.32, 0.58, 0.24);
uniform vec3 high_color : source_color = vec3(0.10, 0.34, 0.22);
uniform vec3 rock_color : source_color = vec3(0.46, 0.40, 0.40);
uniform vec3 peak_color : source_color = vec3(0.92, 0.96, 1.0);

// A changed climate runs around the globe: up to the angle front.w from front.xyz the new look holds, beyond it the old one.
uniform vec4 front = vec4(0.0, 1.0, 0.0, 9.0);
uniform vec3 front_glow : source_color = vec3(0.0);
uniform vec3 old_deep_color : source_color;
uniform vec3 old_shallow_color : source_color;
uniform vec3 old_shore_color : source_color;
uniform vec3 old_low_color : source_color;
uniform vec3 old_high_color : source_color;
uniform vec3 old_rock_color : source_color;
uniform vec3 old_peak_color : source_color;
uniform float old_sea;
uniform float old_cap;
uniform float old_sea_glow;
uniform float old_sea_rough;
uniform float old_dunes;
uniform float old_frost;
// Places the captain has worked on, w = how far they are: sown ground, and lakes (w > 0) or volcanoes (w < 0).
uniform vec4 greens[9];
uniform vec4 pits[6];
uniform int green_count = 0;
uniform int pit_count = 0;
uniform vec3 green_low : source_color = vec3(0.27, 0.47, 0.20);
uniform vec3 green_high : source_color = vec3(0.08, 0.29, 0.18);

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

// The same noise together with its slope, which costs hardly more than the height alone.
vec4 slope3(vec3 p) {
	vec3 i = floor(p);
	vec3 w = fract(p);
	vec3 f = w * w * (3.0 - 2.0 * w);
	vec3 df = 6.0 * w * (1.0 - w);
	float a = hash31(i);
	float b = hash31(i + vec3(1, 0, 0));
	float c = hash31(i + vec3(0, 1, 0));
	float d = hash31(i + vec3(1, 1, 0));
	float e = hash31(i + vec3(0, 0, 1));
	float g = hash31(i + vec3(1, 0, 1));
	float h = hash31(i + vec3(0, 1, 1));
	float k = hash31(i + vec3(1, 1, 1));
	float x0 = mix(a, b, f.x);
	float x1 = mix(c, d, f.x);
	float x2 = mix(e, g, f.x);
	float x3 = mix(h, k, f.x);
	float y0 = mix(x0, x1, f.y);
	float y1 = mix(x2, x3, f.y);
	return vec4(
		mix(y0, y1, f.z),
		mix(mix(b - a, d - c, f.y), mix(g - e, k - h, f.y), f.z) * df.x,
		mix(x1 - x0, x3 - x2, f.z) * df.y,
		(y1 - y0) * df.z);
}

// How much of a pattern is left when its waves get as small as the pixels of the screen.
float kept(float waves, float step_size) {
	return 1.0 - smoothstep(0.10, 0.42, waves * step_size);
}

void vertex() {
	v_dir = VERTEX;
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec3 p = d * 1.45 + seed + 20.0;
	float pixel = length(fwidth(d)) * 0.7;
	float bend = noise3(p * 1.4 + 7.0);
	vec4 land = slope3(p + bend * 0.9);
	vec4 range = slope3(p * 2.7 + bend);
	float ridge = 1.0 - abs(range.x * 2.0 - 1.0);
	// From far away only the large shapes stay: finer ones would turn into flickering dots.
	float fine_kept = kept(9.4, pixel);
	float grain_kept = kept(21.7, pixel);
	vec4 hills = slope3(p * 6.5);
	vec4 stones = slope3(p * 15.0);
	float grit_kept = kept(52.0, pixel);
	vec4 grit = slope3(p * 36.0);
	float fine = mix(0.5, hills.x, fine_kept);
	float grain = mix(0.5, stones.x, grain_kept);
	float h = land.x * 0.62 + ridge * 0.17 + fine * 0.15 + grain * 0.06;

	vec3 deep_c = deep_color;
	vec3 shallow_c = shallow_color;
	vec3 shore_c = shore_color;
	vec3 low_c = low_color;
	vec3 high_c = high_color;
	vec3 rock_c = rock_color;
	vec3 peak_c = peak_color;
	float sea_v = sea;
	float cap_v = cap;
	float glow_v = sea_glow;
	float rough_v = sea_rough;
	float dunes_v = dunes;
	float frost_v = frost;
	float edge = 0.0;
	if (front.w < 4.0) {
		float gone = acos(clamp(dot(d, front.xyz), -1.0, 1.0)) + (bend - 0.5) * 0.30 + (hills.x - 0.5) * 0.10;
		float old = smoothstep(front.w - 0.16, front.w, gone);
		edge = smoothstep(front.w - 0.30, front.w - 0.06, gone) * (1.0 - smoothstep(front.w - 0.06, front.w + 0.02, gone));
		deep_c = mix(deep_c, old_deep_color, old);
		shallow_c = mix(shallow_c, old_shallow_color, old);
		shore_c = mix(shore_c, old_shore_color, old);
		low_c = mix(low_c, old_low_color, old);
		high_c = mix(high_c, old_high_color, old);
		rock_c = mix(rock_c, old_rock_color, old);
		peak_c = mix(peak_c, old_peak_color, old);
		sea_v = mix(sea_v, old_sea, old);
		cap_v = mix(cap_v, old_cap, old);
		glow_v = mix(glow_v, old_sea_glow, old);
		rough_v = mix(rough_v, old_sea_rough, old);
		dunes_v = mix(dunes_v, old_dunes, old);
		frost_v = mix(frost_v, old_frost, old);
	}
	float green = 0.0;
	for (int i = 0; i < green_count; i++) {
		float near = 1.0 - smoothstep(0.16, 0.44, distance(d, greens[i].xyz) + (fine - 0.5) * 0.24);
		green = max(green, near * greens[i].w);
	}
	low_c = mix(low_c, green_low, green);
	high_c = mix(high_c, green_high, green);
	dunes_v *= 1.0 - green;
	cap_v += green * 0.35;

	// Noise gathers around the middle, so the sea level is stretched to match its share.
	float level = mix(0.22, 0.74, sea_v);
	float up = h - level;
	float melt = 0.0;
	float ash = 0.0;
	for (int i = 0; i < pit_count; i++) {
		float power = abs(pits[i].w);
		float away = distance(d, pits[i].xyz) + (hills.x - 0.5) * 0.12 + (range.x - 0.5) * 0.16 + (stones.x - 0.5) * 0.03;
		if (pits[i].w > 0.0) {
			// A crater: a rim above everything around it, filled with melt water.
			float rim = smoothstep(0.30, 0.19, away) * power;
			float bowl = smoothstep(0.185, 0.135, away) * power;
			up = mix(up, max(up, 0.045), rim);
			up = mix(up, -0.03 - 0.10 * smoothstep(0.15, 0.03, away), bowl);
			melt = max(melt, bowl);
		} else {
			float foot = smoothstep(0.34, 0.20, away) * power;
			up = mix(up, clamp(up, 0.06, 0.15), foot);
			ash = max(ash, smoothstep(0.32, 0.15, away) * mix(0.55, 1.0, ridge) * power);
		}
	}
	deep_c = mix(deep_c, vec3(0.01, 0.16, 0.34), melt);
	shallow_c = mix(shallow_c, vec3(0.07, 0.46, 0.58), melt);
	glow_v *= 1.0 - melt;
	cap_v += max(melt, ash) * 0.35;
	float px = max(fwidth(up), 0.002);
	float soft = min(px * 0.8, 0.05);
	float dry = smoothstep(-px, px, up);

	float ripple = mix(0.5, noise3(d * 26.0 + vec3(0.0, TIME * 0.10, 0.0) * moving), kept(26.0, pixel));
	vec3 wet = mix(deep_c, shallow_c, smoothstep(-0.17, -0.01, up + (ripple - 0.5) * 0.02));
	float soil = up + (fine - 0.5) * 0.06;
	vec3 ground = mix(shore_c, low_c, smoothstep(0.008 - soft, 0.034 + soft * 0.4, soil));
	ground = mix(ground, high_c, smoothstep(0.07, 0.15, soil + (bend - 0.5) * 0.10));
	ground = mix(ground, rock_c, smoothstep(0.20 - soft, 0.26 + soft, soil));
	ground *= mix(0.80, 1.14, grain) * mix(0.90, 1.08, ridge);
	// Dunes lie across the wind and bend around the hills.
	float wave = sin(p.y * 58.0 + bend * 16.0 + hills.x * 5.0) * 0.5 + 0.5;
	float sand = dunes_v * kept(11.0, pixel) * (1.0 - smoothstep(0.16, 0.26, soil));
	ground *= 1.0 - sand * 0.26 * wave * wave;

	// Snow keeps its folds: blue in the hollows, bright only on the crests.
	float fold = clamp(ridge * 0.55 + fine * 0.65 + (grain - 0.5) * 0.5 + (grit.x - 0.5) * 0.35 * grit_kept - 0.10, 0.0, 1.0);
	vec3 snow = mix(vec3(0.42, 0.66, 1.0), vec3(0.92, 0.97, 1.0), smoothstep(0.30, 0.80, fold)) * mix(0.34, 1.0, fold);
	ground *= mix(1.0, mix(0.55, 1.22, fold), smoothstep(0.05, 0.20, soil));
	ground *= 1.0 + (grit.x - 0.5) * 0.30 * grit_kept;
	float crown = smoothstep(0.30 - soft, 0.335 + soft, soil + (grain - 0.5) * 0.05);
	ground = mix(ground, peak_c * mix(vec3(mix(0.74, 1.04, fold)), snow * 0.62, frost_v), crown);
	ground = mix(ground, vec3(0.055, 0.045, 0.05) * mix(0.6, 1.5, grain), ash * 0.92);

	float ice = smoothstep(cap_v - 0.02, cap_v + 0.03, abs(d.y) + (fine - 0.5) * 0.16 + (bend - 0.5) * 0.10);
	vec3 col = mix(wet, ground, dry);
	// Old ice breaks along thin blue lines.
	float crack = smoothstep(0.095, 0.035, abs(hills.x - 0.5) + stones.x * 0.05) * fine_kept;
	vec3 sheet = vec3(0.55, 0.62, 0.70) * snow;
	sheet = mix(sheet, vec3(0.14, 0.40, 0.56), crack * 0.70);
	col = mix(col, sheet, ice);
	float open_sea = (1.0 - dry) * (1.0 - ice);

	// Mountains catch the light: the slope of every layer tilts the ground.
	vec3 rise = land.yzw * 0.62 - range.yzw * clamp((range.x - 0.5) * 12.0, -1.0, 1.0) * 0.92;
	rise += hills.yzw * 0.55 * fine_kept + stones.yzw * 0.40 * grain_kept + grit.yzw * 0.22 * grit_kept;
	rise -= d * dot(rise, d);
	vec3 lean = rise * 0.52 * max(dry, ice);
	NORMAL = normalize(NORMAL - (VIEW_MATRIX * MODEL_MATRIX * vec4(lean, 0.0)).xyz / length(MODEL_MATRIX[0].xyz));

	ALBEDO = col;
	EMISSION = shallow_c * glow_v * open_sea * smoothstep(-0.20, 0.0, up) + col * 0.05 + front_glow * edge * 0.5;
	ROUGHNESS = mix(0.88, rough_v + ripple * 0.10, open_sea);
	SPECULAR = mix(0.22, 0.30, open_sea);
}
