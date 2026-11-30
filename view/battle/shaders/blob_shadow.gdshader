shader_type spatial;
// 足元の影：codex の blob_shadow（白い丸いぼかし）を暗い色で地面に平置き。濃さは instance uniform（落下中は薄く）。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform vec4 color : source_color = vec4(0.02, 0.03, 0.08, 1.0);
instance uniform float strength = 0.55;

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = color.rgb;
	ALPHA = max(c.r, max(c.g, c.b)) * c.a * strength;
}
