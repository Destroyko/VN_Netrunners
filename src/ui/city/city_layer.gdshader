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
// Город без света под луной: ночная основа поднята и уведена в синеву, на небе звёзды.
uniform bool moonlit = false;
uniform bool is_sky = false;

const float REFLECTED = 0.075;
const vec3 MOON = vec3(0.62, 0.80, 1.12);
const float MOON_CITY = 3.6;
const float MOON_SKY = 1.5;
// Сторона клетки со звездой и где небо у горизонта их прячет, в точках кадра.
const float STAR_CELL = 26.0;
const float STAR_FADE = 480.0;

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

vec3 under_moon(vec3 base, vec2 at) {
	float grey = dot(base, vec3(0.30, 0.55, 0.15));
	vec3 color = mix(vec3(grey), base, 0.5) * MOON * (is_sky ? MOON_SKY : MOON_CITY);
	// Основа тёмная, ступени восьми бит после усиления видны: размываем их шумом.
	color += (hash(at) - 0.5) * (is_sky ? 1.5 : 3.6) / 255.0;
	return max(color, vec3(0.0));
}

vec3 stars(vec2 at) {
	vec2 cell = floor(at / STAR_CELL);
	float kind = hash(cell);
	vec2 place = (cell + 0.15 + 0.7 * vec2(hash(cell + 11.0), hash(cell + 37.0))) * STAR_CELL;
	float bright = pow(hash(cell + 53.0), 4.0);
	float size = mix(0.75, 1.25, bright);
	vec2 away = (at - place) / size;
	float shimmer = 0.85 + 0.15 * sin(clock * mix(0.6, 1.6, kind) + kind * 40.0);
	float light = exp(-dot(away, away)) * step(kind, 0.6) * mix(0.16, 0.8, bright) * shimmer;
	return mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.92, 0.82), hash(cell + 71.0)) * light * smoothstep(STAR_FADE, STAR_FADE * 0.3, at.y);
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
	if (moonlit) {
		vec2 at = uv * layer_size;
		base.rgb = under_moon(base.rgb, floor(at));
		if (is_sky) {
			light += stars(at);
		}
	}
	COLOR = vec4(base.rgb * base.a + light, base.a);
}
