shader_type spatial;
// Вода в вёдрах, бочках и колодце.

#include "water.gdshaderinc"

void fragment() {
	vec3 normal = water_normal(NORMAL, VIEW_MATRIX, TIME);
	float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(dot(normal, VIEW), 0.0, 1.0), 5.0);
	NORMAL = normal;
	ALBEDO = tint.rgb;
	ROUGHNESS = gloss;
	// Небо уже отражено ниже, вместе с рябью.
	SPECULAR = 0.0;
	EMISSION = water_reflection(normal, VIEW, INV_VIEW_MATRIX) * mix(0.12, 1.0, fresnel);
}
