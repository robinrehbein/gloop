shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Ice and dust around a giant, on one flat ring. The planet throws its shadow across it.
uniform vec3 seed = vec3(0.0);
uniform vec3 inner_color : source_color = vec3(0.70, 0.55, 0.40);
uniform vec3 outer_color : source_color = vec3(0.92, 0.84, 0.72);
// Inner and outer edge and the great gap, in planet radii.
uniform vec2 reach = vec2(1.35, 2.2);
uniform float gap = 1.85;
uniform float density : hint_range(0.0, 1.0) = 0.8;
uniform float body = 1.0;
uniform vec3 sun_way = vec3(0.0);

varying vec3 v_at;
varying vec3 v_world;
varying flat vec3 v_mid;

float hash1(float n) {
	return fract(sin(n * 12.9898) * 4375.5453);
}

float noise1(float x) {
	float f = fract(x);
	return mix(hash1(floor(x)), hash1(floor(x) + 1.0), f * f * (3.0 - 2.0 * f));
}

void vertex() {
	v_at = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_mid = MODEL_MATRIX[3].xyz;
}

void fragment() {
	float r = length(v_at.xz) / body;
	float px = max(fwidth(r), 0.0005);
	float t = (r - reach.x) / (reach.y - reach.x);
	// Fine grooves melt into their mean before they become smaller than a pixel.
	float fine = mix(noise1(r * 70.0 + seed.x), 0.5, smoothstep(0.004, 0.014, px));
	float broad = noise1(r * 17.0 + seed.y);
	float a = density * (0.30 + broad * 0.62) * mix(0.72, 1.12, fine);
	a *= smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.93, 1.0, t));
	a *= mix(0.08, 1.0, smoothstep(0.022, 0.034 + px, abs(r - gap)));
	vec3 col = mix(inner_color, outer_color, clamp(t * 0.8 + (broad - 0.5) * 0.5, 0.0, 1.0));

	vec3 sun = length(sun_way) > 0.1 ? normalize(sun_way) : normalize(-v_mid + vec3(0.0, 0.001, 0.0));
	vec3 q = v_world - v_mid;
	float size = length(q) / r;
	float side = length(q - sun * dot(q, sun)) / size;
	float dark = step(dot(q, sun), 0.0) * (1.0 - smoothstep(0.93, 1.03, side));
	ALBEDO = col * mix(0.86, 0.07, dark);
	ALPHA = clamp(a, 0.0, 0.94);
}
