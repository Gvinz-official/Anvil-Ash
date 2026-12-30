shader_type spatial;
// Окна и фонари: днём на улице стекло отражает небо, к ночи разгорается.

#include "world.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0, 0.8, 0.45, 1.0);
uniform vec4 emission : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform float energy = 1.5;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float open_air = outside(world);
	float lit = mix(1.0, lamp_level, open_air);
	float flicker = 0.93 + 0.07 * sin(TIME * 6.0 + dot(floor(world.xz * 0.7), vec2(3.7, 5.1))) * sin(TIME * 2.3);
	float fresnel = 0.05 + 0.95 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	vec3 bounce = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	vec3 glass = sky_reflection(normalize(bounce + vec3(0.0, 0.2, 0.0)));
	ALBEDO = mix(vec3(0.05, 0.07, 0.09), albedo.rgb * COLOR.rgb, lit);
	ROUGHNESS = 0.15;
	EMISSION = emission.rgb * energy * lit * flicker + glass * (0.22 + fresnel) * (1.0 - lit) * open_air;
}
