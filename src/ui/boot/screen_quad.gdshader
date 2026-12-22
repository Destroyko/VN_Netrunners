shader_type canvas_item;
// Натянуть экран ПК (буфер загрузки) на монитор в перспективе: точка на экране игрока →
// обратная гомография → точка в буфере. Вне монитора ничего не рисуем.

uniform mat3 screen_to_uv;
uniform vec2 view_size;

const int SAMPLES = 4;

vec2 to_uv(vec2 point) {
	vec3 q = screen_to_uv * vec3(point, 1.0);
	return q.xy / q.z;
}

void fragment() {
	// Монитор на экране мельче буфера: среднее по пикселю, иначе буквы издалека рассыпаются. Точки
	// вне монитора в среднее не идут, их доля — прозрачность: край ровный, без лесенки.
	vec3 sum = vec3(0.0);
	float inside = 0.0;
	for (int y = 0; y < SAMPLES; y++) {
		for (int x = 0; x < SAMPLES; x++) {
			vec2 shift = (vec2(float(x), float(y)) + 0.5) / float(SAMPLES) - 0.5;
			vec2 uv = to_uv(UV * view_size + shift);
			if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
				sum += texture(TEXTURE, uv).rgb;
				inside += 1.0;
			}
		}
	}
	if (inside == 0.0) {
		discard;
	}
	COLOR = vec4(sum / inside, inside / float(SAMPLES * SAMPLES));
}
