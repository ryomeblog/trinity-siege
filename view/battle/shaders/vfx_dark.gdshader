shader_type spatial;
// 暗い霧（アサシンの転移）。加算ではなく通常の合成で暗色を置く。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool billboard = true;
instance uniform vec4 tint : source_color = vec4(0.1, 0.02, 0.06, 1.0);
instance uniform float spin = 0.0;

void vertex() {
	if (billboard) {
		// 先に大きさを掛けてから回す（細長い弾・光線を回しても形が崩れないように）
		vec2 sc = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
		float c = cos(spin);
		float s = sin(spin);
		VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * (VERTEX.xy * sc);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = tint.rgb;
	ALPHA = c.a * tint.a;
}
