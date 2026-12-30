shader_type canvas_item;
// Название игры: снизу раскалённый металл, к верху он остывает в пепел.

uniform sampler2D noise : repeat_enable, filter_linear;
uniform float top = 0.0;
uniform float bottom = 80.0;

varying vec2 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	float height = clamp((place.y - top) / (bottom - top), 0.0, 1.0);
	float breath = texture(noise, place * 0.0016 + vec2(TIME * 0.012, -TIME * 0.02)).r - 0.5;
	float fine = texture(noise, place * 0.006 - vec2(0.0, TIME * 0.03)).b - 0.5;
	float heat = height + breath * 0.9 + fine * 0.18;
	vec3 color = mix(vec3(0.86, 0.8, 0.74), vec3(0.93, 0.36, 0.1), smoothstep(0.2, 0.6, heat));
	color = mix(color, vec3(1.0, 0.8, 0.4), smoothstep(0.62, 1.05, heat));
	COLOR.rgb = color;
}
