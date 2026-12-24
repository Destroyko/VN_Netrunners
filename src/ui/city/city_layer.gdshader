shader_type canvas_item;
render_mode blend_premul_alpha;
// План города: тёмная основа плюс огни. Кому принадлежит огонь, говорит id: R — квартал, G — группа,
// B — вид (0 постоянный, 1 окно, 2 красный огонь, 3 билборд). Формат — docs/art/city-scene.md.

#include "city_shift.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform sampler2D id_map : filter_nearest, repeat_disable;
uniform bool has_light = false;
// Без номеров (зарево на небе) свет общий: яркость — доля ещё горящего города.
uniform bool has_id = true;
uniform float clock = 0.0;
// Доля живых окон от обычной: на дальних планах окно мельче точки, и мигание выглядело бы рябью.
uniform float twinkle = 1.0;
uniform float levels[16];

const float REFLECTED = 0.075;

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

// Огонь одной точки картинки с учётом своего окна и света квартала.
vec3 lit(ivec2 at, ivec2 last) {
	at = clamp(at, ivec2(0), last);
	vec3 light = texelFetch(light_map, at, 0).rgb;
	vec3 id = floor(texelFetch(id_map, at, 0).rgb * 255.0 + 0.5);
	float level = levels[int(min(id.r, 15.0))];
	float street = smoothstep(0.0, 0.8, level);
	if (id.b == 1.0) {
		// При погасании окна гаснут кусками, а не всем кварталом разом.
		float turn = 0.12 + 0.7 * hash(vec2(id.g + 13.0, id.r));
		float power = window(id.g, id.r) * smoothstep(turn - 0.06, turn + 0.06, level);
		// Слабый отсвет улицы на стене остаётся и у тёмного окна, иначе оно чернее стены вокруг.
		return mix(min(light, vec3(REFLECTED)) * street, light, power);
	}
	if (id.b == 2.0) {
		return light * beacon(id.g, id.r) * smoothstep(0.0, 0.3, level);
	}
	if (id.b == 3.0) {
		return light * (0.93 + 0.07 * sin(clock * 0.7 + id.g)) * smoothstep(0.3, 0.6, level);
	}
	return light * street;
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
	if (has_light && !has_id) {
		light = texture(light_map, uv).rgb * levels[0];
	} else if (has_light) {
		// Сглаживаем уже погашенный свет: номера смешивать нельзя, а по целым точкам край окна рубленый.
		vec2 size = vec2(textureSize(light_map, 0));
		vec2 point = uv * size - 0.5;
		ivec2 at = ivec2(floor(point));
		ivec2 last = ivec2(size) - 1;
		vec2 part = fract(point);
		light = mix(
			mix(lit(at, last), lit(at + ivec2(1, 0), last), part.x),
			mix(lit(at + ivec2(0, 1), last), lit(at + ivec2(1, 1), last), part.x),
			part.y);
	}
	COLOR = vec4(base.rgb * base.a + light, base.a);
}
