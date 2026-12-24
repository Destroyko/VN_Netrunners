shader_type canvas_item;
// Обработка готового кадра города: чуть мягче контуры, контраст и насыщенность, зерно как на фонах комнат.
// Работает на картинке буфера: меню и титры лежат выше и остаются чёткими.

// Размытие в точках кадра высотой 1080.
uniform float soft = 0.0;
uniform float black = 0.0;
// 0 — как есть, 1 — полная S-кривая.
uniform float contrast = 0.0;
uniform float saturation = 1.0;
// Разброс яркости зерна, в долях (фоны комнат — 0,004, docs/art/blender-scenes.md).
uniform float grain = 0.0;
uniform float clock = 0.0;

const float GRAIN_RATE = 12.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec3 color = texture(TEXTURE, UV).rgb;
	if (soft > 0.0) {
		// Девять чтений с весами 4-2-1: гладко и без двоения контура.
		vec2 step_uv = TEXTURE_PIXEL_SIZE * soft / (TEXTURE_PIXEL_SIZE.y * 1080.0);
		vec2 x = vec2(step_uv.x, 0.0);
		vec2 y = vec2(0.0, step_uv.y);
		vec3 side = texture(TEXTURE, UV + x).rgb + texture(TEXTURE, UV - x).rgb + texture(TEXTURE, UV + y).rgb + texture(TEXTURE, UV - y).rgb;
		vec3 corner = texture(TEXTURE, UV + x + y).rgb + texture(TEXTURE, UV + x - y).rgb + texture(TEXTURE, UV - x + y).rgb + texture(TEXTURE, UV - x - y).rgb;
		color = (color * 4.0 + side * 2.0 + corner) / 16.0;
	}
	color = clamp((color - black) / (1.0 - black), 0.0, 1.0);
	color = mix(color, color * color * (3.0 - 2.0 * color), contrast);
	color = mix(vec3(dot(color, vec3(0.299, 0.587, 0.114))), color, saturation);
	// Сумма двух случайных — треугольное распределение, разброс 0,408 от размаха.
	vec2 at = floor(FRAGCOORD.xy) + mod(floor(clock * GRAIN_RATE), 64.0) * vec2(17.0, 59.0);
	color += (hash(at) + hash(at + 131.0) - 1.0) * grain / 0.408;
	COLOR = vec4(color, 1.0);
}
