shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert_wrap, specular_disabled, shadows_disabled;

// Rounded cloud banks with open sky between them, lit by the sun of the scene.
uniform vec3 cloud_color : source_color = vec3(1.0, 0.99, 0.96);
uniform float cover : hint_range(0.0, 1.0) = 0.30;
uniform float strength : hint_range(0.0, 1.0) = 0.86;
// How far the clouds part where the player looks straight down, so cities stay readable.
uniform float open_middle : hint_range(0.0, 1.0) = 0.0;
// Light the clouds scatter themselves: keeps them white under a warm sun.
uniform vec3 scatter : source_color = vec3(0.0);
uniform float drift_speed = 0.006;

varying vec3 v_dir;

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
		mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z);
}

// How much of a pattern is left when its waves get as small as the pixels of the screen.
float kept(float waves, float step_size) {
	return 1.0 - smoothstep(0.10, 0.42, waves * step_size);
}

void vertex() {
	v_dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(v_dir);
	float t = TIME * drift_speed;
	// Fields of cloud lie in belts, so whole seas stay open.
	float belts = vnoise3(vec3(d.x * 1.5 + t, d.y * 3.2, d.z * 1.5) + 11.0);
	vec3 p = vec3(d.x * 4.6, d.y * 7.2, d.z * 4.6) + vec3(t * 4.0, 0.0, -t * 3.0);
	float big = vnoise3(p);
	float pixel = length(fwidth(d)) * 0.7;
	float puffs = mix(0.56, 1.0 - abs(vnoise3(p * 2.3 + big * 1.2) * 2.0 - 1.0), kept(12.0, pixel));
	float small = mix(0.5, vnoise3(p * 5.4 + 7.0), kept(29.0, pixel));
	float mass = big * 0.52 + puffs * 0.28 + small * 0.20 + (belts - 0.5) * 0.55;
	float edge = 1.0 - cover;
	float body = smoothstep(edge, edge + 0.11, mass);
	float thick = smoothstep(edge + 0.04, edge + 0.34, mass);

	// Towards the rim the layer would pile up into a white ring.
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	ALBEDO = cloud_color * mix(0.80, 1.0, thick);
	EMISSION = scatter * mix(0.7, 1.0, thick);
	ROUGHNESS = 1.0;
	ALPHA = body * mix(0.62, 1.0, thick) * strength * smoothstep(0.10, 0.48, facing)
		* (1.0 - open_middle * smoothstep(0.62, 0.86, facing));
}
