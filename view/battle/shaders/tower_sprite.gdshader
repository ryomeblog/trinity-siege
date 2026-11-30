shader_type spatial;
// 塔・浮遊コア・装飾のスプライト：Y 軸ビルボード。
//   enemy … シアン系の結晶だけを紅に変える（大理石と金はそのまま。陣営は明度と輪郭でも区別）
//   glow  … 結晶部分を発光させる（攻撃前のチャージ・脈動。>1 でブルーム）
//   crack … 亀裂から光が漏れる（崩壊の直前）　sink … 地面より下は描かない（崩れ落ちる演出）
//   flash … 被弾の白
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform bool enemy = false;
uniform vec4 enemy_color : source_color = vec4(1.0, 0.24, 0.37, 1.0);
uniform vec4 crack_color : source_color = vec4(1.0, 0.85, 0.55, 1.0);
// 白い布などを陣営色に染める量（旗）
uniform float cloth_tint = 0.0;
uniform vec4 cloth_color : source_color = vec4(0.37, 0.83, 1.0, 1.0);
instance uniform float flash = 0.0;
instance uniform vec4 flash_color : source_color = vec4(1.3, 1.3, 1.3, 1.0);
instance uniform float alpha = 1.0;
instance uniform float glow = 0.0;
instance uniform float crack = 0.0;
instance uniform float clip_y = -100.0;
instance uniform float flip = 1.0;
instance uniform float spin = 0.0;
varying float world_y;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void vertex() {
	VERTEX.x *= flip;
	VERTEX.xy = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * VERTEX.xy;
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
	world_y = (INV_VIEW_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0))).y;
}

void fragment() {
	if (world_y < clip_y) {
		discard;
	}
	vec4 c = texture(tex, UV);
	vec3 hsv = rgb2hsv(c.rgb);
	// 結晶らしさ：シアン〜青の色相で彩度があるもの
	float hue_w = smoothstep(0.08, 0.0, abs(hsv.x - 0.52)) ;
	hue_w = max(hue_w, smoothstep(0.12, 0.02, abs(hsv.x - 0.53)));
	float crystal = hue_w * smoothstep(0.18, 0.4, hsv.y) * smoothstep(0.35, 0.7, hsv.z);
	vec3 col = c.rgb;
	if (enemy) {
		vec3 e_hsv = rgb2hsv(enemy_color.rgb);
		vec3 shifted = hsv2rgb(vec3(e_hsv.x, clamp(hsv.y * 1.1, 0.0, 1.0), hsv.z));
		col = mix(col, shifted, crystal);
		// 紺のエナメルは少し赤紫に寄せて、遠目でも陣営が分かるように
		float navy = smoothstep(0.1, 0.0, abs(hsv.x - 0.63)) * smoothstep(0.2, 0.4, hsv.y) * (1.0 - smoothstep(0.35, 0.6, hsv.z));
		col = mix(col, hsv2rgb(vec3(0.97, hsv.y, hsv.z)), navy * 0.75);
	}
	if (cloth_tint > 0.0) {
		float white = (1.0 - smoothstep(0.08, 0.25, hsv.y)) * smoothstep(0.55, 0.85, hsv.z);
		col = mix(col, col * cloth_color.rgb * 1.15, white * cloth_tint);
	}
	col += col * crystal * glow * 1.6;
	if (crack > 0.0) {
		float n = texture(noise, UV * 2.5).r;
		float vein = 1.0 - smoothstep(0.0, 0.05 + crack * 0.06, abs(n - 0.5));
		col = mix(col, crack_color.rgb * (1.5 + crack * 1.5), vein * crack);
	}
	col = mix(col, flash_color.rgb, clamp(flash, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = c.a * alpha;
}
