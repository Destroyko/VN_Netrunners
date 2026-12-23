shader_type canvas_item;
render_mode blend_premul_alpha;
// План города: тёмная основа плюс огни. Кому принадлежит огонь, говорит id: R — квартал, G — группа,
// B — вид (0 постоянный, 1 окно, 2 красный огонь, 3 билборд). Формат — docs/art/city-scene.md.

#include "city_shift.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform sampler2D id_map : filter_nearest, repeat_disable;
uniform bool has_light = false;
uniform float clock = 0.0;
// Доля живых окон от обычной: на дальних планах окно мельче точки, и мигание выглядело бы рябью.
uniform float twinkle = 1.0;
uniform float levels[16];

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Большинство окон просто горит. Остальные живут своим кругом в минуту-две: загорелись, погорели, погасли.
float window(float group, float district) {
	float a = hash(vec2(group, district));
	float b = hash(vec2(group + 71.0, district + 3.0));
	if (a > 0.45 * twinkle) {
		return 1.0;
	}
	float t = fract(clock / mix(45.0, 110.0, b) + a * 7.0);
	float soft = 0.006;
	return smoothstep(0.0, soft, t) * (1.0 - smoothstep(0.55, 0.55 + soft, t));
}

float beacon(float group, float district) {
	float t = fract(clock / mix(2.6, 3.8, hash(vec2(group, district))) + group / 256.0);
	return 0.12 + 0.88 * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.30, 0.55, t));
}

void fragment() {
	vec2 uv = UV;
	if (has_shift) {
		// Обратный поиск: какая точка плана приехала сюда. Карта плавная, двух шагов хватает.
		uv.x = UV.x - extra_shift(UV) / layer_size.x;
		uv.x = UV.x - extra_shift(uv) / layer_size.x;
	}
	vec4 base = texture(TEXTURE, uv);
	vec3 light = vec3(0.0);
	if (has_light) {
		light = texture(light_map, uv).rgb;
		vec3 id = floor(texture(id_map, uv).rgb * 255.0 + 0.5);
		float level = levels[int(min(id.r, 15.0))];
		float power;
		if (id.b == 1.0) {
			// При погасании окна гаснут кусками, а не всем кварталом разом.
			float turn = 0.12 + 0.7 * hash(vec2(id.g + 13.0, id.r));
			power = window(id.g, id.r) * smoothstep(turn - 0.06, turn + 0.06, level);
		} else if (id.b == 2.0) {
			power = beacon(id.g, id.r) * smoothstep(0.0, 0.3, level);
		} else if (id.b == 3.0) {
			power = (0.93 + 0.07 * sin(clock * 0.7 + id.g)) * smoothstep(0.3, 0.6, level);
		} else {
			power = smoothstep(0.0, 0.8, level);
		}
		light *= power;
	}
	COLOR = vec4(base.rgb * base.a + light, base.a);
}
