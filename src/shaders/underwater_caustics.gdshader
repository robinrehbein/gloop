shader_type spatial;
render_mode unshaded, cull_disabled;

// Repeats the pattern on a larger floor without stretching it.
uniform float uv_scale = 1.0;
uniform vec4 deep_color : source_color = vec4(0.04, 0.21, 0.39, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.09, 0.48, 0.62, 1.0);
uniform vec4 caustic_color : source_color = vec4(0.44, 0.92, 0.88, 1.0);
uniform vec4 bokeh_color : source_color = vec4(0.76, 0.95, 0.86, 1.0);
uniform float time_scale : hint_range(0.1, 3.0) = 0.55;
uniform float density : hint_range(1.0, 20.0) = 8.0;

varying vec2 v_uv;

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Silky, loop-free domain-warped underwater caustic filament web
// Translation-invariant and strictly bounded in [-1.5, 3.0] with zero straight Voronoi edges
float caustic_ribbon(vec2 p, float t) {
	// Match previous Voronoi cell scale (~8 cells across UV at density = 8.0)
	vec2 q = p * 6.8;

	// Stage 1: broad cross-coupled sine/cosine swell warping cells into flowing liquid arcs
	vec2 warp1 = vec2(
		sin(q.y * 0.38 + t * 0.52 + cos(q.x * 0.29 - t * 0.37)),
		cos(q.x * 0.36 - t * 0.46 + sin(q.y * 0.31 + t * 0.41))
	);
	q += warp1 * 1.65;

	// Stage 2: rotated finer curl warping segments into soft shallow-reef sunbeam ripples
	vec2 qr = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * q;
	vec2 warp2 = vec2(
		sin(qr.y * 0.72 - t * 0.71 + 1.1),
		cos(qr.x * 0.68 + t * 0.63 - 0.8)
	);
	q += warp2 * 0.48;

	// Three 120-deg wave vectors (sum = 0) and balanced drifting phases (sum = 0)
	// guarantee smooth closed cellular filaments with bright 3-way junctions everywhere
	float ph1 = t * 0.42;
	float ph2 = -t * 0.31;
	float ph3 = -(ph1 + ph2);

	float a = q.x + ph1;
	float b = dot(q, vec2(-0.5, 0.8660254)) + ph2;
	float c = dot(q, vec2(-0.5, -0.8660254)) + ph3;
	float field = cos(a) + cos(b) + cos(c);

	// Dual smoothstep profile: soft glowing aura + crisp silky filament core (edge0 < edge1 for GLES 3.0)
	float halo = 1.0 - smoothstep(-1.35, 0.05, field);
	float core = 1.0 - smoothstep(-1.48, -0.60, field);
	return halo * 0.34 + core * 0.66;
}

// Soft drifting bokeh orbs for underwater depth atmosphere
float bokeh_layer(vec2 uv, float scale, vec2 drift, float t) {
	vec2 p = uv * scale + drift * t;
	vec2 id = floor(p);
	vec2 gv = fract(p) - 0.5;
	vec2 rnd = hash22(id);
	vec2 offset = (rnd - 0.5) * 0.52 + vec2(sin(t * 0.55 + rnd.x * 6.2831), cos(t * 0.48 + rnd.y * 6.2831)) * 0.11;
	float radius = mix(0.09, 0.22, rnd.x);
	float d = length(gv - offset);
	float orb = 1.0 - smoothstep(radius * 0.22, radius, d);
	float shimmer = 0.60 + 0.40 * sin(t * 1.25 + rnd.y * 6.2831);
	return orb * shimmer * step(0.46, rnd.y);
}

void vertex() {
	v_uv = (UV - 0.5) * uv_scale + 0.5;
}

