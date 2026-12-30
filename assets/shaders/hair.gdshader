shader_type spatial;
render_mode cull_disabled, alpha_to_coverage_and_one;
// Волосы: карточки с прядями и вытянутый блик поперёк них.

#include "world.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
// Блеск волос; у соломы его почти нет.
uniform float sheen = 1.0;
uniform sampler2D strands : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world;
// Сплошные детали (коса, ресницы) помечены нулевой прозрачностью вершин.
varying float solid;

void vertex() {
	solid = 1.0 - COLOR.a;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 strand = texture(strands, UV);
	vec3 color = albedo.rgb * COLOR.rgb * strand.rgb;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = color * sun_through_clouds(world);
	ALPHA = solid > 0.5 ? 1.0 : strand.a;
	ALPHA_SCISSOR_THRESHOLD = 0.32;
	ALPHA_ANTIALIASING_EDGE = 0.2;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(strands, 0));
	ROUGHNESS = mix(mix(0.95, 0.58, sheen), 0.35, wetness * outside(world));
	SPECULAR = 0.3 * sheen;
	BACKLIGHT = color * 0.35 * sheen;
	RIM = 0.15 * sheen;
	RIM_TINT = 0.9;
}
