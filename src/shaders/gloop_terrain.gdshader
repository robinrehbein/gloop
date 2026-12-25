shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Grass, sand and rock blended by height, slope and noise instead of per triangle.
// Vertex colour carries the biome tint.
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_scale = 0.14;
uniform float sand_scale = 0.18;
uniform float water_level = 0.0;
uniform float sand_top = 0.80;
uniform float blend_width = 0.55;
uniform vec3 rock_color : source_color = vec3(0.40, 0.40, 0.46);
uniform vec3 glow_color : source_color = vec3(0.10, 0.80, 0.72);
uniform float glow_strength = 0.10;

varying vec3 v_pos;
varying vec3 v_nrm;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = v_pos.xz;
	float broad = vnoise(p * 0.11);
	float fine = vnoise(p * 0.95);
	float edge = (broad - 0.5) * 0.70 + (fine - 0.5) * 0.28;

	// Two scales per texture hide the tiling.
	vec3 grass = mix(texture(grass_tex, p * grass_scale).rgb, texture(grass_tex, p.yx * grass_scale * 0.37).rgb, 0.42);
	vec3 sand = mix(texture(sand_tex, p * sand_scale).rgb, texture(sand_tex, p.yx * sand_scale * 0.41).rgb, 0.40);

	grass *= COLOR.rgb;
	grass = mix(vec3(dot(grass, vec3(0.30, 0.59, 0.11))), grass, 0.80) * 0.84;
	grass = mix(grass, grass * vec3(1.26, 1.10, 0.66), smoothstep(0.52, 0.86, broad) * 0.55);
	grass *= mix(0.80, 1.10, fine);

	float grass_w = smoothstep(sand_top - blend_width * 0.5, sand_top + blend_width * 0.5, v_pos.y + edge);
	vec3 col = mix(sand, grass, grass_w);

	float slope = 1.0 - clamp(v_nrm.y, 0.0, 1.0);
	float rock_w = smoothstep(0.16, 0.34, slope + (fine - 0.5) * 0.10) * grass_w;
	col = mix(col, rock_color * mix(0.72, 1.14, fine), rock_w);

	// Damp, darker band just above the waterline.
	float wet = 1.0 - smoothstep(0.02, 0.34, v_pos.y - water_level + (fine - 0.5) * 0.10);
	col *= mix(1.0, 0.60, wet);

	// Faint living veins of Gloop in the meadow.
	float vein = 1.0 - smoothstep(0.0, 0.035, abs(vnoise(p * 0.23 + 17.0) - 0.5));

	ALBEDO = col;
	EMISSION = glow_color * vein * grass_w * (1.0 - rock_w) * glow_strength;
	ROUGHNESS = mix(0.90, 0.34, wet);
	SPECULAR = mix(0.22, 0.50, wet);
}
