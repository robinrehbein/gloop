shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// The Erstes Leuchten and every drop that falls from it: molten, amber, alive.
// Mesh is a unit sphere. `sag` draws the underside out into a drip, `tip` draws the top into a droplet.
uniform float sag = 0.0;
uniform float tip = 0.0;
uniform float ripple = 0.03;
uniform float energy = 1.0;
uniform vec3 heart_color : source_color = vec3(1.0, 0.93, 0.74);
uniform vec3 amber_color : source_color = vec3(1.0, 0.66, 0.24);
uniform vec3 edge_color : source_color = vec3(0.86, 0.32, 0.20);

varying vec3 v_pos;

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

vec3 skin(vec3 d) {
	float down = acos(clamp(-d.y, -1.0, 1.0));
	float up = acos(clamp(d.y, -1.0, 1.0));
	float r = 1.0 + sag * exp(-down * down * 9.0) + tip * exp(-2.9 * sqrt(up * up + 0.008));
	r += ripple * (sin(d.x * 3.1 + TIME * 1.3) * sin(d.y * 2.7 - TIME * 1.1) + 0.6 * sin(d.z * 3.7 + d.x * 2.0 + TIME * 0.9));
	return d * r;
}

void vertex() {
	vec3 d = normalize(VERTEX);
	vec3 ref = abs(d.y) < 0.92 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 ta = normalize(cross(ref, d));
	vec3 tb = cross(d, ta);
	vec3 p0 = skin(d);
	vec3 n = cross(skin(normalize(d + ta * 0.03)) - p0, skin(normalize(d + tb * 0.03)) - p0);
	NORMAL = normalize(n) * (dot(n, d) < 0.0 ? -1.0 : 1.0);
	VERTEX = p0;
	v_pos = p0;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 flow = v_pos * 1.9 + vec3(0.0, TIME * 0.35, 0.0);
	float n = noise3(flow + noise3(flow * 1.7 + 8.0) * 1.4);
	float vein = 1.0 - smoothstep(0.0, 0.10, abs(n - 0.5));
	vec3 col = mix(edge_color, amber_color, smoothstep(0.0, 0.55, facing));
	col = mix(col, heart_color, smoothstep(0.45, 1.0, facing) * (0.55 + 0.45 * n));
	col += amber_color * vein * 0.22;
	ALBEDO = col * energy;
}
