shader_type spatial;
// Вода и масло для закалки: сквозь них видно заготовку.

#include "water.gdshaderinc"

void fragment() {
	vec3 normal = water_normal(NORMAL, VIEW_MATRIX, TIME);
	float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(dot(normal, VIEW), 0.0, 1.0), 5.0);
	float foam = smoothstep(0.6, 0.78, texture(world_noise, world.xz * 1.7 + TIME * 0.12).b) * agitation;
	NORMAL = normal;
	ALBEDO = mix(tint.rgb, vec3(0.75), foam * 0.6);
	ALPHA = clamp(tint.a + fresnel * 0.4 + foam * 0.4, 0.0, 1.0);
	ROUGHNESS = mix(gloss, 0.6, foam);
	EMISSION = water_reflection(normal, VIEW, INV_VIEW_MATRIX) * mix(0.15, 1.0, fresnel);
}
