shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Травинки: темнее у земли, светлее на кончике, ложатся под порывами и под ногами.

#include "world.gdshaderinc"

uniform vec3 root_color : source_color = vec3(0.13, 0.25, 0.07);
uniform vec3 tip_color : source_color = vec3(0.31, 0.46, 0.15);
uniform float wind = 0.035;

varying vec3 tint;
varying float bend;
varying vec3 petal;

void vertex() {
	vec3 place = MODEL_MATRIX[3].xyz;
	float push = gust(place.xz, TIME);
	float sway = sin(TIME * 1.6 + place.x * 0.5 + place.z * 0.35) + 0.4 * sin(TIME * 3.7 + place.x * 2.1);
	float force = wind * wind_strength * (sway * 0.6 + push * 2.6);
	vec3 move = vec3(force, -abs(force) * 0.35, force * 0.4);
	// Игрок раздвигает траву.
	vec2 away = place.xz - player_position.xz;
	float near = smoothstep(0.75, 0.15, length(away));
	move += vec3(normalize(away + 0.001) * 0.11, -0.05).xzy * near;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * move * UV.y * UV.y;
	bend = clamp(push, 0.0, 1.0);
	float each = 0.85 + 0.3 * fract(sin(dot(place.xz, vec2(12.99, 78.23))) * 437.5);
	// Соседние цветы одного вида: цвет держится на пятне в пару метров.
	float kind = fract(texture(world_noise, place.xz * 0.045 + 0.13).g * 7.0 + 0.12 * each);
	petal = kind < 0.3 ? vec3(0.8, 0.78, 0.7) : (kind < 0.55 ? vec3(0.8, 0.5, 0.05) : (kind < 0.8 ? vec3(0.16, 0.2, 0.62) : vec3(0.62, 0.05, 0.06)));
	petal *= sun_through_clouds(place) * each;
	tint = meadow_tint(place.xz) * each * sun_through_clouds(place);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 color = mix(root_color, tip_color * (1.0 + 0.3 * bend), UV.y) * tint;
	color = mix(petal * smoothstep(0.88, 0.97, UV.y) + vec3(0.25, 0.16, 0.01) * smoothstep(0.96, 0.92, UV.y), color, COLOR.r);
	ALBEDO = color * mix(1.0, 0.7, wetness);
	ROUGHNESS = 1.0;
	// Против солнца кончики светятся насквозь.
	vec3 view = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float against = pow(max(dot(-view, sun_direction), 0.0), 4.0);
	EMISSION = color * sun_tint.rgb * against * UV.y * 0.45 * (1.0 - cloud_cover * 0.5);
}
