shader_type canvas_item;
// Обои чужого ПК: рисунок обычной ОС, перекрашенный в цвет узла (`desktop.wallpaper`).
// Картинка одна на всех, а оттенок у каждого владельца свой.

uniform vec3 tint;

void fragment() {
	float light = dot(texture(TEXTURE, UV).rgb, vec3(0.3, 0.59, 0.11));
	vec3 low = tint * 0.45;
	vec3 high = mix(tint, vec3(1.0, 0.95, 0.86), 0.38);
	COLOR = vec4(mix(low, high, smoothstep(0.12, 0.95, light)), 1.0);
}
