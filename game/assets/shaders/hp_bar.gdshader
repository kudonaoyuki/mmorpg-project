shader_type spatial;
// 頭上のHPバー（常にカメラを向き、木や建物に隠れない）
render_mode unshaded, depth_test_disabled, shadows_disabled, cull_disabled, fog_disabled;
instance uniform float fill = 1.0;
instance uniform vec3 bar_color : source_color = vec3(0.35, 0.85, 0.35);
uniform vec2 size = vec2(1.2, 0.17);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

float round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float outer = round_box(p, size * 0.5, size.y * 0.5);
	float inner = round_box(p, size * 0.5 - 0.032, size.y * 0.5 - 0.032);
	float aa = fwidth(outer);
	float x = (p.x + size.x * 0.5 - 0.032) / (size.x - 0.064);
	vec3 full = bar_color * mix(0.82, 1.18, step(UV.y, 0.45));
	vec3 col = mix(vec3(0.16, 0.10, 0.07), full, step(x, fill));
	col = mix(col, vec3(0.05, 0.03, 0.025), smoothstep(-aa, aa, inner));
	ALBEDO = col;
	ALPHA = 1.0 - smoothstep(-aa, aa, outer);
}
