// 3D ユニット（膨らませたパーツのスキンメッシュ）：手描きテクスチャ＋2 段のトゥーン陰影＋陣営色のリムライト。
// 輪郭はテクスチャのアルファで切る（alpha scissor）。白飛び（被弾）と分解（死亡）はインスタンスごと。
// 陣営色の面：頂点色 r = 1 のパーツ（rig.json parts[].team）のうち、色相が team_hue ± team_hue_w の画素を陣営色に置き換える。
// 半透明（味方に隠れた手前の味方を薄くする）は UnitRig がこのコードの「// FADE」を ALPHA に置き換えた版を使う。
shader_type spatial;
render_mode depth_draw_opaque, cull_back, specular_disabled, ambient_light_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform float shade_dark = 0.3;      // 影側の明るさ（主光源の寄与）。影:日向 ≒ 1:1.6
uniform float shade_lit = 0.72;      // 日向側
uniform vec3 ambient = vec3(0.33, 0.34, 0.41);
uniform float rim_power = 5.0;
uniform float rim_strength = 0.22;
uniform float team_hue = -1.0;       // 度。負なら陣営色の面なし
uniform float team_hue_w = 20.0;
uniform bool faction_surface = false;

instance uniform vec4 team_color : source_color = vec4(0.39, 0.85, 0.96, 1.0);
instance uniform float flash = 0.0;
instance uniform float dissolve = 0.0;
instance uniform vec4 tint = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform float fade = 1.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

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
	vec3 base = c.rgb;
	if (faction_surface) {
		base *= team_color.rgb;
	} else if (team_hue >= 0.0 && COLOR.r > 0.5) {
		vec3 hsv = rgb2hsv(base);
		float dh = abs(fract((hsv.x * 360.0 - team_hue) / 360.0 + 0.5) - 0.5) * 360.0;
		float k = (1.0 - smoothstep(team_hue_w * 0.7, team_hue_w, dh)) * smoothstep(0.25, 0.45, hsv.y);
		vec3 tc = team_color.rgb * clamp(hsv.z / 0.95, 0.0, 1.2);
		base = mix(base, tc, k * 0.9);
	}
	vec3 col = mix(base, tint.rgb, tint.a);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = col * ambient + team_color.rgb * rim * rim_strength + vec3(flash) * 0.9;
	// FADE
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float ramp = smoothstep(-0.05, 0.2, ndl) * mix(0.35, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade_dark, shade_lit, ramp);
}
