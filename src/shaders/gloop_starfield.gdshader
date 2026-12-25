shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

// Gloop's own night sky: drifting ink clouds in petrol and ember, crisp stars.
uniform vec3 void_color : source_color = vec3(0.014, 0.034, 0.048);
uniform vec3 ink_color : source_color = vec3(0.07, 0.30, 0.34);
uniform vec3 ember_color : source_color = vec3(0.30, 0.19, 0.17);
uniform float nebula_strength = 1.0;
uniform float star_strength = 1.0;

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
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.07 + 11.3;
		a *= 0.5;
	}
	return v;
}

vec3 stars(vec3 dir, float density, float keep, float size) {
	vec3 p = dir * density;
	vec3 cell = floor(p);
	float pick = hash31(cell + 7.0);
	vec3 off = vec3(hash31(cell + 1.0), hash31(cell + 2.0), hash31(cell + 3.0)) * 0.6 + 0.2;
	float d = length(fract(p) - off);
	float s = (1.0 - smoothstep(0.0, size, d)) * step(keep, pick);
	float twinkle = 0.80 + 0.20 * sin(TIME * (0.6 + pick * 1.8) + pick * 90.0);
	vec3 tint = mix(vec3(1.0, 0.82, 0.62), vec3(0.70, 0.94, 1.0), hash31(cell + 5.0));
	return tint * s * twinkle;
}

void vertex() {
	v_dir = VERTEX;
}

void fragment() {
	vec3 dir = normalize(v_dir);
	vec3 warp = vec3(noise3(dir * 1.7), noise3(dir * 1.7 + 30.0), noise3(dir * 1.7 + 60.0)) - 0.5;
	float ink = smoothstep(0.42, 0.78, fbm(dir * 2.3 + warp * 1.6));
	float ember = smoothstep(0.54, 0.84, fbm(dir * 1.9 + warp * 2.2 + 50.0));
	float dust = smoothstep(0.40, 0.72, fbm(dir * 4.6 + warp + 80.0));

	vec3 col = void_color;
	col += ink_color * ink * nebula_strength;
	col += ember_color * ember * nebula_strength * 0.42;
	col *= mix(1.0, 0.50, dust * 0.7);
	col += stars(dir, 90.0, 0.90, 0.12) * 0.75 * star_strength;
	col += stars(dir, 38.0, 0.955, 0.085) * 1.7 * star_strength;
	ALBEDO = col;
}
