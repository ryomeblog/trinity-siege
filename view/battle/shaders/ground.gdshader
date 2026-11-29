shader_type spatial;
// 地面：草地（4m リピート）＋自陣シアン／敵陣クリムゾンのグラデーション＋金の縁（wireframes の .plane）。
render_mode unshaded, cull_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 repeat = vec2(5.0, 9.0);
uniform vec2 size_m = vec2(20.0, 36.0);
uniform vec4 enemy_tint : source_color = vec4(1.0, 0.239, 0.369, 0.18);
uniform vec4 ally_tint : source_color = vec4(0.373, 0.827, 1.0, 0.16);
uniform vec4 border : source_color = vec4(0.91, 0.78, 0.48, 0.9);
uniform float tint_span = 0.4;

void fragment() {
	vec3 c = texture(tex, UV * repeat).rgb;
	float e = 1.0 - smoothstep(0.0, tint_span, UV.y);
	float a = smoothstep(1.0 - tint_span, 1.0, UV.y);
	c = mix(c, enemy_tint.rgb, e * enemy_tint.a);
	c = mix(c, ally_tint.rgb, a * ally_tint.a);
	vec2 d = min(UV, 1.0 - UV) * size_m;
	float b = 1.0 - smoothstep(0.0, 0.12, min(d.x, d.y));
	c = mix(c, border.rgb, b * border.a);
	ALBEDO = c;
}
