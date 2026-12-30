shader_type spatial;
// Кожа: рассеивание света внутри, поры, блеск на лбу и носу, просвечивающие уши.

#include "world.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float bump_scale = 0.5;
uniform float tiles = 9.0;
uniform float roughness = 0.9;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * tiles;
	float near = smoothstep(4.0, 0.9, length(VERTEX));
	float pore = texture(tone, uv).r;
	float oil = texture(world_noise, UV * 3.0).g;
	vec3 color = albedo.rgb * COLOR.rgb * mix(0.6, pore, near);
	ALBEDO = color * sun_through_clouds(world);
	NORMAL_MAP = texture(bump, uv).rgb;
	NORMAL_MAP_DEPTH = bump_scale * near;
	float wet = wetness * outside(world);
	ROUGHNESS = mix(mix(0.62, 0.42, smoothstep(0.35, 0.7, oil)), 0.25, wet);
	SPECULAR = 0.42;
	SSS_STRENGTH = 0.28;
	BACKLIGHT = vec3(0.16, 0.035, 0.02);
	RIM = 0.12;
	RIM_TINT = 0.6;
}
