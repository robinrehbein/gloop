shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// The boiling skin of a sun: bright cells between darker seams, a few spots, and a rim that melts
// into the glow around it.
uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.78, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.62, 0.24, 1.0);
uniform float glow_strength = 1.28;

varying vec3 v_dir;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

void vertex() {
	v_dir = VERTEX;
}

void fragment() {
	vec3 d = normalize(v_dir);
	float t = TIME * 0.10;
	vec3 p = d * 2.6 + 30.0;
	vec3 bend = vec3(noise3(p + t), noise3(p.yzx + 5.0 - t), noise3(p.zxy + 9.0 + t)) - 0.5;
	float flow = noise3(p * 1.3 + bend * 2.6 - t);
	// Seams lie where the noise crosses its middle.
	float seam = abs(noise3(p * 2.2 + bend * 2.4 + vec3(0.0, t * 2.0, 0.0)) * 2.0 - 1.0);
	float heat = clamp(flow * 0.75 + smoothstep(0.0, 0.75, seam) * 0.45, 0.0, 1.0);
	float ndv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec3 warm = mix(rim_color.rgb, core_color.rgb, 0.22);
	vec3 col = mix(mix(rim_color.rgb, warm, 0.35), warm, smoothstep(0.15, 0.50, heat));
	col = mix(col, core_color.rgb, smoothstep(0.42, 0.95, heat));
	// Straight on one looks deeper into the heat; at the rim the sun has the colour of its glow.
	col = mix(warm, col, smoothstep(0.05, 0.55, ndv));
	ALBEDO = col * glow_strength * mix(1.0, 1.12, ndv);
}
