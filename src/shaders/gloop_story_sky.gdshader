shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

// Painted sky for the story chapters that play under open air: gradient, one low sun, brushed clouds.
uniform vec3 top_color : source_color = vec3(0.05, 0.22, 0.34);
uniform vec3 mid_color : source_color = vec3(0.24, 0.50, 0.56);
uniform vec3 low_color : source_color = vec3(0.98, 0.70, 0.44);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.82, 0.62);
uniform vec3 cloud_shade : source_color = vec3(0.30, 0.42, 0.50);
uniform vec3 sun_color : source_color = vec3(1.0, 0.80, 0.50);
uniform vec3 sun_dir = vec3(-0.4, 0.16, -0.9);
uniform float cloud_amount = 0.55;
uniform float star_amount = 0.0;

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

float fbm(vec3 p) {
	return noise3(p) * 0.54 + noise3(p * 2.1 + 7.0) * 0.29 + noise3(p * 4.4 + 19.0) * 0.17;
}

void vertex() {
	v_dir = VERTEX;
}

void fragment() {
	vec3 dir = normalize(v_dir);
	float up = max(dir.y, 0.0);
	vec3 col = mix(low_color, mid_color, smoothstep(0.0, 0.26, up));
	col = mix(col, top_color, smoothstep(0.18, 0.80, up));

	float facing = max(dot(dir, normalize(sun_dir)), 0.0);
	col += sun_color * (pow(facing, 7.0) * 0.26 + pow(facing, 60.0) * 0.40);
	col = mix(col, sun_color * 1.5, smoothstep(0.9975, 0.9985, facing));

	if (star_amount > 0.0) {
		vec3 p = dir * 70.0;
		vec3 cell = floor(p);
		float pick = hash31(cell + 7.0);
		vec3 off = vec3(hash31(cell + 1.0), hash31(cell + 2.0), hash31(cell + 3.0)) * 0.6 + 0.2;
		col += vec3(0.86, 0.96, 1.0) * step(0.94, pick) * (1.0 - smoothstep(0.0, 0.11, length(fract(p) - off))) * star_amount * smoothstep(0.12, 0.45, up);
	}

	// Long clouds, stretched along the horizon and lit from the sun's side.
	vec3 q = vec3(dir.x * 2.2, dir.y * 8.5, dir.z * 2.2) + vec3(TIME * 0.010, 0.0, 0.0);
	float body = fbm(q + fbm(q * 0.7 + 3.0) * 1.1);
	float cloud = smoothstep(0.56, 0.80, body) * smoothstep(0.02, 0.14, up) * (1.0 - smoothstep(0.55, 0.95, up)) * cloud_amount;
	float lit = clamp(0.35 + facing * 0.65 + (body - fbm(q + vec3(0.0, 0.7, 0.0))) * 1.4, 0.0, 1.0);
	col = mix(col, mix(cloud_shade, cloud_light, lit), cloud);
	ALBEDO = col;
}
