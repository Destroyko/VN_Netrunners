shader_type canvas_item;
// Силуэт пользователя в круге. Шейдером, а не draw_circle: край сглажен при любом размере окна.

uniform vec4 disc : source_color;
uniform vec4 figure : source_color;

float cover(float edge) {
	return clamp(0.5 - edge / max(fwidth(edge), 0.0001), 0.0, 1.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float head = length(p - vec2(0.0, -0.24)) - 0.33;
	float shoulders = max((length((p - vec2(0.0, 0.74)) / vec2(0.6, 0.5)) - 1.0) * 0.5, length(p) - 0.92);
	float body = cover(min(head, shoulders)) * figure.a;
	float back = cover(length(p) - 0.99) * disc.a;
	float alpha = body + back * (1.0 - body);
	COLOR = vec4(mix(disc.rgb, figure.rgb, body / max(alpha, 0.0001)), alpha);
}
