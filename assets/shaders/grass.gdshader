shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Травинки: темнее у земли, светлее на кончике, качаются на ветру.

uniform vec3 root_color : source_color = vec3(0.13, 0.25, 0.07);
uniform vec3 tip_color : source_color = vec3(0.23, 0.38, 0.1);
uniform float wind = 0.035;

varying float tone;

void vertex() {
	vec3 place = MODEL_MATRIX[3].xyz;
	float gust = sin(TIME * 1.3 + place.x * 0.5 + place.z * 0.35) + 0.4 * sin(TIME * 3.7 + place.x * 2.1);
	vec3 sway = vec3(wind * gust, 0.0, wind * 0.4 * gust) * UV.y * UV.y;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * sway;
	tone = 0.85 + 0.3 * fract(sin(dot(place.xz, vec2(12.99, 78.23))) * 437.5);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(root_color, tip_color, UV.y) * tone;
	ROUGHNESS = 1.0;
}
