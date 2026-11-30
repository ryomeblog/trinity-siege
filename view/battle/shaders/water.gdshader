shader_type spatial;
// 川：codex の水面テクスチャ（water_surface）を 2 層、逆向きに流して重ね、ノイズ画像で揺らす。
// 明るい所（コースティクス・きらめき）は >1 にしてブルームで光らせる。岸際は少し暗く。サドンデスで紅く。
render_mode unshaded, cull_disabled;

uniform sampler2D water : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float tile_m = 5.0;
uniform vec4 sudden_col : source_color = vec4(0.85, 0.08, 0.18, 1.0);
uniform float sudden = 0.0;
uniform float brightness = 1.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = wpos.xz;
	float t = TIME;
	vec2 warp = vec2(texture(noise, w * 0.06 + vec2(t * 0.02, 0.0)).r, texture(noise, w * 0.06 + vec2(0.5, t * 0.017)).r) - 0.5;
	vec3 a = texture(water, (w + warp * 1.2) / tile_m + vec2(t * 0.045, 0.0)).rgb;
	vec3 b = texture(water, (w - warp * 0.9) / (tile_m * 1.37) + vec2(-t * 0.028, 0.31)).rgb;
	vec3 c = mix(a, b, 0.45) * brightness;
	float lum = max(c.r, max(c.g, c.b));
	c += c * smoothstep(0.55, 0.9, lum / brightness) * 0.6;
	float edge = abs(w.y) / 2.0;
	c *= 1.0 - smoothstep(0.75, 1.0, edge) * 0.4;
	if (sudden > 0.0) {
		c = mix(c, c * 0.45 + sudden_col.rgb * (0.2 + lum * 0.5), sudden * 0.8);
	}
	ALBEDO = c;
}
