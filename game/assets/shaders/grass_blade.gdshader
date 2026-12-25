shader_type spatial;
// 風にそよぐ草。根元は地面、先は明るい緑
render_mode cull_disabled, specular_disabled;
uniform vec3 root_color : source_color = vec3(0.42, 0.62, 0.24);
uniform vec3 tip_color : source_color = vec3(0.70, 0.84, 0.36);
varying float h;

void vertex() {
	h = UV.y;
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sway = sin(TIME * 1.7 + w.x * 0.6 + w.z * 0.45) * 0.05 + sin(TIME * 3.1 + w.x * 1.7) * 0.02;
	VERTEX.x += sway * h * h;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(root_color, tip_color, h) * COLOR.rgb;
	ROUGHNESS = 1.0;
}
