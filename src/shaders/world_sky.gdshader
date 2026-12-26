shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;

// Sky dome around the camera: gradient, sun, moon, stars and the baked cumulus panorama.
#include "res://src/shaders/include/world_sky.gdshaderinc"

uniform sampler2D clouds : source_color, filter_linear_mipmap, repeat_enable;
uniform float cloud_speed = 0.00028;

varying vec3 v_dir;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	v_dir = VERTEX;
	vec4 clip = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 100.0, 1.0);
	// Reversed depth: 0 is the far plane.
	POSITION = vec4(clip.xy, 0.0, clip.w);
}

void fragment() {
	vec3 dir = normalize(v_dir);
	vec3 col = sky_gradient(dir);

	float night = gloop_night;
	if (night > 0.02 && dir.y > 0.0) {
		vec3 cell = dir * 190.0;
		vec3 id = floor(cell);
		float seed = hash31(id);
		float d = length(fract(cell) - 0.5 - (vec3(hash31(id + 7.0), hash31(id + 13.0), hash31(id + 19.0)) - 0.5) * 0.5);
		float star = step(0.984, seed) * smoothstep(0.30, 0.02, d);
		float twinkle = 0.75 + 0.25 * sin(TIME * (1.0 + 2.0 * fract(seed * 731.0)) + seed * 900.0);
		col += vec3(0.80, 0.90, 1.0) * star * twinkle * (0.25 + 2.2 * pow(fract(seed * 3571.0), 3.0)) * night * smoothstep(0.02, 0.30, dir.y);
		float moon = dot(dir, gloop_moon_dir);
		float disc = smoothstep(0.99925, 0.99945, moon);
		vec3 across = normalize(cross(gloop_moon_dir, vec3(0.0, 1.0, 0.0)));
		vec2 at = vec2(dot(dir, across), dot(dir, cross(across, gloop_moon_dir))) * 32.0;
		float maria = 0.80 + 0.20 * smoothstep(-0.4, 0.5, sin(at.x * 5.0 + 1.0) * cos(at.y * 6.0) + sin(at.y * 3.1 + at.x * 2.0) * 0.5);
		col = mix(col, vec3(0.95, 0.97, 0.90) * 1.5 * maria, disc * night);
		col += vec3(0.30, 0.42, 0.62) * (pow(max(moon, 0.0), 900.0) * 0.55 + pow(max(moon, 0.0), 40.0) * 0.10) * night;
	}

	float s = max(dot(dir, gloop_sun_dir), 0.0);
	float above = smoothstep(-0.09, 0.02, gloop_sun_dir.y);
	col += gloop_sun_light * (pow(s, 900.0) * 0.55 + pow(s, 48.0) * 0.10 + pow(s, 7.0) * 0.045) * above;
	col += gloop_sun_light * smoothstep(0.99965, 0.99982, s) * 7.0 * above;

	vec4 cloud = sky_clouds(clouds, dir, TIME * cloud_speed, 0.0);
	col = mix(col, cloud.rgb, cloud.a);
	// Below the horizon only the gap between sea and sky could show.
	ALBEDO = dir.y < 0.0 ? gloop_sky_low : col;
}
