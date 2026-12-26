shader_type canvas_item;
render_mode unshaded;

// The water between the camera and the cells: the picture swims a little, waves run out from
// everything that moves, light falls in from above and the corners sink into the dark.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 light_color : source_color = vec4(0.72, 0.96, 0.92, 1.0);
uniform vec4 dark_color : source_color = vec4(0.0, 0.06, 0.12, 1.0);
// Waves: xy place in heights of the screen, z radius, w strength.
uniform vec4 waves[14];
uniform int wave_count = 0;
// Place of the camera in the world, so the shafts stay behind when the cell swims on.
uniform vec2 drift = vec2(0.0);
uniform float aspect = 1.78;

void fragment() {
	vec2 p = SCREEN_UV * vec2(aspect, 1.0);
	float t = TIME;
	vec2 w = p + drift;
	vec2 bend = vec2(sin(w.y * 9.0 + t * 0.9) + 0.5 * sin(w.x * 14.0 - t * 1.3), cos(w.x * 8.0 - t * 0.8) + 0.5 * cos(w.y * 15.0 + t * 1.1)) * 0.0011;
	float shine = 0.0;
	for (int i = 0; i < wave_count; i++) {
		vec2 d = p - waves[i].xy;
		float r = length(d);
		float x = (r - waves[i].z) / (0.010 + waves[i].z * 0.10);
		if (abs(x) < 3.0) {
			// One crest with a fainter one before and behind it.
			float crest = sin(x * 2.4) * exp(-x * x * 0.55) * 0.55 * waves[i].w;
			bend -= d / max(r, 0.001) * crest * 0.036;
			shine += crest;
		}
	}
	vec2 at = SCREEN_UV + bend / vec2(aspect, 1.0);
	vec3 col = texture(screen, at).rgb;
	col += light_color.rgb * clamp(shine, -0.12, 0.6) * 0.30;

	// Shafts of light from the upper left, broken up along their way.
	vec2 q = vec2(w.x * 0.86 - w.y * 0.50, w.x * 0.50 + w.y * 0.86);
	float beam = sin(q.x * 5.3 + t * 0.16) * sin(q.x * 9.7 - t * 0.23 + 1.0) + 0.55 * sin(q.x * 23.0 + t * 0.31) * sin(q.x * 3.1 + 2.0);
	float fall = clamp(1.05 - SCREEN_UV.y * 0.75 - SCREEN_UV.x * 0.45, 0.0, 1.0);
	col += light_color.rgb * smoothstep(0.25, 1.3, beam) * fall * 0.17;
	col += light_color.rgb * fall * fall * 0.05;

	vec2 c = SCREEN_UV - 0.5;
	float corner = smoothstep(0.30, 0.95, dot(c, c) * 2.4);
	col = mix(col, dark_color.rgb, corner * 0.34);
	COLOR = vec4(col, 1.0);
}
