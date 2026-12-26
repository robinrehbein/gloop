// One sky for everything that shows it: the dome, reflections in the sea and distant haze.
// WorldSky.set_light() feeds these globals; all colours are linear.
global uniform vec3 gloop_sun_dir;
global uniform vec3 gloop_sun_light;
global uniform vec3 gloop_moon_dir;
global uniform vec3 gloop_sky_top;
global uniform vec3 gloop_sky_low;
global uniform vec3 gloop_sky_warm;
global uniform vec3 gloop_cloud_shade;
global uniform float gloop_night;

const float CLOUD_TOP = 1.2566371;
const float CLOUD_POW = 1.55;

vec3 sky_gradient(vec3 dir) {
	float up = max(dir.y, 0.0);
	vec3 col = mix(gloop_sky_low, gloop_sky_top, 1.0 - exp(-up * 3.4));
	// Warm light gathers low around the sun's bearing.
	float toward = max(dot(normalize(vec3(dir.x, 0.0001, dir.z)), normalize(vec3(gloop_sun_dir.x, 0.0001, gloop_sun_dir.z))), 0.0);
	col += gloop_sky_warm * (0.18 + 0.82 * toward * toward) * exp(-up * 5.5);
	return col;
}

// rgb = lit cloud, a = cover. The panorama holds light from the right, the left and above.
vec4 sky_clouds(sampler2D panorama, vec3 dir, float drift, float lod) {
	if (dir.y <= 0.002) {
		return vec4(0.0);
	}
	float el = asin(clamp(dir.y, 0.0, 1.0));
	float v = 1.0 - pow(min(el / CLOUD_TOP, 1.0), 1.0 / CLOUD_POW);
	float az = atan(dir.z, dir.x) / TAU;
	vec4 c = textureLod(panorama, vec2(az + drift, v), lod);
	vec2 ahead = normalize(dir.xz);
	vec2 sun = gloop_sun_dir.xz;
	float side = dot(sun, vec2(-ahead.y, ahead.x));
	float facing = dot(sun, ahead);
	float lit = mix(c.g, c.r, clamp(side * 0.65 + 0.5, 0.0, 1.0));
	lit = mix(lit, c.b, clamp(gloop_sun_dir.y * 1.1 - 0.25, 0.0, 0.75));
	lit = mix(lit, max(c.r, c.g), clamp(-facing * 0.6, 0.0, 0.5));
	lit *= mix(1.0, 0.72, clamp(facing, 0.0, 1.0));
	vec3 col = gloop_cloud_shade * (0.42 + 0.80 * c.b) + gloop_sun_light * lit * 0.46;
	// Thin edges in front of the sun light up.
	float near_sun = pow(max(dot(dir, gloop_sun_dir), 0.0), 18.0);
	col += gloop_sun_light * near_sun * c.a * (1.0 - c.a) * 0.9;
	float haze = exp(-dir.y * 11.0) * 0.78;
	col = mix(col, sky_gradient(dir), haze);
	float fade = smoothstep(0.012, 0.05, dir.y) * (1.0 - smoothstep(0.86, 0.97, dir.y));
	return vec4(col, c.a * fade);
}
