shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 core_color : source_color = vec4(1.0, 0.86, 0.55, 1.0);
uniform vec4 arm_color : source_color = vec4(0.32, 0.56, 0.98, 1.0);
uniform vec4 outer_color : source_color = vec4(0.04, 0.05, 0.14, 1.0);

varying vec2 v_uv;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Silky, speckle-free 2-octave domain-warped nebula flow (mobile-fast trig ALU)
float nebula_silk(vec2 p, float t) {
	vec2 q = p * 2.1;
	vec2 w1 = vec2(
		sin(q.y * 1.15 + t * 0.45 + cos(q.x * 0.90 - t * 0.30)),
		cos(q.x * 1.10 - t * 0.40 + sin(q.y * 0.95 + t * 0.35))
	);
	q += w1 * 0.72;
	float f1 = sin(q.x * 1.35 + cos(q.y * 1.20 + t * 0.25)) * 0.5 + 0.5;

	vec2 qr = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * q * 1.65;
	vec2 w2 = vec2(
		cos(qr.y * 1.05 - t * 0.32),
		sin(qr.x * 1.12 + t * 0.28)
	);
	qr += w2 * 0.52;
	float f2 = cos(qr.x + sin(qr.y * 0.92 - t * 0.22)) * 0.5 + 0.5;

	return f1 * 0.62 + f2 * 0.38;
}

// Anti-aliased soft star layer with branch-free occupancy (all smoothsteps e0 < e1)
vec3 star_layer(vec2 uv, float scale, float density_start, float min_rad, float max_rad, float time_val, float speed) {
	vec2 grid_uv = uv * scale;
	vec2 cell_id = floor(grid_uv);
	vec2 cell_f = fract(grid_uv) - 0.5;
	vec2 rnd = hash22(cell_id);

	float presence = smoothstep(density_start, 0.998, rnd.x);
	vec2 jitter = (rnd - 0.5) * 0.46;
	float d = length(cell_f - jitter);

	float size_seed = fract(rnd.x * 7.3 + rnd.y * 3.1);
	float rad = mix(min_rad, max_rad, size_seed);
	float core = 1.0 - smoothstep(rad * 0.12, rad * 0.48, d);
	float halo = 1.0 - smoothstep(rad * 0.28, rad, d);
	float shape = core * 0.68 + halo * 0.32;

	float twinkle = 0.72 + 0.28 * sin(time_val * speed + rnd.x * 41.3 + rnd.y * 23.7);

	// Ocean-Glass star tints: aqua-ice, sapphire-white, and soft rose-amber
	vec3 tint_cool = mix(vec3(0.76, 0.92, 1.0), vec3(0.68, 0.96, 0.92), size_seed);
	vec3 tint_warm = vec3(1.0, 0.80, 0.64);
	vec3 star_col = mix(tint_cool, tint_warm, smoothstep(0.58, 0.96, rnd.y));

	return star_col * (shape * presence * twinkle);
}

void vertex() {
	v_uv = UV;
}

