shader_type spatial;
// 戦場の床：codex の草原テクスチャを 2 スケールで重ね、ノイズ画像で明暗のムラを付ける（繰り返し感を消す）。
// 道・台座・川岸・橋は別の平面に codex の画像を貼る（arena.gd）。ここで形を描くことはしない。
// 色の調整だけ：陣地の端を陣営色にかすかに寄せる、サドンデスで紅く沈める。
render_mode cull_disabled;   // 光を受ける（主光源の影が落ちる）

uniform sampler2D meadow : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float meadow_m = 7.0;     // 草原テクスチャ 1 枚の大きさ（m）
uniform vec4 ally : source_color = vec4(0.373, 0.827, 1.0, 1.0);
uniform vec4 enemy : source_color = vec4(1.0, 0.239, 0.369, 1.0);
uniform vec4 sudden_col : source_color = vec4(0.75, 0.05, 0.12, 1.0);
uniform float sudden = 0.0;
uniform float brightness = 1.0;
uniform vec4 blue_grey : source_color = vec4(0.314, 0.341, 0.4, 1.0);   // #505766（BATTLE_REVIEW_CR_3 #9）
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = wpos.xz;
	vec3 g1 = texture(meadow, w / meadow_m).rgb;
	vec3 g2 = texture(meadow, w / (meadow_m * 2.3) + vec2(0.37, 0.61)).rgb;
	float big = texture(noise, w / 23.0).r;
	// 細かな明暗差を半分に（BATTLE_REVIEW_CR_2）し、青灰に寄せる
	vec3 g = mix(g1, g2, 0.35);
	vec3 avg = textureLod(meadow, w / meadow_m, 10.0).rgb;
	g = avg + (g - avg) * 0.5;
	float gl = dot(g, vec3(0.299, 0.587, 0.114));
	g = mix(g, blue_grey.rgb * gl / dot(blue_grey.rgb, vec3(0.299, 0.587, 0.114)), 0.9);
	vec3 col = g * (0.9 + big * 0.2) * brightness;
	vec3 tc = w.y > 0.0 ? ally.rgb : enemy.rgb;
	float end_w = smoothstep(9.0, 17.0, abs(w.y));
	col = mix(col, col * (0.75 + tc * 0.5), end_w * 0.3);
	if (sudden > 0.0) {
		float pulse = 0.5 + 0.5 * sin(TIME * 3.0 + big * 6.0);
		col = mix(col, col * vec3(1.0, 0.6, 0.62) * 0.8 + sudden_col.rgb * 0.05 * (0.5 + pulse * 0.5), sudden);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
