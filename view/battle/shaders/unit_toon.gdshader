// 3D ユニット（膨らませたパーツのスキンメッシュ）：手描きテクスチャ＋2 段のトゥーン陰影＋陣営色のリムライト。
// 輪郭はテクスチャのアルファで切る（alpha scissor）。白飛び（被弾）と分解（死亡）はインスタンスごと。
shader_type spatial;
render_mode depth_draw_opaque, cull_back, specular_disabled, ambient_light_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform float shade_dark = 0.44;     // 影側の明るさ（主光源の寄与）
uniform float shade_lit = 0.72;      // 日向側
uniform vec3 ambient = vec3(0.33, 0.34, 0.41);
uniform float rim_power = 5.0;
uniform float rim_strength = 0.22;

instance uniform vec4 team_color : source_color = vec4(0.39, 0.85, 0.96, 1.0);
instance uniform float flash = 0.0;
instance uniform float dissolve = 0.0;
instance uniform vec4 tint = vec4(1.0, 1.0, 1.0, 0.0);

void fragment() {
	vec4 c = texture(atlas, UV);
	if (c.a < 0.5) {
		discard;
	}
	if (dissolve > 0.0) {
		float n = texture(noise, UV * 3.0).r;
		if (n < dissolve * 1.05) {
			discard;
		}
	}
	vec3 col = mix(c.rgb, tint.rgb, tint.a);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = col * ambient + team_color.rgb * rim * rim_strength + vec3(flash) * 0.9;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float ramp = smoothstep(-0.05, 0.2, ndl) * mix(0.35, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade_dark, shade_lit, ramp);
}
