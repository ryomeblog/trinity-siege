shader_type spatial;
// VFX（白いテクスチャに色を乗せて加算。IMPLEMENTATION_PLAN §5.6）。billboard=true で画面に正対、false で置いたまま（地面の魔法陣など）。
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool billboard = true;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float spin = 0.0;

void vertex() {
	if (billboard) {
		float c = cos(spin);
		float s = sin(spin);
		VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec4 c = texture(tex, UV);
	float lum = max(c.r, max(c.g, c.b));
	ALBEDO = tint.rgb * lum * 1.5;
	ALPHA = c.a * tint.a;
}
