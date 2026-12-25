shader_type spatial;
// 草原・土の小道・小川と池を1枚の地面にまとめて描く
const int MAX_PATH = 24;
const int MAX_WATER = 14;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 path_seg[MAX_PATH];   // xy=始点 zw=終点（ワールドXZ）
uniform float path_w[MAX_PATH];
uniform int path_count = 0;
uniform vec4 water_seg[MAX_WATER];
uniform float water_w[MAX_WATER];
uniform int water_count = 0;
uniform vec3 dirt_a : source_color = vec3(0.80, 0.66, 0.45);
uniform vec3 dirt_b : source_color = vec3(0.70, 0.55, 0.36);
uniform vec3 sand : source_color = vec3(0.90, 0.81, 0.60);
uniform vec3 water_shallow : source_color = vec3(0.45, 0.80, 0.83);
uniform vec3 water_deep : source_color = vec3(0.16, 0.49, 0.68);
varying vec2 wp;

float seg_dist(vec2 p, vec4 s) {
	vec2 b = s.zw - s.xy;
	float t = clamp(dot(p - s.xy, b) / max(dot(b, b), 0.0001), 0.0, 1.0);
	return length(p - s.xy - b * t);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float n1 = texture(noise_tex, wp * 0.10).r - 0.5;
	float n2 = texture(noise_tex, wp * 0.023 + 0.37).r - 0.5;
	vec3 col = texture(grass_tex, wp / 8.5).rgb;
	col *= mix(vec3(0.80, 0.90, 0.80), vec3(1.05, 1.02, 0.88), clamp(n2 * 2.2 + 0.5, 0.0, 1.0));
	float rough = 0.95;
	float spec = 0.15;

	float dp = 1000.0;
	for (int i = 0; i < path_count; i++) {
		dp = min(dp, seg_dist(wp, path_seg[i]) - path_w[i]);
	}
	dp += n1 * 0.7;
	vec3 dirt = mix(dirt_a, dirt_b, clamp(n1 * 1.6 + n2 + 0.5, 0.0, 1.0));
	col = mix(col * mix(0.84, 1.0, smoothstep(0.0, 0.5, dp)), dirt, 1.0 - smoothstep(-0.10, 0.12, dp));

	float dw = 1000.0;
	for (int i = 0; i < water_count; i++) {
		dw = min(dw, seg_dist(wp, water_seg[i]) - water_w[i]);
	}
	dw += n1 * 0.35;
	if (dw < 0.7) {
		col = mix(col, sand * (0.94 + n1 * 0.35), 1.0 - smoothstep(0.22, 0.45, dw));
		col = mix(col, sand * 0.72, 1.0 - smoothstep(0.02, 0.14, dw));
		float in_water = 1.0 - smoothstep(-0.02, 0.03, dw);
		vec2 flow = vec2(0.012, 0.03) * TIME;
		float a = texture(noise_tex, wp * 0.13 + flow).r;
		float b = texture(noise_tex, wp * 0.17 - flow.yx * 0.8 + 0.5).r;
		vec3 w = mix(water_shallow, water_deep, smoothstep(0.0, 1.7, -dw));
		w += vec3(0.16, 0.19, 0.18) * (1.0 - smoothstep(0.0, 0.045, abs(a - b)));
		float foam = 1.0 - smoothstep(0.02, 0.07, abs(-dw - 0.10 - 0.05 * sin(TIME * 1.3 + n1 * 14.0)));
		w = mix(w, vec3(0.93, 0.98, 1.0), foam * 0.75);
		col = mix(col, w, in_water);
		rough = mix(rough, 0.28, in_water);
		spec = mix(spec, 0.4, in_water);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
