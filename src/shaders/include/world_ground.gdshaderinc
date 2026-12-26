// Shared ground knowledge, so sea, soil and meadow agree about shores, colours and bare spots.
// shore_map   R height above the water, G metres to the shore (sea positive)
// ground_map  rgb meadow colour, a how much grows here
uniform sampler2D shore_map : filter_linear, repeat_disable;
uniform sampler2D ground_map : source_color, filter_linear, repeat_disable;
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;
uniform float map_half = 0.0;
uniform vec2 map_center = vec2(0.0);
// 1: under water the alpha of ground_map tells open sea from rivers and ponds.
uniform float surf_map = 0.0;
// Rollers only break outside this distance from the centre; lagoons and ponds stay calm.
uniform float surf_from = 0.0;

vec2 map_uv(vec2 p) {
	return (p - map_center) / (2.0 * map_half) + 0.5;
}

// Bare earth between the grass, 0..1.
float bare_spots(vec2 p) {
	float n = textureLod(ground_noise, p * 0.013, 0.0).r * 0.50 + textureLod(ground_noise, p * 0.067 + 0.37, 0.0).r * 0.32 + textureLod(ground_noise, p * 0.23 + 0.11, 0.0).a * 0.18;
	return smoothstep(0.665, 0.78, n);
}

// Broad drift between lush and sun-bleached grass.
vec3 meadow_color(vec2 p, vec3 tint) {
	float broad = textureLod(ground_noise, p * 0.0083 + 0.11, 0.0).r;
	float mid = textureLod(ground_noise, p * 0.031 + 0.53, 0.0).r;
	vec3 col = mix(tint * vec3(0.72, 0.86, 0.86), tint * vec3(1.42, 1.17, 0.72), smoothstep(0.30, 0.74, broad * 0.65 + mid * 0.35));
	return col * mix(0.84, 1.14, mid);
}

// Height of the run-up at this stretch of shore: long swells that arrive out of step.
float swash(vec2 p, float time) {
	float phase = textureLod(ground_noise, p * 0.0042 + 0.7, 0.0).r * 16.0;
	float a = sin(time * 0.62 + phase);
	float b = sin(time * 0.41 + phase * 1.7 + 1.3);
	return (a * 0.65 + b * 0.35) * 0.045;
}
