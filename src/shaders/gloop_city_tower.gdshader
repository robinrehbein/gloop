shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Grown droplet architecture. The mesh carries everything per tower:
// COLOR.rgb tint, COLOR.a share of lit windows, UV window grid,
// UV2.x seed, UV2.y height 0..1 (values above 1.5 mark a lamp).
uniform vec4 accent : source_color = vec4(0.24, 0.90, 0.82, 1.0);
uniform vec3 window_color : source_color = vec3(1.0, 0.60, 0.22);
uniform float window_glow = 1.35;
uniform float lamp_glow = 0.85;

varying vec3 v_obj;

float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	float h = UV2.y;
	float lamp = step(1.5, h);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);

	// Shell: darker foot, growth rings, faction colour only in the drawn-out tip.
	float rings = 0.5 + 0.5 * sin(v_obj.y * 46.0 + sin(v_obj.x * 9.0 + v_obj.z * 7.0) * 1.4);
	vec3 shell = COLOR.rgb * mix(0.70, 1.30, smoothstep(0.0, 0.55, h)) * mix(0.90, 1.05, rings);
	float tip = smoothstep(0.74, 0.92, h);
	shell = mix(shell, accent.rgb * 0.72, tip);

	// Windows: small upright droplets, only some of them lit.
	vec2 cell = floor(UV);
	vec2 f = fract(UV) - vec2(0.5, 0.44);
	f.x *= 1.0 + max(f.y, 0.0) * 1.8;
	float d = length(f * vec2(1.0, 0.82));
	float aa = max(fwidth(d), 0.02);
	float win = 1.0 - smoothstep(0.24 - aa, 0.24 + aa, d);
	win *= step(0.10, h) * (1.0 - step(0.74, h)) * step(0.001, COLOR.a);
	// Far away single windows would only flicker, so they melt into a warm shimmer.
	float far = smoothstep(0.45, 1.10, fwidth(UV.y));
	float lit = step(hash21(cell + UV2.x * 17.0 + 3.0), COLOR.a);
	lit = mix(lit, COLOR.a, far);
	win = mix(win, 0.20 * step(0.10, h) * (1.0 - step(0.74, h)) * step(0.001, COLOR.a), far);
	shell = mix(shell, vec3(0.015, 0.045, 0.06), win * (1.0 - lit) * 0.75);

	ALBEDO = mix(mix(shell, window_color * 0.5, win * lit), COLOR.rgb * 0.6, lamp);
	EMISSION = (window_color * window_glow * win * lit
		+ accent.rgb * (tip * 0.20 + fres * 0.10)) * (1.0 - lamp)
		+ COLOR.rgb * lamp_glow * lamp;
	ROUGHNESS = mix(0.62, 0.30, win);
	SPECULAR = 0.32;
}
