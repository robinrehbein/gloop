shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The first fire: droplet-shaped tongues of light on a camera-facing quad.
uniform vec3 heart_color : source_color = vec3(1.0, 0.90, 0.62);
uniform vec3 amber_color : source_color = vec3(1.0, 0.56, 0.16);
uniform vec3 edge_color : source_color = vec3(0.92, 0.22, 0.10);
uniform float strength = 1.0;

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

// 1 in the middle of a droplet standing on y = 0, 0 on its outline.
float tongue(vec2 p, float width, float tall) {
	float y = clamp(p.y / tall, 0.0, 1.0);
	float w = width * pow(y + 0.02, 0.38) * pow(1.0 - y, 0.85) * 1.7;
	return (1.0 - abs(p.x) / max(w, 0.001)) * step(0.0, p.y) * step(p.y, tall);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float rise = TIME * 1.5;
	float bend = noise2(vec2(p.x * 1.6, p.y * 2.4 - rise)) - 0.5;
	p.x += bend * p.y * 0.85;
	float lick = 0.07 * sin(TIME * 7.3) + 0.05 * sin(TIME * 11.9);
	float body = tongue(p, 0.46, 0.86 + lick);
	body = max(body, tongue(p - vec2(0.27, 0.02), 0.22, 0.52 - lick));
	body = max(body, tongue(p + vec2(0.29, -0.02), 0.20, 0.46 + lick * 0.8));
	float grain = noise2(vec2(p.x * 5.0, p.y * 4.0 - rise * 1.7));
	float heat = clamp(body * 1.15 - p.y * 0.30 + (grain - 0.5) * 0.45, 0.0, 1.0) * step(0.001, body);
	vec3 col = mix(edge_color, amber_color, smoothstep(0.05, 0.38, heat));
	col = mix(col, heart_color, smoothstep(0.42, 0.86, heat));
	ALBEDO = col * smoothstep(0.0, 0.20, heat) * smoothstep(0.0, 0.05, p.y) * strength;
}
