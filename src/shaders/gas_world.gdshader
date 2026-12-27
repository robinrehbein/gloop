shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// A giant of clouds: belts by latitude, frayed at their edges, with one great storm.
uniform vec3 seed = vec3(0.0);
uniform vec3 dark_color : source_color = vec3(0.45, 0.26, 0.16);
uniform vec3 mid_color : source_color = vec3(0.80, 0.56, 0.34);
uniform vec3 light_color : source_color = vec3(0.95, 0.86, 0.70);
uniform vec3 storm_color : source_color = vec3(0.80, 0.32, 0.18);
uniform float belts : hint_range(2.0, 20.0) = 9.0;
uniform float contrast : hint_range(0.0, 1.0) = 0.8;
uniform float storm : hint_range(0.0, 0.6) = 0.24;
// Shadow of the ring: its axis in the world, inner and outer edge in planet radii. 0 is none.
uniform vec3 ring_axis = vec3(0.0, 1.0, 0.0);
uniform vec2 ring_reach = vec2(0.0);
// Way to the sun, or zero if the sun stands in the middle of the world.
uniform vec3 sun_way = vec3(0.0);

varying vec3 v_dir;
varying vec3 v_world;
varying flat vec3 v_mid;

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
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_mid = MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec3 d = normalize(v_dir);
	float turn = TIME * 0.035;
	vec3 q = vec3(d.x * cos(turn) - d.z * sin(turn), d.y, d.x * sin(turn) + d.z * cos(turn));

	// The storm pushes the belts around itself.
	vec3 eye = normalize(vec3(sin(seed.x), -0.36, cos(seed.x)));
	vec3 east = normalize(cross(vec3(0.0, 1.0, 0.0), eye));
	vec3 north = cross(eye, east);
	vec2 off = vec2(dot(q, east) * 0.58, dot(q, north));
	float away = dot(q, eye) > 0.0 ? length(off) / max(storm, 0.001) : 9.0;
	float push = exp(-away * away * 0.8) * off.y * 0.85 * smoothstep(0.0, 0.3, dot(q, eye));

	float swirl = noise3(q * vec3(5.0, 13.0, 5.0) + seed);
	float curl = noise3(q * vec3(13.0, 30.0, 13.0) + seed + swirl * 2.4);
	float lat = d.y - push + ((swirl - 0.5) * 0.075 + (curl - 0.5) * 0.030) * (0.4 + contrast * 0.6);
	float wide = noise3(vec3(lat * belts, seed.y, seed.z));
	float thin = noise3(vec3(lat * belts * 3.3, seed.z, seed.x));
	float tone = clamp(0.5 + ((wide - 0.5) * 1.7 + (thin - 0.5) * 0.6 + (curl - 0.5) * 0.24) * contrast, 0.0, 1.0);
	vec3 col = mix(dark_color, mid_color, smoothstep(0.05, 0.48, tone));
	col = mix(col, light_color, smoothstep(0.50, 0.92, tone));

	float wind = away * 5.5;
	vec2 arm = vec2(off.x * cos(wind) - off.y * sin(wind), off.x * sin(wind) + off.y * cos(wind)) / max(storm, 0.001);
	float spin = noise3(vec3(arm * vec2(2.2, 7.0), seed.y));
	vec3 heart = mix(storm_color, light_color, smoothstep(0.35, 0.85, spin) * 0.6);
	heart = mix(heart, dark_color, smoothstep(0.60, 0.15, spin) * 0.35);
	col = mix(col, light_color, (1.0 - smoothstep(0.62, 0.86, away)) * step(0.001, storm) * 0.8);
	col = mix(col, heart, (1.0 - smoothstep(0.46, 0.60, away)) * step(0.001, storm));
	col = mix(col, dark_color * 0.85, smoothstep(0.72, 1.0, abs(d.y)) * 0.55);

	vec3 sun = length(sun_way) > 0.1 ? normalize(sun_way) : normalize(-v_mid + vec3(0.0, 0.001, 0.0));
	float shade = 1.0;
	if (ring_reach.y > 0.0) {
		float up = dot(v_world - v_mid, ring_axis);
		float slope = dot(sun, ring_axis);
		float far = -up / (abs(slope) < 0.02 ? 0.02 : slope);
		vec3 hit = v_world - v_mid + sun * far;
		float r = length(hit) / length(v_world - v_mid);
		shade -= 0.55 * step(0.0, far) * smoothstep(ring_reach.x - 0.03, ring_reach.x + 0.05, r) * (1.0 - smoothstep(ring_reach.y - 0.06, ring_reach.y + 0.03, r));
	}
	ALBEDO = col * shade;
	EMISSION = col * 0.05 * shade;
	ROUGHNESS = 0.78;
	SPECULAR = 0.15;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION += light_color * pow(edge, 4.0) * 0.10 * clamp(dot(normalize(v_world - v_mid), sun) + 0.35, 0.0, 1.0);
}
