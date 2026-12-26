shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded, fog_disabled, shadows_disabled;

// Tropical sea. Colour follows the real depth, the surface reflects the shared sky, and
// swells run up the beach. Without a shore map (cut-scenes) it is open water.
#include "res://src/shaders/include/world_sky.gdshaderinc"
#include "res://src/shaders/include/world_ground.gdshaderinc"

uniform vec4 shallow_color : source_color = vec4(0.16, 0.74, 0.70, 1.0);
uniform vec4 deep_color : source_color = vec4(0.02, 0.22, 0.42, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.98, 0.98, 1.0);
uniform sampler2D waves : filter_linear_mipmap, repeat_enable;
uniform sampler2D clouds : source_color, filter_linear_mipmap, repeat_enable;
uniform float cloud_speed = 0.00028;
uniform float open_depth = 5.0;
uniform float swell = 1.0;

varying vec3 v_world;
varying float v_calm;

vec2 shore_at(vec2 p) {
	if (map_half <= 0.0) {
		return vec2(-open_depth, 60.0);
	}
	vec2 uv = map_uv(p);
	vec2 m = textureLod(shore_map, clamp(uv, 0.002, 0.998), 0.0).rg;
	// Past the map the shelf falls away.
	float out_by = max(max(abs(p.x - map_center.x), abs(p.y - map_center.y)) - map_half, 0.0);
	return vec2(m.r - out_by * 0.12, m.g + out_by);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 shore = shore_at(wp.xz);
	float deep = smoothstep(0.2, 2.6, -shore.r);
	float t = TIME;
	float y = 0.0;
	y += sin(dot(wp.xz, vec2(0.86, 0.51)) * 0.34 - t * 1.10) * 0.085;
	y += sin(dot(wp.xz, vec2(0.42, 0.91)) * 0.47 - t * 1.35 + 1.7) * 0.050;
	y += sin(dot(wp.xz, vec2(-0.95, 0.31)) * 0.23 - t * 0.85 + 0.6) * 0.060;
	y *= mix(0.10, 1.0, deep) * swell;
	if (map_half > 0.0) {
		y += swash(wp.xz, t) * (1.0 - deep);
	}
	VERTEX.y += y;
	v_calm = 1.0 - deep;
	v_world = wp + vec3(0.0, y, 0.0);
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME;
	vec3 to_eye = CAMERA_POSITION_WORLD - v_world;
	float dist = length(to_eye);
	vec3 view = to_eye / dist;
	vec2 shore = shore_at(p);
	float level = map_half > 0.0 ? swash(p, t) * v_calm : 0.0;
	float depth = level - shore.r;

	// Four wave trains of different size and heading hide the tiling.
	vec4 w0 = texture(waves, p * 0.110 + vec2(0.021, 0.013) * t);
	vec4 w1 = texture(waves, p.yx * 0.047 + vec2(-0.008, 0.012) * t);
	vec4 w2 = texture(waves, p * 0.0137 + vec2(0.0036, 0.0021) * t);
	vec4 w3 = texture(waves, (p + p.yx * vec2(-0.4, 0.4)) * 0.0041 + vec2(0.0011, -0.0007) * t);
	float near = exp(-dist * 0.012);
	vec2 slope = (w0.xy - 0.5) * 0.85 * near + (w1.yx - 0.5) * 0.75 * mix(0.35, 1.0, near) + (w2.xy - 0.5) * 0.55 + (w3.xy - 0.5) * 0.40;
	slope *= mix(0.55, 1.0, smoothstep(0.0, 1.4, depth));
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	float crest = (w0.z - 0.5) * 0.35 * near + (w1.z - 0.5) * 0.5 + (w2.z - 0.5) * 0.6;

	// Body colour: clear over the sand, turquoise on the shelf, blue beyond the reef.
	float day = clamp(dot(gloop_sun_light, vec3(0.3333)) * 0.42 * mix(0.45, 1.0, smoothstep(0.0, 0.5, gloop_sun_dir.y)) + dot(gloop_sky_top, vec3(0.3333)) * 1.1, 0.0, 1.2);
	vec3 shelf = mix(shallow_color.rgb, mix(shallow_color.rgb, deep_color.rgb, 0.62) * vec3(0.75, 1.0, 1.05), smoothstep(0.7, 3.0, depth));
	vec3 body = mix(shelf, deep_color.rgb, smoothstep(2.2, 8.5, depth + crest * 0.8));
	body *= 1.0 + crest * 0.42;
	body *= day;
	float ndv = clamp(dot(n, view), 0.0, 1.0);
	float path = depth / max(view.y * 0.8 + 0.2, 0.22);
	float cover = 1.0 - exp(-max(path, 0.0) * 0.72);

	// Mirror of the sky. Rough water never mirrors fully at a flat angle.
	float fres = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
	fres *= mix(1.0, 0.50, 1.0 - exp(-dist * 0.010));
	// Over bright sand the blue zenith would show as hard flecks.
	fres *= mix(0.45, 1.0, smoothstep(0.8, 5.0, depth));
	vec3 r = reflect(-view, n);
	r.y = abs(r.y) + 0.06 + 0.16 * (1.0 - near);
	r = normalize(r);
	vec3 mirror = sky_gradient(r);
	vec4 cloud = sky_clouds(clouds, r, t * cloud_speed, mix(5.5, 3.0, near));
	mirror = mix(mirror, cloud.rgb, cloud.a * 0.75 * (0.15 + 0.85 * near));
	vec3 col = mix(body, mirror, fres);

	// Glitter: tight sparks close by, a soft road of light far out.
	vec3 half_v = normalize(view + gloop_sun_dir);
	vec3 n_spark = normalize(vec3(-slope.x * 1.25, 1.0, -slope.y * 1.25));
	float spec = pow(max(dot(n_spark, half_v), 0.0), mix(110.0, 620.0, near));
	float up = smoothstep(-0.02, 0.10, gloop_sun_dir.y);
	vec3 glint = gloop_sun_light * spec * mix(0.55, 1.5, near) * up;
	if (gloop_night > 0.05) {
		float mspec = pow(max(dot(n_spark, normalize(view + gloop_moon_dir)), 0.0), mix(36.0, 300.0, near));
		glint += vec3(0.42, 0.55, 0.75) * mspec * 1.5 * gloop_night;
	}
	glint *= smoothstep(0.03, 0.5, depth);
	col += glint;

	// Surf. The lace texture is an age map: thick foam shows all of it, old foam only the webs.
	float foam = 0.0;
	if (map_half > 0.0 && shore.g < 34.0) {
		float lace = texture(waves, p * 0.170 + slope * 0.02 + vec2(0.004, 0.003) * t).a;
		float lace2 = texture(waves, p.yx * 0.071 - vec2(0.003, 0.002) * t).a;
		float web = max(lace, lace2 * 0.85);
		float stretch = texture(ground_noise, p * 0.012 + 0.2).r;
		// Rollers travel in from the shelf, steepen, break in places and spread out behind.
		float run = shore.g + (stretch - 0.5) * 9.0;
		float wave = run / 8.5 + t * 0.115;
		float at = fract(wave);
		float set_of = fract(sin(floor(wave) * 12.99) * 43758.5);
		float line = smoothstep(0.0, 0.035, at) * exp(-at * 4.6);
		float breaks = smoothstep(0.36, 0.60, texture(ground_noise, p * 0.021 + set_of).r + 0.10 * set_of);
		float zone = (surf_map > 0.5 ? smoothstep(0.35, 0.9, texture(ground_map, map_uv(p)).a) : smoothstep(surf_from, surf_from + 6.0, length(p))) * smoothstep(0.02, 0.10, depth) * (1.0 - smoothstep(9.0, 22.0, shore.g));
		float roll = line * breaks * zone;
		// The thin edge of the swash itself and the lace it leaves behind.
		float edge = 1.0 - smoothstep(0.0, 0.040, depth);
		float film = (1.0 - smoothstep(0.02, 0.17, depth)) * 0.50;
		float amount = max(max(roll * 1.10, film), edge * 0.95);
		foam = smoothstep(1.0 - amount, 1.55 - amount * 0.80, web + amount * 0.35);
		foam = max(foam, smoothstep(0.55, 0.85, roll));
		// Close up the lines break into bubbles.
		float bubbles = max(texture(waves, p * 0.83 + slope * 0.05).a, texture(waves, p.yx * 1.31).a * 0.8);
		foam *= mix(0.92, smoothstep(0.10, 0.62, bubbles + foam * 0.30), 0.85 * exp(-dist * 0.045));
	}
	// Rare whitecaps on open water.
	float caps = smoothstep(0.80, 0.93, w2.z * 0.55 + w3.z * 0.45 + w1.z * 0.12) * smoothstep(0.35, 0.8, w1.a) * smoothstep(3.0, 7.0, depth);
	foam = max(foam, caps * 0.55 * exp(-dist * 0.004));

	vec3 foam_lit = foam_color.rgb * (gloop_sun_light * (0.16 + 0.34 * max(gloop_sun_dir.y, 0.0)) + mix(gloop_cloud_shade, vec3(dot(gloop_sky_low, vec3(0.3333))), 0.55) * mix(0.95, 1.15, gloop_night));
	foam_lit *= mix(0.78, 1.0, smoothstep(0.55, 1.0, foam)) * mix(0.86, 1.02, w0.z);
	float alpha = max(cover, fres);
	alpha = clamp(max(alpha, dot(glint, vec3(0.5))), 0.0, 1.0);
	alpha *= smoothstep(0.0, 0.018, depth);
	col = mix(col, foam_lit, foam);
	alpha = max(alpha, foam * smoothstep(-0.004, 0.006, depth));

	// Distance haze that still leaves a clear horizon line.
	vec3 low = sky_gradient(normalize(vec3(-view.x, 0.02, -view.z)));
	col = mix(col, low, (1.0 - exp(-dist * 0.00085)) * 0.60);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
