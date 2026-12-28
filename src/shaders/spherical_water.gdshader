shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.10, 0.62, 0.80, 0.94);
uniform vec4 deep_color : source_color = vec4(0.03, 0.22, 0.50, 0.98);
uniform vec4 foam_color : source_color = vec4(0.80, 0.95, 1.0, 0.92);
uniform float wave_speed : hint_range(0.1, 4.0) = 0.85;
uniform float ripple_scale : hint_range(2.0, 32.0) = 14.0;

// Depth below the surface, painted from the same heights as the land: 0 deep, 0.8 waterline.
// Green is how steep the bed is, that is where waves break.
uniform sampler2D sea_bed : filter_linear, repeat_enable, hint_default_black;
uniform float has_bed = 0.0;
uniform vec3 lagoon_color : source_color = vec3(0.16, 0.80, 0.74);
uniform vec3 reef_color : source_color = vec3(0.05, 0.40, 0.42);

varying vec3 v_obj_dir;

// Artifact-free 3D hash (Dave Hoskins) — clean on mobile & desktop GPUs
float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i + vec3(0.0, 0.0, 0.0)), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z
	);
}

// The same noise in w together with its slope in xyz, for the price of one lookup.
vec4 vnoise3_slope(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	vec3 u = f * f * (3.0 - 2.0 * f);
	vec3 du = 6.0 * f * (1.0 - f);
	float a = hash3(i);
	float b = hash3(i + vec3(1.0, 0.0, 0.0));
	float c = hash3(i + vec3(0.0, 1.0, 0.0));
	float e = hash3(i + vec3(1.0, 1.0, 0.0));
	float a2 = hash3(i + vec3(0.0, 0.0, 1.0));
	float b2 = hash3(i + vec3(1.0, 0.0, 1.0));
	float c2 = hash3(i + vec3(0.0, 1.0, 1.0));
	float e2 = hash3(i + vec3(1.0, 1.0, 1.0));
	vec4 row = mix(vec4(a, c, a2, c2), vec4(b, e, b2, e2), u.x);
	vec4 dx = vec4(b, e, b2, e2) - vec4(a, c, a2, c2);
	vec2 col = mix(row.xz, row.yw, u.y);
	vec2 dx2 = mix(dx.xz, dx.yw, u.y);
	vec2 dy2 = row.yw - row.xz;
	return vec4(du * vec3(mix(dx2.x, dx2.y, u.z), mix(dy2.x, dy2.y, u.z), col.y - col.x), mix(col.x, col.y, u.z));
}

void vertex() {
	v_obj_dir = normalize(VERTEX);
}

