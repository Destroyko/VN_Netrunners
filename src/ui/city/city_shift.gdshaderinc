// Общее для плана, машин и билбордов: у плана с картой сдвига (<план>_shift.png) ближний край земли
// едет быстрее дальнего. Весь план уже сдвинут узлом на свой ход, здесь только добавка к нему.
uniform sampler2D shift_map : filter_linear, repeat_disable;
uniform bool has_shift = false;
// Сдвиг плана от середины, точки слоя.
uniform float offset = 0.0;
uniform vec2 layer_size = vec2(1.0);

float extra_shift(vec2 uv) {
	return has_shift ? offset * (textureLod(shift_map, uv, 0.0).r * 1.5 - 0.5) : 0.0;
}
