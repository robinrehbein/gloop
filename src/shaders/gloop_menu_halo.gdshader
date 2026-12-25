shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Light spilling from a body of Gloop into the surrounding ink. Used on a camera-facing quad.
uniform vec3 inner_color : source_color = vec3(0.20, 0.72, 0.74);
uniform vec3 outer_color : source_color = vec3(0.05, 0.26, 0.34);
uniform float strength = 1.0;
// Radius of the body relative to the half size of the quad.
uniform float body_radius = 0.42;
uniform float wisps = 1.0;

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

float fbm2(vec2 p) {
	return noise2(p) * 0.55 + noise2(p * 2.1 + 7.0) * 0.28 + noise2(p * 4.3 + 19.0) * 0.17;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float outside = max(r - body_radius, 0.0) / max(1.0 - body_radius, 0.05);
	vec2 q = p * 2.4 + vec2(TIME * 0.018, TIME * 0.040);
	float smoke = fbm2(q + (fbm2(q * 1.3 + 5.0) - 0.5) * 1.8);
	float veil = mix(1.0, smoothstep(0.26, 0.74, smoke) * 1.5, wisps * smoothstep(0.0, 0.35, outside));
	float near = exp(-outside * 9.0);
	float far = exp(-outside * 2.6);
	float edge = 1.0 - smoothstep(0.62, 1.0, r);
	ALBEDO = (inner_color * near * 0.42 + outer_color * far * veil) * strength * edge;
}
