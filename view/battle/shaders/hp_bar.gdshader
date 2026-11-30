shader_type spatial;
// HP バー（IMPLEMENTATION_PLAN §5.4）。画面に正対し、深度テストなしで手前に描く。
render_mode unshaded, blend_mix, cull_disabled, depth_test_disabled, depth_draw_never;

uniform vec4 fill_color : source_color = vec4(0.373, 0.827, 1.0, 1.0);
instance uniform float ratio = 1.0;
instance uniform float vis = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 px = fwidth(UV);
	bool frame = UV.x < px.x * 1.2 || UV.x > 1.0 - px.x * 1.2 || UV.y < px.y * 1.2 || UV.y > 1.0 - px.y * 1.2;
	bool filled = UV.x <= ratio;
	// 残量が少なくても位置が追えるよう、暗いトラック＋暗い枠（BATTLE_REVIEW_CR_2）
	vec3 c = filled ? fill_color.rgb : vec3(0.02, 0.03, 0.07);
	float a = filled ? 1.0 : 0.85;
	if (frame) {
		c = vec3(0.01, 0.015, 0.03);
		a = 0.95;
	}
	ALBEDO = c;
	ALPHA = a * vis;
}
