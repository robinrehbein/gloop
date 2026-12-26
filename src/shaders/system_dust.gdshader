shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Thin dust in the plane of the planets, lit by the sun and combed into rings.
uniform vec3 warm_color : source_color = vec3(1.0, 0.56, 0.24);
uniform vec3 cool_color : source_color = vec3(0.16, 0.46, 0.62);
uniform float reach = 34.0;

varying vec3 v_at;

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_at = VERTEX;
}

void fragment() {
	float r = length(v_at.xz);
	// Winding the lookup with the distance draws the dust out along the orbits.
	float turn = r * 0.16 - TIME * 0.01;
	vec2 wound = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * v_at.xz;
	float cloud = noise2(wound * 0.16) * 0.65 + noise2(wound * 0.46 + 9.0) * 0.35;
	float bands = 0.75 + 0.25 * sin(r * 1.9 + cloud * 5.0);
	float share = clamp(r / reach, 0.0, 1.0);
	float dust = smoothstep(0.28, 0.85, cloud) * bands * (1.0 - smoothstep(0.55, 1.0, share));
	ALBEDO = mix(warm_color, cool_color, smoothstep(0.10, 0.55, share));
	ALPHA = dust * mix(0.42, 0.24, share);
}
