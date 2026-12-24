shader_type canvas_item;
// Дымка между планами: у горизонта и ниже, медленно плывёт. Шум готовый, на точку два чтения.

uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec4 tint : source_color = vec4(0.47, 0.33, 0.42, 1.0);
uniform float amount = 0.2;
uniform float clock = 0.0;
uniform float from_city = 0.0;
uniform float levels[16];
// Доля высоты кадра, с которой дымка начинается и где она гуще всего.
uniform float top = 0.36;
uniform float full = 0.62;

void fragment() {
	float drift = clock * 0.0011;
	float a = texture(noise, vec2(UV.x * 0.9 + drift, UV.y * 0.8)).r;
	float b = texture(noise, vec2(UV.x * 1.7 - drift * 0.6, UV.y * 1.9 + 0.37)).r;
	float body = smoothstep(top, full, UV.y) * (1.0 - 0.35 * smoothstep(full, 1.0, UV.y));
	COLOR = vec4(tint.rgb * mix(1.0, levels[0], from_city), amount * body * (0.35 + 1.3 * a * (0.4 + 0.6 * b) * 1.4));
}
