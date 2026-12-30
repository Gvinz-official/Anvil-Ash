shader_type spatial;
// Дальний рельеф: луг на пологом, скала на крутом. Тени облаков и дождь — как у всего мира.

#include "world.gdshaderinc"

uniform vec4 grass_color : source_color = vec4(0.36, 0.52, 0.27, 1.0);
uniform vec4 rock_color : source_color = vec4(0.5, 0.49, 0.47, 1.0);
uniform sampler2D grass_tone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_tone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world;
varying vec3 slope_normal;

void vertex() {
	world = VERTEX;
	slope_normal = NORMAL;
}

// Скалу красят с двух сторон и сверху, чтобы на обрывах не было потёков.
float rock_grain(vec3 at, vec3 weight) {
	return texture(rock_tone, at.zy).r * weight.x + texture(rock_tone, at.xz).r * weight.y + texture(rock_tone, at.xy).r * weight.z;
}

void fragment() {
	vec3 normal = normalize(slope_normal);
	vec3 weight = abs(normal);
	weight /= weight.x + weight.y + weight.z;
	float broad = texture(world_noise, world.xz * 0.004).r;
	float patchy = texture(world_noise, world.xz * 0.019).g;
	float steep = 1.0 - normal.y;
	float rock = smoothstep(0.13, 0.27, steep + (patchy - 0.5) * 0.16 + smoothstep(55.0, 120.0, world.y) * 0.1);

	vec3 grass = grass_color.rgb * texture(grass_tone, world.xz * 0.12).rgb * mix(0.8, 1.15, texture(grass_tone, world.xz * 0.017).r);
	grass *= meadow_tint(world.xz) * mix(0.8, 1.15, smoothstep(0.3, 0.7, broad));
	float grain = rock_grain(world * 0.05, weight) * mix(0.75, 1.15, rock_grain(world * 0.011 + 0.3, weight));
	// Пласты породы.
	float layers = texture(world_noise, vec2(world.y * 0.03 + patchy * 0.12, 0.3)).r;
	vec3 stone = rock_color.rgb * grain * mix(0.72, 1.15, smoothstep(0.35, 0.65, layers));

	vec3 color = mix(grass, stone, rock) * sun_through_clouds(world);
	color *= mix(1.0, 0.66, wetness);
	ALBEDO = color;
	ROUGHNESS = mix(mix(0.95, 0.85, rock), 0.55, wetness * 0.7);
	SPECULAR = 0.25;
}
