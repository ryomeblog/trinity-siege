shader_type spatial;
// ユニットのスプライト（IMPLEMENTATION_PLAN §5.3）：Y 軸ビルボード＋陣営色の縁取り（リムライト）＋手続きモーション用の変形。
//   flip  … 左右反転（-1〜1。0 を通るとカードが裏返るように細くなる）
//   skew  … 足元を支点にした傾き（進行方向への前のめり）
//   flash … 白飛び（被弾・死亡）　tint … 色を重ねる（残像・転移）　dissolve … 光の粒になって消える（死亡）
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 outline_color : source_color = vec4(0.373, 0.827, 1.0, 1.0);
uniform float outline_texels = 7.0;
uniform float outline_alpha = 0.95;
// 縁取りの明るさ（>1 でブルームがかかる）
uniform float outline_energy = 1.25;
instance uniform float flash = 0.0;
instance uniform float alpha = 1.0;
instance uniform float flip = 1.0;
instance uniform float skew = 0.0;
instance uniform vec4 tint = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform float dissolve = 0.0;

void vertex() {
	VERTEX.x = VERTEX.x * flip + VERTEX.y * skew;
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
	vec3 body = mix(c.rgb, tint.rgb, tint.a);
	body = mix(body, vec3(1.25), clamp(flash, 0.0, 1.0));
	vec3 rim = outline_color.rgb * outline_energy;
	vec3 rgb = (body * c.a + rim * o * (1.0 - c.a)) / max(out_a, 0.001);
	float al = out_a * alpha;
	if (dissolve > 0.0) {
		float n = texture(noise, UV * 3.0).r;
		float cut = dissolve * 1.15;
		float edge = smoothstep(cut, cut + 0.12, n);
		rgb = mix(outline_color.rgb * 2.2 + vec3(0.6), rgb, edge);
		al *= smoothstep(cut - 0.05, cut + 0.02, n);
	}
	ALBEDO = rgb;
	ALPHA = al;
}