void fragment() {
	float t = TIME * time_scale;

	// Dreamy luminous turquoise-sapphire gradient fading softly toward deeper edges
	vec2 centered = (v_uv - 0.5) * 2.0;
	float r2 = dot(centered, centered);
	float radial = clamp(1.0 - r2 * 0.36, 0.14, 1.0);
	float edge_fade = 1.0 - smoothstep(0.18, 1.35, sqrt(r2));
	float depth_grad = clamp(radial * 0.72 + (1.0 - v_uv.y) * 0.24, 0.0, 1.0);
	vec3 deep_floor = max(deep_color.rgb, vec3(0.03, 0.16, 0.32));
	vec3 bg = mix(deep_floor, shallow_color.rgb, smoothstep(0.0, 1.0, depth_grad));

	// Gentle UV refraction warp for organic sunlit liquid sway across the whole floor
	vec2 warp = vec2(
		sin(v_uv.y * 7.5 + t * 0.72) * 0.016 + cos(v_uv.x * 6.2 - t * 0.54) * 0.011,
		cos(v_uv.x * 7.0 + t * 0.64) * 0.016 + sin(v_uv.y * 5.8 - t * 0.48) * 0.011
	);
	vec2 uvw = v_uv + warp;

	// Dual-scale counter-drifting caustic webs + subtle chromatic emerald refraction offset
	vec2 p1 = uvw * density + vec2(t * 0.08, -t * 0.06);
	vec2 p2 = mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82)) * (uvw * (density * 1.46)) + vec2(-t * 0.07, t * 0.09);
	float c1 = caustic_ribbon(p1, t * 0.72);
	float c1_em = caustic_ribbon(p1 + vec2(0.022, -0.015), t * 0.72);
	float c2 = caustic_ribbon(p2, -t * 0.94 + 2.1);

	// Broad harmonic sunbeam swell (smoothstep avoids expensive pow)
	float wave = sin(p1.x * 1.15 + t * 0.78 + cos(p1.y * 1.05 - t * 0.56))
		* cos(p1.y * 1.25 - t * 0.68 + sin(p1.x * 0.95 + t * 0.49));
	float swell = smoothstep(0.15, 0.95, wave * 0.5 + 0.5);

	// Chromatic aqua-cyan-emerald balance with smooth falloff (exposure-balanced for ACES + bloom 1.34)
	float sunlit_mask = mix(0.26, 1.0, edge_fade * 0.72 + radial * 0.28);
	vec3 tint_aqua = caustic_color.rgb;
	vec3 tint_cyan = mix(caustic_color.rgb, vec3(0.32, 0.86, 0.94), 0.45);
	vec3 tint_emerald = mix(caustic_color.rgb, vec3(0.26, 0.88, 0.70), 0.50);

	float energy = 0.72 + 0.34 * swell;
	vec3 caustic_rgb = tint_cyan * (c1 * 0.54) + tint_emerald * (c1_em * 0.24) + tint_aqua * (c2 * 0.38);
	caustic_rgb += tint_aqua * (swell * 0.14);
	bg += caustic_rgb * energy * 0.31 * sunlit_mask;

	// Soft drifting underwater bokeh depth layers tinted to cohesive aqua-mint
	float b_far = bokeh_layer(v_uv, 9.5, vec2(0.035, -0.055), t);
	float b_mid = bokeh_layer(v_uv + vec2(0.37, 0.19), 5.6, vec2(-0.045, -0.080), t * 1.15);
	vec3 bokeh_tint = mix(bokeh_color.rgb, vec3(0.76, 0.96, 0.92), 0.22);
	bg += bokeh_tint * (b_far * 0.09 + b_mid * 0.13) * sunlit_mask;

	// Smooth highlight roll-off + ceiling so ACES + bloom (threshold 1.34) never clips bright white
	vec3 ceiling = vec3(0.62, 0.84, 0.88);
	bg = bg / (vec3(1.0) + max(bg - vec3(0.45, 0.62, 0.66), vec3(0.0)) * 0.95);
	bg = min(bg, ceiling);

	ALBEDO = bg;
}
