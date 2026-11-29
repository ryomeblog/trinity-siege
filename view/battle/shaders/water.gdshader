shader_type spatial;
// 川：water_noise を 2 方向にスクロール（0.02, 0.013 /s）、色 #0F3550〜#1D6A8F、縁を明るく（IMPLEMENTATION_PLAN §5.3）。
render_mode unshaded, cull_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 deep : source_color = vec4(0.059, 0.208, 0.314, 1.0);
uniform vec4 shallow : source_color = vec4(0.114, 0.416, 0.561, 1.0);
uniform vec4 rim : source_color = vec4(0.373, 0.827, 1.0, 1.0);
uniform vec2 repeat = vec2(5.0, 1.0);

void fragment() {
	vec2 uv = UV * repeat;
	float n1 = texture(noise, uv + vec2(TIME * 0.02, TIME * 0.013)).r;
	float n2 = texture(noise, uv * 1.7 - vec2(TIME * 0.013, TIME * 0.02)).r;
	float n = (n1 + n2) * 0.5;
	float mid = 1.0 - abs(UV.y - 0.5) * 2.0;
	vec3 c = mix(deep.rgb, shallow.rgb, clamp(mid * 0.8 + n * 0.5, 0.0, 1.0));
	float edge = smoothstep(0.7, 1.0, abs(UV.y - 0.5) * 2.0);
	c += rim.rgb * edge * 0.4;
	c += vec3(smoothstep(0.62, 0.8, n)) * 0.12;
	ALBEDO = c;
}
