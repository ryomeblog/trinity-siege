shader_type spatial;
// 戦場の外周（一段低い地面）：codex の outer_ground を暗く敷き、奥（敵陣の向こう）は透明にして遠景（backdrop）へ溶かす。
// 戦場から離れるほど暗くする（視線を戦場に集める）。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_opaque;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tile_m = 8.0;
uniform vec4 tint : source_color = vec4(0.62, 0.66, 0.76, 1.0);
uniform float fade_z0 = -22.0;   // ここから奥へ透明になり始める
uniform float fade_z1 = -40.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 岩肌の細部コントラストを 30% 落とす（BATTLE_REVIEW_CR_3 #9）
	vec3 raw = texture(tex, wpos.xz / tile_m).rgb;
	vec3 avg = textureLod(tex, wpos.xz / tile_m, 10.0).rgb;
	vec3 c = (avg + (raw - avg) * 0.7) * tint.rgb;
	float d = max(abs(wpos.x) - 11.0, 0.0) + max(abs(wpos.z) - 19.0, 0.0);
	c *= mix(1.0, 0.7, smoothstep(0.0, 14.0, d));
	ALBEDO = c;
	ALPHA = smoothstep(fade_z1, fade_z0, wpos.z);
}
