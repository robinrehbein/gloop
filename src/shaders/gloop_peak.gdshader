shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Toy mountains on a ball around the origin: layered rock, scree at the foot, snow by real altitude.
uniform float globe_radius = 10.5;
uniform vec3 rock_color : source_color = vec3(0.62, 0.54, 0.48);
uniform vec3 dark_color : source_color = vec3(0.29, 0.26, 0.29);
uniform vec3 foot_color : source_color = vec3(0.46, 0.42, 0.44);
uniform vec3 snow_color : source_color = vec3(0.88, 0.86, 0.80);

varying vec3 v_world;
varying vec3 v_up;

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
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float high = length(v_world) - globe_radius;
	float flat_part = dot(normalize(v_up), normalize(v_world));
	float broad = noise3(v_world * 4.5 + 50.0);
	float fine = noise3(v_world * 15.0 + 20.0);
	// Hollows (COLOR.r low) stay dark, ridges catch the light.
	float layer = noise3(vec3(high * 26.0 + broad * 3.0, broad * 2.0, 3.0));
	vec3 rock = mix(dark_color, rock_color, clamp(COLOR.r * 0.85 + (layer - 0.5) * 0.55 + (fine - 0.5) * 0.35, 0.0, 1.0));
	vec3 col = mix(foot_color * mix(0.80, 1.10, fine), rock, smoothstep(0.05, 0.34, COLOR.g + (broad - 0.5) * 0.12));
	float snow = smoothstep(0.76, 0.86, high + (broad - 0.5) * 0.26 + (fine - 0.5) * 0.12 + (flat_part - 0.62) * 0.34 + (COLOR.r - 0.5) * 0.24);
	ALBEDO = mix(col, snow_color * mix(0.90, 1.04, fine), snow);
	ROUGHNESS = mix(0.92, 0.70, snow);
	SPECULAR = 0.2;
}
