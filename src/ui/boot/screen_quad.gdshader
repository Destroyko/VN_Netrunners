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
	vec2 uv = to_uv(UV * view_size);
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		discard;
	}
	// Монитор на экране мельче буфера: среднее по пикселю, иначе буквы издалека рассыпаются.
	vec4 sum = vec4(0.0);
	for (int y = 0; y < SAMPLES; y++) {
		for (int x = 0; x < SAMPLES; x++) {
			vec2 shift = (vec2(float(x), float(y)) + 0.5) / float(SAMPLES) - 0.5;
			sum += texture(TEXTURE, clamp(to_uv(UV * view_size + shift), 0.0, 1.0));
		}
	}
	COLOR = sum / float(SAMPLES * SAMPLES);
}