void fragment() {
	vec2 centered = (v_uv - 0.5) * 2.0;
	float r2 = dot(centered, centered);
	float r = sqrt(max(r2, 0.0));
	float t = TIME * 0.10;

	// Smooth radial twist avoids atan() singularity and -PI/+PI seam on mobile GPUs
	float twist = r * 3.1 - t * 1.15;
	float ct = cos(twist);
	float st = sin(twist);
	vec2 swirl = vec2(centered.x * ct - centered.y * st, centered.x * st + centered.y * ct);

	// Seam-free 2-arm spiral density derived from swirled direction vector
	vec2 sdir = swirl / max(r, 0.14);
	float spiral_base = (sdir.x * sdir.x - sdir.y * sdir.y) * 0.5 + 0.5;
	spiral_base = mix(0.55, spiral_base, smoothstep(0.08, 0.55, r));

	// Dual counter-swirled silky gas fields separate aqua-teal and rose-amber wisps
	float silk_a = nebula_silk(swirl + vec2(0.25, -0.18), t);
	float silk_b = nebula_silk(mat2(vec2(0.64, -0.77), vec2(0.77, 0.64)) * swirl * 1.18 + vec2(-0.85, 0.60), -t * 0.80 + 1.7);

	float outer_env = exp(-r2 * 0.95);
	float arm_field = clamp(spiral_base * 0.62 + silk_a * 0.52 - 0.14, 0.0, 1.0);
	float main_arm = smoothstep(0.18, 0.86, arm_field) * exp(-r * 1.35);
	float aqua_ridge = smoothstep(0.42, 0.88, silk_b * 0.65 + spiral_base * 0.42) * exp(-r * 1.15);
	float dust = smoothstep(0.56, 0.92, (1.0 - spiral_base) * 0.55 + (1.0 - silk_a) * 0.55) * outer_env;

	float rose_env = exp(-r2 * 2.15) * (0.55 + 0.45 * silk_b);
	float core_outer = exp(-r2 * 3.4);
	float core_inner = exp(-r2 * 8.2);

	// Ocean-Glass palette anchored to existing source_color uniforms (linear space)
	vec3 deep_space = mix(outer_color.rgb, vec3(0.008, 0.022, 0.058), 0.72);
	vec3 sapphire_halo = mix(outer_color.rgb, arm_color.rgb * 0.34, 0.48);
	sapphire_halo = mix(sapphire_halo, vec3(0.03, 0.12, 0.28), 0.35);

	vec3 arm_sapphire = mix(arm_color.rgb, vec3(0.10, 0.34, 0.68), 0.32);
	vec3 arm_aqua = mix(arm_color.rgb, vec3(0.09, 0.58, 0.62), 0.64);
	vec3 bridge_rose = mix(mix(arm_sapphire, core_color.rgb, 0.42), vec3(0.56, 0.22, 0.30), 0.58);
	vec3 core_rose_amber = mix(core_color.rgb, vec3(0.92, 0.49, 0.36), 0.42);
	vec3 core_pearl = mix(core_color.rgb, vec3(0.98, 0.80, 0.64), 0.48);

	// Velvet deep-sapphire backdrop with silky galactic haze
	vec3 col = mix(deep_space, sapphire_halo, outer_env * (0.52 + 0.30 * silk_a));

	// Sapphire arms + luminous aqua-teal silk ribbons
	col = mix(col, arm_sapphire, clamp(main_arm * 0.68, 0.0, 0.76));
	col += arm_aqua * (aqua_ridge * 0.28 + main_arm * 0.09 * (0.65 + 0.35 * silk_b));

	// Dusty-rose veil bridges cool teal arms into warm rose-amber core without muddy hues
	col = mix(col, bridge_rose, clamp(rose_env * 0.48, 0.0, 0.54));
	col *= 1.0 - dust * 0.26;

	// Soft rose-amber inner glow + gentle pearlescent nucleus
	col += core_rose_amber * (core_outer * 0.54);
	col += core_pearl * (core_inner * 0.34);

	// Soft dual-layer twinkling stars, gently attenuated over the brightest core
	float star_mask = mix(0.32, 1.0, smoothstep(0.05, 0.62, r));
	vec3 stars = star_layer(v_uv, 52.0, 0.84, 0.10, 0.24, TIME, 1.35) * 0.28;
	stars += star_layer(v_uv + vec2(0.37, 0.61), 23.0, 0.90, 0.09, 0.22, TIME, 1.95) * 0.44;
	col += stars * star_mask;

	// Smooth C1 shoulder roll-off keeps highlights strictly below glow_hdr_threshold (1.34)
	// Asymptote: 0.68 + 1.0 / 1.90 ~= 1.206 for Forward Mobile / ACES (exposure 0.88)
	vec3 knee = vec3(0.68);
	vec3 over = max(col - knee, vec3(0.0));
	col = min(col, knee) + (over / (vec3(1.0) + over * 1.90));

	// Subtle static screen-space dither prevents 8-bit dark-sapphire gradient banding
	float dither = (hash21(FRAGCOORD.xy) - 0.5) * 0.0012;
	col = max(col + vec3(dither), vec3(0.0));

	ALBEDO = col;
}
