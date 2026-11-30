shader_type spatial;
// VFX（白いテクスチャに色を乗せて加算。IMPLEMENTATION_PLAN §5.6）。billboard=true で画面に正対、false で置いたまま（地面の魔法陣など）。
//   energy … 明るさの倍率（>1 の部分がブルームで光る）　core … 中心の白さ（明るい所ほど白に寄せる＝FF 風の白熱した芯）
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool billboard = true;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float spin = 0.0;
instance uniform float energy = 1.5;
instance uniform float core = 0.35;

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
	float lum = max(c.r, max(c.g, c.b)) * c.a;
	vec3 col = mix(tint.rgb, vec3(1.0), smoothstep(0.55, 1.0, lum) * core);
	ALBEDO = col * lum * energy;
	ALPHA = tint.a;
}
