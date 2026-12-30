shader_type spatial;
render_mode cull_disabled;
// Листва: качается на ветру, просвечивает против солнца.

#include "world.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tone : source_color, repeat_enable, filter_linear_mipmap;
uniform float tiles = 1.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * leaf_sway(world, TIME);
}

void fragment() {
	vec3 color = albedo.rgb * COLOR.rgb * texture(tone, UV * tiles).rgb;
	color *= mix(vec3(1.0), meadow_tint(world.xz * 0.6), 0.6);
	color *= sun_through_clouds(world);
	float wet = wetness * outside(world);
	ALBEDO = color * mix(1.0, 0.72, wet);
	ROUGHNESS = mix(0.95, 0.4, wet);
	SPECULAR = 0.25;
	BACKLIGHT = color * vec3(0.55, 0.6, 0.2);
}