void fragment() {
	float t = TIME * wave_speed;
	vec3 d = normalize(v_obj_dir);

	// Broad smooth oceanic latitude gradient: deep sapphire poles to luminous cerulean tropics
	float abs_lat = abs(d.y);
	float tropic = 1.0 - smoothstep(0.10, 0.86, abs_lat);
	float polar = smoothstep(0.32, 0.94, abs_lat);
	// Structural basin swell (pole-seamless 3D trig, zero extra noise cost) for trench-to-shelf depth variety
	float basin_wave = sin(d.x * 3.1 + d.z * 2.4 - d.y * 1.9 + sin(d.z * 2.2 - d.x * 1.7) * 0.55);
	float basin_depth = 0.5 + 0.5 * basin_wave;
	float coastal_shelf = 1.0 - smoothstep(0.18, 0.76, basin_depth);

	// Gentle animated latitude current sheen (100% 3D NaN-free & pole-seamless, zero cellular blotches)
	float curr_warp = sin(d.x * 4.5 + d.z * 3.8 + d.y * 5.0 + t * 0.22) * 0.08
		+ sin(d.z * 6.2 - d.x * 4.1 - d.y * 8.5 - t * 0.16) * 0.04;
	float current_band = 0.5 + 0.5 * sin((d.y + curr_warp) * 14.0 + (d.x - d.z) * 1.4 - t * 0.18);
	current_band = smoothstep(0.22, 0.88, current_band);

	// Ultra-fine high-frequency shimmering micro-ripples for subtle specular sun-glint
	float fine_scale_a = ripple_scale * 3.4;
	float fine_scale_b = ripple_scale * 5.8;
	vec3 pa = d * fine_scale_a + vec3(t * 0.28, t * 0.14, -t * 0.22);
	vec3 pb = d * fine_scale_b + vec3(-t * 0.22, t * 0.26, t * 0.19);
	vec4 swell = vnoise3_slope(pa);
	float na = swell.w;
	float nb = vnoise3(pb);
	float micro_wave = na * 0.55 + nb * 0.45;

	// Subtle 3D tangent-projected micro-normal perturbation (zero polar UV pinching)
	vec3 grad_obj = swell.xyz * 0.08;
	vec3 grad_view = (VIEW_MATRIX * (MODEL_MATRIX * vec4(grad_obj, 0.0))).xyz;
	vec3 n_base = normalize(NORMAL);
	vec3 tang_grad = grad_view - dot(grad_view, n_base) * n_base;
	vec3 n_rippled = normalize(n_base - tang_grad * 0.085);
	NORMAL = n_rippled;

	// Smooth sapphire-to-cerulean color blend driven by latitude, basin depth & view Fresnel
	float ndotv = clamp(dot(n_rippled, VIEW), 0.0, 1.0);
	float one_minus = max(1.0 - ndotv, 0.0001);
	float fresnel = pow(one_minus, 2.8);
	float rim_glow = pow(one_minus, 4.0);

	// Deep sapphire poles & trenches -> rich cerulean mid-ocean -> luminous shallow shelves
	vec3 abyss_sapphire = deep_color.rgb * vec3(0.46, 0.56, 0.80);
	vec3 mid_cerulean = mix(deep_color.rgb, shallow_color.rgb, 0.30 + tropic * 0.32 + coastal_shelf * 0.16);
	float depth_mix = clamp(0.46 + tropic * 0.44 + coastal_shelf * 0.14 - polar * 0.22, 0.0, 1.0);
	vec3 water_rgb = mix(abyss_sapphire, mid_cerulean, depth_mix);
	// Softly weave animated latitude current ribbons (subtle, never spotted)
	water_rgb = mix(water_rgb, shallow_color.rgb, current_band * (0.11 + coastal_shelf * 0.06));

	// The sea bed shines through where it is shallow: shelf, lagoon, dark reefs, surf at the beach.
	if (has_bed > 0.0) {
		float lat = acos(clamp(d.y, -1.0, 1.0)) / PI;
		vec2 at = vec2(atan(d.z, d.x) / TAU + 0.5 / 216.0, (lat * 120.0 + 0.5) / 121.0);
		vec2 ground = textureLod(sea_bed, at, 0.0).rg;
		float bed = ground.r;
		// Most of the sea is deep, there the pattern of the shallows is not worked out at all.
		if (bed > 0.18) {
			float patchy = vnoise3(d * 15.0);
			float rise = bed + (patchy - 0.5) * 0.10;
			water_rgb = mix(water_rgb, mix(shallow_color.rgb, lagoon_color, 0.25), smoothstep(0.24, 0.52, rise) * 0.75);
			water_rgb = mix(water_rgb, lagoon_color, smoothstep(0.50, 0.74, rise) * 0.85);
			float reef = smoothstep(0.52, 0.70, vnoise3(d.yzx * 30.0 + sin(d.zxy * 41.0 + patchy * 4.0) * 1.3)) * smoothstep(0.40, 0.55, rise) * (1.0 - smoothstep(0.68, 0.76, rise));
			water_rgb = mix(water_rgb, reef_color, reef * 0.55);
			float roll = 0.5 + 0.5 * sin(bed * 60.0 - t * 1.6 + patchy * 5.0);
			float surf = smoothstep(0.66, 0.78, bed) * smoothstep(0.55, 0.95, roll) * ground.g;
			water_rgb = mix(water_rgb, vec3(0.92, 0.98, 1.0), surf * 0.7);
		}
	}

	// Delicate pearlescent coastal shimmer (soft opal-aqua <-> whisper of pearl-lilac, ACES-safe)
	float pearl_phase = ndotv * 4.2 + micro_wave * 1.4 + current_band * 0.9 - t * 0.12;
	vec3 opal_aqua = mix(shallow_color.rgb, foam_color.rgb, 0.50);
	vec3 opal_pearl = mix(foam_color.rgb, vec3(0.74, 0.66, 0.92), 0.34);
	vec3 pearl_tint = mix(opal_aqua, opal_pearl, 0.5 + 0.5 * sin(pearl_phase));
	float pearl_mask = (0.35 + 0.65 * coastal_shelf)
		* (smoothstep(0.28, 0.84, fresnel) * 0.58 + smoothstep(0.58, 0.88, micro_wave) * current_band * 0.28);
	water_rgb = mix(water_rgb, pearl_tint, clamp(pearl_mask * 0.42, 0.0, 0.36));

	// Silky Fresnel sky reflection across grazing water
	vec3 horizon_cyan = mix(shallow_color.rgb, foam_color.rgb, 0.46);
	water_rgb = mix(water_rgb, horizon_cyan, fresnel * 0.36);

	// Delicate sunlit micro-glint whisper on ripple crests (no bright dots or white-out)
	float glint = smoothstep(0.64, 0.88, micro_wave) * (0.28 + 0.72 * fresnel);
	water_rgb = mix(water_rgb, pearl_tint, glint * 0.09);

	// Soft pearlescent atmospheric rim sheen (linear-calibrated & exposure-safe for ACES 0.88 + bloom 1.34)
	vec3 rim_col = mix(vec3(0.08, 0.48, 0.86), pearl_tint, 0.38);

	// Gentle nadir translucency lets actual submerged coastal shallows peek through shorelines
	float alpha_nadir = min(deep_color.a, shallow_color.a) * 0.94;
	float rough = 0.25 + (0.5 - micro_wave) * 0.06 + (1.0 - tropic) * 0.05;

	ALBEDO = water_rgb;
	ALPHA = mix(alpha_nadir, max(deep_color.a, shallow_color.a), fresnel * 0.78);
	ROUGHNESS = clamp(rough + glint * 0.05 - fresnel * 0.04, 0.22, 0.36);
	METALLIC = 0.02;
	SPECULAR = clamp(0.40 + fresnel * 0.06 - glint * 0.04, 0.36, 0.46);
	EMISSION = rim_col * (rim_glow * 0.15 + pearl_mask * 0.06 + current_band * fresnel * 0.025);
}
