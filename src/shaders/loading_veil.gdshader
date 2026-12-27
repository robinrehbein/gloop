shader_type canvas_item;

// Loading screen: a slow whirl in the colours of the next phase with rising bubbles.
// It has to look good as a still picture, because building a stage stops the game.
uniform vec3 dark : source_color = vec3(0.02, 0.07, 0.15);
uniform vec3 bright : source_color = vec3(0.10, 0.60, 0.70);
uniform float aspect = 2.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

float bubbles(vec2 p, float size, float seed) {
	vec2 cell = floor(p / size);
	vec2 at = (fract(p / size) - 0.5);
	float pick = hash21(cell + seed);
	if (pick < 0.62) {
		return 0.0;
	}
	vec2 mid = (vec2(hash21(cell + seed + 3.1), hash21(cell + seed + 7.7)) - 0.5) * 0.45;
	float r = mix(0.08, 0.24, hash21(cell + seed + 1.9));
	float d = length(at - mid);
	float soft = 0.012 / size * 0.35;
	float ring = smoothstep(r * 0.62, r, d) * (1.0 - smoothstep(r - soft, r + soft, d));
	float shine = 1.0 - smoothstep(r * 0.12, r * 0.22, length(at - mid + vec2(r * 0.38, r * 0.42)));
	return ring * 0.55 + shine * 0.7;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float d = length(p);
	float turn = atan(p.y, p.x) + 1.5 * log(d + 0.12) - TIME * 0.12;
	// Whole turns only, so the arms meet without a seam.
	float arms = 0.5 + 0.5 * cos(turn * 3.0 + noise2(p * 3.0) * 2.2);
	float mist = noise2(p * 2.4 + 4.0) * 0.6 + noise2(p * 6.0) * 0.4;
	float glow = exp(-d * 2.6);
	vec3 col = mix(dark, bright, glow * 0.62 + arms * mist * 0.42 * exp(-d * 1.1));
	vec2 rise = p + vec2(0.0, TIME * 0.03);
	float away = smoothstep(0.16, 0.42, d);
	col += (bright * 0.5 + 0.4) * away * (bubbles(rise, 0.24, 2.0) * 0.5 + bubbles(rise * 1.0 + 9.0, 0.12, 8.0) * 0.28);
	col *= 1.0 - smoothstep(0.55, 1.35, d) * 0.55;
	COLOR = vec4(col, COLOR.a);
}
