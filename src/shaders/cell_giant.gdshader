shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;

// Large animals far below the swimming plane, out of focus: a soft body with a beating tail,
// fins or a bell with threads. Drawn on a flat card, so the blur costs nothing.

uniform vec4 body_color : source_color = vec4(0.10, 0.40, 0.50, 1.0);
uniform vec4 mark_color : source_color = vec4(0.70, 0.90, 0.70, 1.0);
uniform float strength = 0.5;
uniform float blur = 0.12;
uniform float phase = 0.0;
uniform int kind = 0;

float ell(vec2 p, vec2 r) {
	return (length(p / r) - 1.0) * min(r.x, r.y);
}

float blend(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

void fragment() {
	// +y is the way the animal swims.
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, -1.0);
	float t = TIME * 1.1 + phase;
	float d;
	float marks = 0.0;
	if (kind == 0) {
		float wave = sin(t * 1.6 + p.y * 3.4) * 0.13 * smoothstep(0.35, -0.9, p.y);
		vec2 q = p - vec2(wave, 0.0);
		d = ell(q - vec2(0.0, 0.18), vec2(0.27, 0.50));
		d = blend(d, ell(q + vec2(0.0, 0.42), vec2(0.10, 0.42)), 0.16);
		d = blend(d, ell(vec2(abs(q.x) - 0.12, q.y + 0.80), vec2(0.13, 0.13)), 0.08);
		vec2 f = vec2(abs(q.x) - 0.30, q.y - 0.12 + sin(t * 1.6) * 0.02);
		d = blend(d, ell(vec2(f.x + f.y * 0.5, f.y - f.x * 0.2), vec2(0.20, 0.09)), 0.08);
		marks = 1.0 - smoothstep(0.02, 0.09, length(vec2(abs(q.x) - 0.13, q.y - 0.46)));
		marks += 0.5 * (1.0 - smoothstep(0.03, 0.10, length(vec2(q.x, fract(q.y * 4.0) / 4.0 - 0.12)))) * step(q.y, 0.3) * step(-0.4, q.y);
	} else if (kind == 1) {
		float beat = 1.0 + 0.08 * sin(t * 1.5);
		vec2 q = p - vec2(0.0, 0.30);
		float lobes = 1.0 + 0.05 * cos(atan(q.y, q.x) * 8.0);
		d = length(q) - 0.42 * beat * lobes;
		for (int i = 0; i < 4; i++) {
			float x = (float(i) - 1.5) * 0.17;
			float bend = sin(t * 1.3 + p.y * 5.0 + float(i)) * 0.06 * smoothstep(0.1, -0.8, p.y);
			d = blend(d, ell(p - vec2(x + bend, -0.32), vec2(0.040, 0.46)), 0.06);
		}
		marks = 1.0 - smoothstep(0.03, 0.12, abs(length(q) - 0.18));
	} else {
		float beat = sin(t * 1.1) * 0.10;
		vec2 q = vec2(abs(p.x), p.y);
		d = ell(q - vec2(0.0, 0.05), vec2(0.20, 0.55));
		vec2 w = q - vec2(0.36, 0.08 - q.x * (0.30 + beat));
		d = blend(d, ell(w, vec2(0.48, 0.20)), 0.14);
		d = blend(d, ell(p - vec2(sin(t + p.y * 4.0) * 0.04, -0.66), vec2(0.035, 0.30)), 0.08);
		marks = 1.0 - smoothstep(0.03, 0.10, length(vec2(q.x - 0.42, q.y - 0.02 + q.x * 0.3)));
	}
	float a = 1.0 - smoothstep(-blur, blur, d);
	float inner = 1.0 - smoothstep(-0.32, 0.0, d);
	vec3 col = mix(body_color.rgb * 1.35, body_color.rgb * 0.80, inner);
	col = mix(col, mark_color.rgb, clamp(marks, 0.0, 1.0) * (kind == 1 ? 0.16 : 0.45));
	ALBEDO = col;
	ALPHA = a * strength;
}
