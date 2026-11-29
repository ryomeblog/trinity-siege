shader_type spatial;
// ユニットのスプライト（IMPLEMENTATION_PLAN §5.3）：Y 軸ビルボード＋アルファ境界の縁取り＋被弾フラッシュ。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 outline_color : source_color = vec4(0.373, 0.827, 1.0, 1.0);
uniform float outline_texels = 6.0;
uniform float outline_alpha = 0.85;
instance uniform float flash = 0.0;
instance uniform float alpha = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
		vec4(0.0, 1.0, 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec4 c = texture(tex, UV);
	vec2 px = outline_texels / vec2(textureSize(tex, 0));
	float a = 0.0;
	a = max(a, texture(tex, UV + vec2(px.x, 0.0)).a);
	a = max(a, texture(tex, UV - vec2(px.x, 0.0)).a);
	a = max(a, texture(tex, UV + vec2(0.0, px.y)).a);
	a = max(a, texture(tex, UV - vec2(0.0, px.y)).a);
	a = max(a, texture(tex, UV + px * 0.7).a);
	a = max(a, texture(tex, UV - px * 0.7).a);
	a = max(a, texture(tex, UV + vec2(px.x, -px.y) * 0.7).a);
	a = max(a, texture(tex, UV + vec2(-px.x, px.y) * 0.7).a);
	float o = clamp(a - c.a, 0.0, 1.0) * outline_alpha;
	float out_a = c.a + o * (1.0 - c.a);
	vec3 body = mix(c.rgb, vec3(1.0), clamp(flash, 0.0, 1.0));
	vec3 rgb = (body * c.a + outline_color.rgb * o * (1.0 - c.a)) / max(out_a, 0.001);
	ALBEDO = rgb;
	ALPHA = out_a * alpha;
}
