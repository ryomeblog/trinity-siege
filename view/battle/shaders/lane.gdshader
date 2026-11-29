shader_type spatial;
// レーン：石畳（4m リピート）＋縁の金線。
render_mode unshaded, cull_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 repeat = vec2(1.0, 9.0);
uniform vec4 border : source_color = vec4(0.91, 0.78, 0.48, 0.35);

void fragment() {
	vec3 c = texture(tex, UV * repeat).rgb;
	float dx = min(UV.x, 1.0 - UV.x) * 4.0;
	float b = 1.0 - smoothstep(0.0, 0.06, dx);
	ALBEDO = mix(c, border.rgb, b * border.a);
}
