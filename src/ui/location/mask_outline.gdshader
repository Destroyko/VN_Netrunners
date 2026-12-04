shader_type canvas_item;
// Обводка силуэта по маске предмета (mask_button.gd): линия по краю снаружи, мягкий ореол за ней
// и лёгкий тон внутри. Маска — белое на прозрачном, той же камерой, что фон.
// Кольца выборок — прямо в fragment(): встроенную TEXTURE нельзя передать в свою функцию.

uniform vec4 line_color : source_color = vec4(0.91, 0.48, 0.18, 1.0);
uniform float width = 2.0;        // толщина линии, пиксели маски
uniform float halo = 6.0;         // ширина ореола, пиксели маски
uniform float fill = 0.08;        // тон внутри силуэта
uniform float strength = 0.0;     // 0 — не видно, 1 — полностью (плавное появление)

void fragment() {
	float inside = texture(TEXTURE, UV).a;
	float near = 0.0;
	float far = 0.0;
	for (int i = 0; i < 16; i++) {
		float a = 6.2831853 * float(i) / 16.0;
		vec2 dir = vec2(cos(a), sin(a)) * TEXTURE_PIXEL_SIZE;
		near = max(near, texture(TEXTURE, UV + dir * width).a);
		far = max(far, texture(TEXTURE, UV + dir * halo).a);
	}
	float edge = clamp(near - inside, 0.0, 1.0);
	float glow = clamp(far - inside, 0.0, 1.0) * 0.3;
	float alpha = max(edge, glow) + inside * fill;
	COLOR = vec4(line_color.rgb, clamp(alpha, 0.0, 1.0) * strength);
}
