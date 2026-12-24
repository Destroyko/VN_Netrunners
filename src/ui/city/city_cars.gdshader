shader_type canvas_item;
render_mode blend_add;
// Огни машин: дорога делится на отрезки в метрах, в части отрезков едет точка света. Геометрию готовит CityLanes:
// UV.x — метры вдоль дороги, UV.y — поперёк, COLOR — куда смотрит машина, оживлённая ли дорога, номер дороги, ширина × 4.
// Свет квартала на машины не влияет: при погасании они едут на своих фарах.

#include "city_shift.gdshaderinc"

uniform float clock = 0.0;
// Доля машин от обычного потока.
uniform float traffic = 1.0;

// Поток и тихая улица: метров на машину, метров в секунду.
const vec2 BUSY = vec2(26.0, 14.0);
const vec2 QUIET = vec2(120.0, 7.0);
// Радиус огня: доля ширины дороги, но не мельче точки с небольшим.
const float GLOW = 0.085;
const float LEAST = 1.15;

const vec3 XENON = vec3(0.80, 0.90, 1.0);
const vec3 WARM = vec3(1.0, 0.82, 0.56);
const vec3 TAIL = vec3(1.0, 0.09, 0.05);

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	VERTEX.x += extra_shift(VERTEX / layer_size);
}

void fragment() {
	float facing = COLOR.r * 2.0 - 1.0;
	vec2 flow = COLOR.g > 0.5 ? BUSY : QUIET;
	float road = floor(COLOR.b * 255.0 + 0.5);
	float width = COLOR.a * 255.0 / 4.0;
	float path = UV.x - clock * flow.y * mix(0.85, 1.15, hash(vec2(road, 5.0)));
	float cell = floor(path / flow.x);
	// Машины идут пачками, как после светофора.
	float pack = hash(vec2(floor(cell / 7.0), road + 17.0));
	float there = step(hash(vec2(cell, road)), mix(0.35, 0.95, pack) * traffic);
	float place = (0.2 + 0.6 * hash(vec2(cell + 91.0, road))) * flow.x;
	// Метры в точки: вдоль дороги шаг сжат перспективой, поперёк полоса известной ширины.
	float band = max(width, 12.0);
	float unit = length(vec2(dFdx(UV.y), dFdy(UV.y))) * band;
	float metres = max(length(vec2(dFdx(UV.x), dFdy(UV.x))), 0.0001);
	float along = (path - cell * flow.x - place) * unit / metres;
	float across = (UV.y - 0.5) * band;
	float glow = max(LEAST, width * GLOW);
	float far = (along * along + across * across) / (glow * glow);
	float light = exp(-far) + 0.16 * exp(-far / 7.0);
	// Вдали огонь мельче точки: рисуем точку, но тусклее.
	light *= there * clamp(width * GLOW / LEAST, 0.5, 1.0) * (0.7 + 0.3 * hash(vec2(cell, road + 3.0)));
	vec3 lamp = hash(vec2(cell + 7.0, road)) < 0.72 ? XENON : WARM;
	vec3 tint = lamp * smoothstep(-0.12, 0.18, facing) + TAIL * 0.85 * smoothstep(0.12, -0.18, facing);
	COLOR = vec4(tint * light, 1.0);
}
