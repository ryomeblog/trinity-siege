shader_type spatial;
// 戦場の面（道・橋・護岸・外壁）：codex のタイル画像を貼り、模様のコントラストと明るさだけを調整する（光を受ける）。
// BATTLE_REVIEW_CR_2：道の目地と摩耗のコントラストを落とし、面で見せる。明るさはグレースケールの目標値に合わせる。
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 uv_scale = vec2(1.0);
uniform float contrast = 1.0;      // 1 = そのまま、0.5 = 平均との差を半分に
uniform float brightness = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_amount = 0.0;   // 明るさを保ったまま tint の色相に寄せる量
uniform bool cutout = false;

void fragment() {
	vec2 uv = UV * uv_scale;
	vec4 c = texture(tex, uv);
	vec3 avg = textureLod(tex, uv, 10.0).rgb;
	vec3 col = avg + (c.rgb - avg) * contrast;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, tint.rgb * l / max(dot(tint.rgb, vec3(0.299, 0.587, 0.114)), 0.01), tint_amount);
	ALBEDO = col * brightness;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (cutout) {
		ALPHA = c.a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	}
}
