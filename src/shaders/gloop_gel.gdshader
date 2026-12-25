shader_type canvas_item;

// Gloop gel: the body of every button. A soft membrane with one drawn-in corner;
// the light sinks to the bottom like liquid in a drop.
uniform vec2 rect_size = vec2(62.0, 62.0); // full quad, including pad
uniform float pad = 8.0;                   // room for glow and shadow
uniform float corner = 31.0;
uniform float tip = 9.0;                   // radius of the drawn-in corner
uniform float wobble = 1.0;                // membrane movement in pixels
uniform vec4 accent : source_color = vec4(0.22, 0.82, 0.94, 1.0);
uniform float fill = 0.55;                 // how much accent the liquid carries
uniform float hover = 0.0;
uniform float press = 0.0;
uniform float dim = 0.0;
uniform float seed = 0.0;
uniform float shine = 1.0;                // wet highlight, off on wide buttons

float shape(vec2 p, vec2 half_size) {
	float r = (p.x > 0.0 && p.y < 0.0) ? tip : corner;
	vec2 q = abs(p) - half_size + r;
	return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - r;
}

void fragment() {
	vec2 p = UV * rect_size - rect_size * 0.5;
	vec2 half_size = rect_size * 0.5 - pad;
	float t = TIME * 1.1 + seed;
	float ang = atan(p.y, p.x);
	// Round buttons breathe by angle, wide ones carry one slow swell along their length.
	float wide = smoothstep(1.2, 1.8, half_size.x / half_size.y);
	float by_angle = sin(ang * 3.0 + t) * 0.6 + sin(ang * 2.0 - t * 0.7) * 0.4;
	float by_length = sin(p.x * 0.028 + t * 0.8) * clamp(p.y / half_size.y * 1.6, -1.0, 1.0) * 0.8;
	float wave = mix(by_angle, by_length, wide) * wobble;
	float d = shape(p, half_size) - wave + press * 1.2;

	float v = clamp(p.y / half_size.y * 0.5 + 0.5, 0.0, 1.0); // 0 top, 1 bottom
	float inside = 1.0 - smoothstep(-0.75, 0.75, d);
	float depth = -d;

	vec3 ink = vec3(0.012, 0.062, 0.078);
	vec3 hue = mix(accent.rgb, vec3(dot(accent.rgb, vec3(0.3, 0.6, 0.1))), dim * 0.85);
	float level = v + sin(p.x / half_size.x * 2.4 + t * 0.9) * 0.05;
	float liquid = smoothstep(0.02, 1.05, level);
	vec3 col = mix(ink + hue * 0.10, hue * 0.72, liquid * clamp(fill + hover * 0.20 + press * 0.25, 0.0, 1.0));

	// Membrane: dark skin outside, light caught along its lower inner edge.
	float skin = 1.0 - smoothstep(1.4, 3.0, depth);
	col = mix(col, ink * 0.75 + hue * 0.10, skin * 0.85);
	float inner = smoothstep(1.8, 3.4, depth) * (1.0 - smoothstep(3.6, 7.5, depth));
	col += mix(hue, vec3(1.0), 0.25) * inner * mix(0.10, 0.62, smoothstep(0.35, 1.0, v)) * (1.0 - dim * 0.8);

	// One short wet highlight at the upper left, following the corner.
	vec2 h = p + half_size - vec2(corner * 0.62, corner * 0.44);
	h = mat2(vec2(0.86, 0.51), vec2(-0.51, 0.86)) * h;
	float spec = 1.0 - smoothstep(0.55, 1.0, length(h / vec2(corner * 0.26, corner * 0.105)));
	col += vec3(0.85, 1.0, 0.97) * spec * shine * mix(0.62, 0.12, dim) * (1.0 - press * 0.5);

	// Soft shadow below and a faint glow of the accent while hovered.
	float sd = shape(p - vec2(0.0, 2.5), half_size);
	float shadow = (1.0 - smoothstep(-2.0, pad - 2.5, sd)) * 0.42;
	float glow = (1.0 - smoothstep(0.0, pad, d)) * (0.10 + hover * 0.38) * (1.0 - dim);

	float a = mix(0.96, 0.62, dim);
	vec3 outer = mix(vec3(0.0, 0.02, 0.03), hue, glow / max(glow + shadow, 0.001));
	COLOR = vec4(mix(outer, col, inside), mix(clamp(shadow + glow, 0.0, 1.0), a, inside)) * COLOR;
}
