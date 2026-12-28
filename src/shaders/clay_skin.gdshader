shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://src/shaders/include/coat_patterns.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.18, 0.78, 0.68, 1.0);
uniform vec4 coat_color : source_color = vec4(0.10, 0.44, 0.56, 1.0);
uniform vec4 detail_color : source_color = vec4(0.94, 0.76, 0.40, 1.0);
uniform int pattern_type = 1; // Order of CreatureDNA.PATTERNS
uniform float rim_strength : hint_range(0.0, 1.5) = 0.24;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.03;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.54;
uniform float pattern_scale : hint_range(1.0, 16.0) = 5.0;
uniform vec4 part_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float glow_marks : hint_range(0.0, 2.0) = 0.9;
uniform float shade_lift : hint_range(0.0, 1.0) = 0.0; // Plaster stays readable on the shady side.
uniform float part_tint_amount : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_norm;
// 1 on the body, 0 on arms and legs (vertex colour, see Sculpt.limb).
varying float v_body;

// Artifact-free 3D hash (Dave Hoskins)
float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i + vec3(0.0, 0.0, 0.0)), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * value_noise(p);
		p *= 2.04;
		a *= 0.5;
	}
	return v;
}

// Gently tame excessively bright/pastel pigment values (linear Rec.709 luma) so ACES + bloom preserves rich hue
vec3 balance_pigment(vec3 c) {
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float scale = (lum > 0.66) ? mix(1.0, 0.66 / lum, 0.70) : 1.0;
	return c * scale;
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = NORMAL;
	v_body = COLOR.r;
}

