// Размытый и чуть притемнённый кадр под окном диалога (art/characters-in-scenes.md, «Фон диалога»):
// размытие делает движок, готовых размытых картинок нет. Читает то, что нарисовано под слоем окна.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// Лёгкое размытие (разработчик, 17.12.2026: «на 5–15 %»): комната узнаётся, окно читается. При lod
// выше ~1 на кадре видны квадраты уменьшенной копии.
uniform float lod = 0.6;
uniform float spread = 1.5;
uniform float dim = 0.85;

void fragment() {
	vec3 sum = vec3(0.0);
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			sum += textureLod(screen_tex, SCREEN_UV + vec2(float(x), float(y)) * SCREEN_PIXEL_SIZE * spread, lod).rgb;
		}
	}
	COLOR = vec4(sum / 25.0 * dim, 1.0);
}
