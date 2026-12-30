shader_type spatial;
render_mode cull_disabled, alpha_to_coverage_and_one;
// Ветки деревьев на карточках. Нормали в модели общие для всей кроны.

#include "world.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D strands : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world;
varying vec3 crown;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * leaf_sway(world, TIME);
	crown = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec4 leaf = texture(strands, UV);
	vec3 color = albedo.rgb * COLOR.rgb * leaf.rgb * 1.9;
	color *= mix(vec3(1.0), meadow_tint(world.xz * 0.6), 0.6);
	color *= sun_through_clouds(world);
	float wet = wetness * outside(world);
	ALBEDO = color * mix(1.0, 0.72, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(crown), 0.0)).xyz);
	ALPHA = leaf.a;
	// Издалека мип-уровни съедают листья, порог ниже.
	ALPHA_SCISSOR_THRESHOLD = mix(0.42, 0.2, smoothstep(6.0, 40.0, length(VERTEX)));
	ALPHA_ANTIALIASING_EDGE = 0.2;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(strands, 0));
	ROUGHNESS = mix(0.8, 0.4, wet);
	SPECULAR = 0.25;
	BACKLIGHT = color * vec3(0.6, 0.65, 0.2);
}
