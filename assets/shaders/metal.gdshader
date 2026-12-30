shader_type spatial;
// Металл: потёртые блестящие кромки, матовая окалина в углублениях, отпечатки и нагар.

#include "world.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float bump_scale = 1.0;
uniform float tiles = 1.0;
uniform float roughness = 0.5;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * tiles;
	float grain = texture(tone, uv).r;
	vec3 pbr = texture(orm, uv).rgb;
	float smudge = texture(world_noise, UV * 1.1 + 0.4).r;
	float soot = texture(world_noise, UV * 0.7).g;
	// Оттенок вершин ярче на фасках и темнее в щелях.
	float edge = COLOR.r * 1.5;
	float bare = clamp(smoothstep(0.95, 1.35, edge + (grain - 0.6) * 0.5) + (smudge - 0.5) * 0.3, 0.0, 1.0);
	float scale_ = smoothstep(0.4, 1.1, soot * 0.7 + (1.0 - grain) * 0.45 + (0.85 - edge) * 0.35);
	vec3 color = albedo.rgb * COLOR.rgb * mix(0.75, 1.0, grain) * 1.7;
	color = mix(color, color * vec3(0.55, 0.42, 0.34), scale_ * 0.3);
	ALBEDO = color * mix(1.0, 1.25, bare) * sun_through_clouds(world);
	METALLIC = mix(0.78, 0.4, scale_);
	float wet = wetness * outside(world);
	ROUGHNESS = mix(clamp(mix(roughness, roughness * 0.62, bare) + (smudge - 0.5) * 0.14 + scale_ * 0.25 + (pbr.g - 0.5) * 0.3, 0.14, 0.95), 0.2, wet * 0.7);
	AO = pbr.r;
	AO_LIGHT_AFFECT = 0.3;
	NORMAL_MAP = texture(bump, uv).rgb;
	NORMAL_MAP_DEPTH = bump_scale * (0.6 + scale_ * 0.6);
}
