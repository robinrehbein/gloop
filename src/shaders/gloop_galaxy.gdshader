shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// The Gloop galaxy: a spilled droplet of light. Glowing veins run out of the
// first light at the centre and feed dark lagoons; there are no spiral arms.
uniform vec2 plane_size = vec2(360.0, 210.0);
uniform float brightness = 1.0;
uniform vec3 deep_color : source_color = vec3(0.035, 0.150, 0.215);
uniform vec3 pool_color : source_color = vec3(0.070, 0.420, 0.440);
uniform vec3 vein_color : source_color = vec3(0.340, 0.930, 0.820);
uniform vec3 core_color : source_color = vec3(1.000, 0.660, 0.300);
uniform vec3 far_color : source_color = vec3(0.560, 0.240, 0.420);

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

float ridge(float n) {
	return 1.0 - abs(n * 2.0 - 1.0);
}

float stars(vec2 p, float density) {
	vec2 cell = floor(p);
	float seed = hash2(cell);
	vec2 at = vec2(hash2(cell + 7.3), hash2(cell + 19.1)) * 0.7 + 0.15;
	float d = length(fract(p) - at);
	return step(1.0 - density, seed) * (1.0 - smoothstep(0.02, 0.11, d));
}

void fragment() {
	vec2 p = (UV - 0.5) * plane_size / (plane_size.y * 0.5);

	// Droplet outline: round body, drawn out to a tip towards the upper right.
	vec2 axis = normalize(vec2(0.84, -0.54));
	float along = dot(p, axis);
	float across = dot(p, vec2(-axis.y, axis.x));
	float taper = mix(1.0, 0.34, smoothstep(0.0, 1.45, along));
	float body = length(vec2(along * mix(1.0, 0.66, step(0.0, along)), across / taper));

	vec2 warp = vec2(noise2(p * 1.7 + 3.1), noise2(p * 1.7 + 17.4)) - 0.5;
	vec2 q = p + warp * 0.62;
	float cloud = noise2(q * 2.4) * 0.55 + noise2(q * 5.1 + 9.0) * 0.30 + noise2(q * 11.0) * 0.15;
	float edge = body + (cloud - 0.5) * 0.42;
	float mask = 1.0 - smoothstep(0.42, 1.02, edge);

	float big = pow(ridge(noise2(q * 2.1 + 5.0)), 9.0);
	float fine = pow(ridge(noise2(q * 5.6 + 21.0)), 11.0);
	float core = exp(-dot(p, p) * 26.0);
	float veins = (big + fine * 0.45) * mask * (0.35 + 0.65 * exp(-body * 1.6));

	vec3 col = mix(deep_color, pool_color, smoothstep(0.38, 0.72, cloud));
	col = mix(col, far_color, smoothstep(0.45, 0.95, edge) * smoothstep(0.42, 0.66, cloud) * 0.55);
	col *= mask;
	col += mix(vein_color, core_color, exp(-body * 5.5)) * veins * 0.40;
	col += core_color * core * 0.26;

	float dust = stars(p * 74.0, 0.16) * 0.50 + stars(p * 130.0 + 4.0, 0.22) * 0.30;
	col += mix(vec3(0.72, 0.94, 1.0), vec3(1.0, 0.84, 0.62), hash2(floor(p * 74.0) + 2.0)) * dust * (0.25 + mask);

	ALBEDO = col * brightness;
	ALPHA = clamp(mask * 0.92 + veins + core + dust * 0.5, 0.0, 1.0);
}