void fragment() {
	vec3 ln = normalize(v_local_norm);
	vec3 base_rgb = balance_pigment(base_color.rgb);
	vec3 coat_rgb = balance_pigment(coat_color.rgb);
	vec3 detail_rgb = balance_pigment(detail_color.rgb);

	vec3 col = base_rgb;
	vec3 p = v_local_pos * pattern_scale;
	float n_org = fbm(p * 1.15);
	float pattern_mask = 0.0;

	if (pattern_type == 1) {
		// Smoothly feathered organic spots (no crisp hard edges or noise speckles)
		float n_spot = fbm(p * 1.05 + vec3(2.3, -1.1, 0.7));
		pattern_mask = smoothstep(0.45, 0.67, mix(n_org, n_spot, 0.40));
		col = mix(col, coat_rgb, pattern_mask);
	} else if (pattern_type == 2) {
		// Soft feathered organic tiger/zebra stripes wrapping around spine Z
		float wave = sin(p.z * 2.25 + n_org * 2.8);
		pattern_mask = smoothstep(0.08, 0.56, wave);
		col = mix(col, coat_rgb, pattern_mask);
	} else if (pattern_type == 3) {
		// Velvety smooth dorsal-to-ventral gradient
		float g = smoothstep(-0.55, 0.60, ln.y + (n_org - 0.5) * 0.28);
		g = mix(0.05, g, v_body);
		col = mix(detail_rgb, base_rgb, g);
		pattern_mask = 1.0 - g;
	} else if (pattern_type > 3) {
		pattern_mask = coat_cover(pattern_type, p, n_org + 0.06, ln.y, v_body);
		col = mix(col, coat_rgb, pattern_mask);
	}

	// Soft balanced underside belly shading (never washes out bright white!)
	float belly = smoothstep(0.08, -0.68, ln.y) * 0.48 * v_body;
	if (pattern_type != 3) {
		col = mix(col, detail_rgb, belly);
	}

	// Optional per-part tint override
	col = mix(col, balance_pigment(part_tint.rgb), part_tint_amount);

	// Deeper back, lighter flank: reads as volume from a distance.
	col *= mix(1.0, 0.62, smoothstep(0.35, 0.98, ln.y) * (1.0 - part_tint_amount) * v_body);

	// Gloop marks: a dotted light line along each upper flank.
	// Measured along the surface, so the dots stay round on bodies of any size.
	float girth = length(v_local_pos.xy);
	vec2 cell = vec2(v_local_pos.z * 8.0, (ln.y - 0.56 - sin(v_local_pos.z * 3.2) * 0.10) * girth * 8.0);
	float dot_r = mix(0.13, 0.27, hash3(vec3(floor(cell.x), 3.0, 7.0)));
	float dot_d = length(vec2(fract(cell.x) - 0.5, cell.y));
	float mark = (1.0 - smoothstep(dot_r * 0.72, dot_r, dot_d)) + 0.22 * (1.0 - smoothstep(dot_r, dot_r * 2.1, dot_d));
	mark *= step(0.12, abs(ln.x)) * smoothstep(0.16, 0.26, girth) * (1.0 - part_tint_amount) * glow_marks * v_body;
	vec3 mark_rgb = mix(vec3(0.30, 1.0, 0.86), detail_rgb, 0.35);

	// Hand-smoothed dual-scale clay micro-pore bump (softened to avoid mobile specular sparkle)
	float eps = 0.036;
	vec3 pa = v_local_pos * 22.0;
	vec3 pb = v_local_pos * 42.0;
	float ea = eps * 22.0;
	float eb = eps * 42.0;
	float b0 = value_noise(pa) * 0.72 + value_noise(pb) * 0.28;
	float bx = (value_noise(pa + vec3(ea, 0.0, 0.0)) * 0.72 + value_noise(pb + vec3(eb, 0.0, 0.0)) * 0.28) - b0;
	float by = (value_noise(pa + vec3(0.0, ea, 0.0)) * 0.72 + value_noise(pb + vec3(0.0, eb, 0.0)) * 0.28) - b0;
	float bz = (value_noise(pa + vec3(0.0, 0.0, ea)) * 0.72 + value_noise(pb + vec3(0.0, 0.0, eb)) * 0.28) - b0;
	vec3 view_grad = (VIEW_MATRIX * (MODEL_MATRIX * vec4(vec3(bx, by, bz), 0.0))).xyz;
	vec3 n_base = normalize(NORMAL);
	vec3 tang_grad = view_grad - dot(view_grad, n_base) * n_base;
	NORMAL = normalize(n_base - tang_grad * 0.17);

	// Subtle tactile pigment variation & warm-tinted underside AO (keeps belly shadows colorful, not muddy grey)
	float micro = (b0 - 0.5) * 0.05;
	float ao_t = mix(1.0, smoothstep(-0.88, 0.44, ln.y), v_body);
	vec3 ao_tint = mix(vec3(0.85, 0.79, 0.76), vec3(1.0), ao_t);
	col = clamp((col + vec3(micro)) * ao_tint, vec3(0.0), vec3(0.88));

	// World-space up factor for cool sky bounce vs warm ground/subsurface belly bounce
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float sky_up = clamp(world_n.y * 0.5 + 0.5, 0.0, 1.0);

	// Whisper of warm subsurface wrap / backlight translucency (light- & shadow-aware in Forward Mobile)
	vec3 sss_warm = mix(col, vec3(1.0, 0.74, 0.50), 0.36);
	BACKLIGHT = sss_warm * 0.14;

	// Crisp silky grazing Fresnel lift softly tinted toward creature albedo & sky/warm bounce (bloom-safe under ACES)
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(max(1.0 - ndotv, 0.0001), 3.6);
	vec3 rim_warm = mix(col, vec3(1.0, 0.80, 0.62), 0.34);
	vec3 rim_sky = mix(col, vec3(0.82, 0.92, 1.0), 0.32);
	vec3 rim_tint = mix(rim_warm, rim_sky, sky_up);
	vec3 rim_emit = min(rim_tint * rim * (rim_strength * 0.42), vec3(0.22));
	float belly_bounce = (1.0 - ao_t) * (1.0 - sky_up * 0.55);
	vec3 sss_lift = mix(col, vec3(1.0, 0.74, 0.50), 0.28) * (belly_bounce * 0.035);

	ALBEDO = col;
	METALLIC = metallic_val;
	ROUGHNESS = clamp(roughness_val + 0.08 + (0.5 - b0) * 0.11 - pattern_mask * 0.035, 0.48, 0.90);
	SPECULAR = 0.24;
	// No RIM: together with BACKLIGHT and shadows it lost the sunlight (Godot 4.8, mobile renderer).
	EMISSION = rim_emit + sss_lift + mark_rgb * mark * 0.62 + col * shade_lift;
}
