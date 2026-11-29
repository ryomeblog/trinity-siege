shader_type canvas_item;
// 遠景（2D の TextureRect 用）：矩形の下端に向けてフェードし、cloud_noise をゆっくり流す（ART_DIRECTION §8）。
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform float fade_start = 0.4;
uniform float cloud_alpha = 0.10;
uniform float rect_h = 420.0;
varying float ly;

void vertex() {
	ly = VERTEX.y / max(rect_h, 1.0);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float n = texture(clouds, UV * vec2(2.0, 1.0) + vec2(TIME * 0.006, 0.0)).r;
	c.rgb += vec3(n) * cloud_alpha * (1.0 - ly);
	c.a *= 1.0 - smoothstep(fade_start, 1.0, ly);
	COLOR = c * COLOR;
}
