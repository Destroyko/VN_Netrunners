shader_type canvas_item;
render_mode blend_add;
// Огни машин: полоса дороги делится на отрезки, в части отрезков едет точка света. Геометрию готовит
// CityLanes: UV.x — путь вдоль дороги в точках, UV.y — поперёк, COLOR — квартал, направление, жребий, ширина × 4.

#include "city_shift.gdshaderinc"

uniform float clock = 0.0;
uniform float levels[16];

// В ширинах дороги: шаг между машинами, путь за секунду, радиус огня.
const float SPACING = 6.0;
const float SPEED = 1.3;
const float GLOW = 0.12;

varying flat vec4 lane;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	lane = COLOR;
	VERTEX.x += extra_shift(VERTEX / layer_size);
}

void fragment() {
	int district = int(lane.r * 255.0 + 0.5);
	bool away = lane.g > 0.5;
	float seed = floor(lane.b * 255.0 + 0.5);
	float width = lane.a * 255.0 / 4.0;
	float spacing = width * SPACING;
	// Точки линии идут по ходу движения, встречная полоса — отдельная линия.
	float path = UV.x - clock * SPEED * width;
	float cell = floor(path / spacing);
	float chance = hash(vec2(cell, seed));
	float place = (0.25 + 0.5 * hash(vec2(cell + 91.0, seed))) * spacing;
	float glow = max(1.2, width * GLOW);
	float along = (path - cell * spacing - place) / glow;
	float across = (UV.y - 0.5) * max(width, 6.0) / glow;
	float dot_light = exp(-(along * along + across * across)) * step(0.35, chance) * (0.5 + 0.5 * chance);
	vec3 tint = away ? vec3(1.0, 0.24, 0.16) : vec3(1.0, 0.90, 0.72);
	// В тёмном квартале остаются редкие машины: фары светят сами.
	float seen = max(step(0.8, chance), smoothstep(0.0, 0.8, levels[district]));
	COLOR = vec4(tint * dot_light * seen, 1.0);
}
