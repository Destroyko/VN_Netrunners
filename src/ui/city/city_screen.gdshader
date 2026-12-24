shader_type canvas_item;
// Билборд со сменой картинок: одна плавно перетекает в другую.

#include "city_shift.gdshaderinc"

uniform sampler2D next_image : filter_linear, repeat_disable;
uniform float blend = 0.0;
uniform float level = 1.0;

void vertex() {
	VERTEX.x += extra_shift(VERTEX / layer_size);
}

void fragment() {
	vec3 image = mix(texture(TEXTURE, UV).rgb, texture(next_image, UV).rgb, blend);
	COLOR = vec4(image * smoothstep(0.3, 0.6, level), 1.0);
}
