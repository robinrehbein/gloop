shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// The dark ocean before life: ink-black swell that only shows where light touches it.
uniform vec3 ink_color : source_color = vec3(0.012, 0.070, 0.090);
uniform vec3 horizon_color : source_color = vec3(0.020, 0.085, 0.110);
// Matches the abyss dome, so the ceiling melts into it.
uniform vec3 under_color : source_color = vec3(0.030, 0.200, 0.235);
uniform vec3 light_color : source_color = vec3(1.0, 0.68, 0.30);
uniform vec3 glow_color : source_color = vec3(0.16, 0.78, 0.76);
// Light that mirrors in the water, in world space; w is its strength.
uniform vec4 source_a = vec4(0.0, 7.0, -5.0, 1.0);
uniform vec4 source_b = vec4(0.0, 3.0, -5.0, 0.0);
uniform vec2 impact = vec2(0.0, -5.0);
// Seconds since the drop broke the surface, negative before.
uniform float impact_age = -1.0;

varying vec3 v_world;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

float rings(float d) {
	if (impact_age < 0.0) {
		return 0.0;
	}
	float front = impact_age * 3.4;
	float env = smoothstep(front + 0.35, front - 0.25, d) * exp(-max(front - d, 0.0) * 0.42) * exp(-impact_age * 0.42);
	return sin((d - front) * 5.2) * env / (0.8 + d * 0.30);
}

float height(vec2 p) {
	float h = noise2(p * 0.55 + TIME * vec2(0.16, 0.10)) * 0.55;
	h += noise2(p * 1.5 - TIME * vec2(0.14, 0.22)) * 0.20;
	h += noise2(p * 3.9 + TIME * vec2(0.30, -0.12)) * 0.06;
	return h * 0.42 + rings(length(p - impact)) * 0.30;
}

float mirror(vec3 refl, vec4 src) {
	float c = max(dot(refl, normalize(src.xyz - v_world)), 0.0);
	return (pow(c, 220.0) * 2.4 + pow(c, 26.0) * 0.30) * src.w;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float dist = length(v_world - CAMERA_POSITION_WORLD);
	float e = 0.05 + dist * 0.006;
	float h = height(p);
	float calm = 1.0 / (1.0 + dist * 0.045);
	vec3 n = normalize(vec3((h - height(p + vec2(e, 0.0))) / e * calm, 1.0, (h - height(p + vec2(0.0, e))) / e * calm));
	vec3 view = normalize(v_world - CAMERA_POSITION_WORLD);
	float away = length(p - impact);
	vec3 col;
	if (CAMERA_POSITION_WORLD.y > v_world.y) {
		vec3 refl = reflect(view, n);
		refl.y = abs(refl.y);
		float fres = pow(1.0 - clamp(dot(-view, n), 0.0, 1.0), 4.0);
		col = mix(ink_color, horizon_color, clamp(fres * 0.9 + 0.05, 0.0, 1.0));
		col += light_color * (mirror(refl, source_a) + mirror(refl, source_b));
		// Broken path of light on the swell between viewer and source.
		float lane = (p.x - source_a.x) / (0.35 + max(CAMERA_POSITION_WORLD.z - p.y, 0.0) * 0.085);
		float flecks = smoothstep(0.50, 0.86, noise2(p * vec2(0.9, 3.2) + TIME * vec2(0.25, 0.7)));
		col += light_color * exp(-lane * lane) * flecks * source_a.w * 0.60 * exp(-max(source_a.z - p.y, 0.0) * 0.06);
		if (impact_age >= 0.0) {
			// Light spreading under the surface after the drop has gone in.
			float bloom = exp(-away * 0.55) * smoothstep(0.0, 0.5, impact_age) * (0.75 + 0.6 * h);
			col += mix(glow_color, light_color, exp(-away * 0.9)) * bloom * 0.85;
			col += light_color * max(rings(away), 0.0) * 0.55;
		}
		col = mix(col, horizon_color, smoothstep(10.0, 90.0, dist));
	} else {
		// Seen from below: a shimmering ceiling, brightest where the light came in.
		float web = 1.0 - abs(noise2(p * 1.3 + n.xz * 2.5 + TIME * 0.25) * 2.0 - 1.0);
		float open = exp(-away * 0.24);
		col = mix(ink_color * 1.2, glow_color * 0.55, open * (0.35 + 0.65 * web * web));
		col += light_color * exp(-away * 0.75) * (0.35 + 0.65 * web) * 0.75;
		col = mix(col, under_color, smoothstep(5.0, 30.0, dist));
	}
	ALBEDO = col;
}
