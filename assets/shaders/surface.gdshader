shader_type spatial;
// Дерево, камень, земля: объёмный рельеф и PBR-карта, тени облаков, мокрый блеск и лужи под дождём.

#include "world.gdshaderinc"
#include "relief.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
// R — затенение, G — шероховатость, B — высота.
uniform sampler2D orm : repeat_enable, filter_linear_mipmap_anisotropic;
// Глубина рельефа в метрах.
uniform float relief_depth = 0.0;
uniform float bump_scale = 1.0;
uniform float tiles = 1.0;
uniform float roughness = 1.0;
// 1 — луг: крупные пятна цвета, как у травинок.
uniform float meadow = 0.0;
// Сколько воды собирается в лужи.
uniform float puddles = 0.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * tiles;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	float sun_shade = 1.0;
	float near = relief_depth > 0.0 ? smoothstep(4.0 + 9.0 * step(1.5, relief_quality) + 5.0, 5.0, -VERTEX.z) * min(relief_quality, 1.0) : 0.0;
	if (near > 0.01) {
		mat3 frame = mat3(TANGENT, -BINORMAL, NORMAL);
		float depth = relief_depth * tiles * near;
		uv = trace_relief(orm, uv, normalize(VIEW * frame), depth, dx, dy);
		vec3 sun = (VIEW_MATRIX * vec4(sun_direction, 0.0)).xyz;
		sun_shade = mix(1.0, relief_shadow(orm, uv, normalize(sun * frame), depth, dx, dy), near * outside(world));
	}
	vec3 pbr = textureGrad(orm, uv, dx, dy).rgb;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float flatness = smoothstep(0.75, 0.97, dot(NORMAL, up));
	vec3 grain = textureGrad(tone, uv, dx, dy).rgb;
	vec3 color = albedo.rgb * COLOR.rgb * grain;
	// Крупные пятна не дают плиткам повторяться; светлые потёртости глаже, щели матовые.
	float broad = texture(world_noise, UV * 0.13 + 0.17).g;
	color *= mix(0.86, 1.14, smoothstep(0.25, 0.75, broad));
	float polish = clamp((grain.r - 0.6) * 1.6 + (COLOR.r - 0.667) * 0.8 + (broad - 0.5) * 0.5, -0.5, 0.5);
	color *= mix(vec3(1.0), meadow_tint(world.xz), meadow);
	color *= sun_through_clouds(world) * mix(0.62, 1.0, sun_shade);

	float wet = wetness * outside(world);
	float pool = 0.0;
	float gloss = mix(clamp(roughness * mix(0.7, 1.15, pbr.g) - polish * 0.25 * (1.0 - meadow), 0.2, 1.0), 0.34, wet * 0.85);
	NORMAL_MAP = textureGrad(bump, uv, dx, dy).rgb;
	AO = mix(1.0, pbr.r, 1.0 - 0.5 * meadow);
	AO_LIGHT_AFFECT = 0.35;
	float depth = bump_scale;
	if (wet > 0.01) {
		color *= mix(1.0, 0.6, wet);
		float hollow = texture(world_noise, world.xz * 0.11).r * 0.7 + texture(world_noise, world.xz * 0.37).g * 0.3;
		pool = smoothstep(0.52, 0.6, hollow) * flatness * puddles * wet;
		gloss = mix(gloss, 0.06, pool);
		depth *= 1.0 - pool;
		color *= 1.0 - 0.55 * pool;
		vec3 normal = normalize(NORMAL);
		if (pool > 0.01) {
			vec2 slope = rain_ripples(world.xz, TIME) * 0.16;
			normal = normalize(normal + (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xyz * pool);
			NORMAL = normal;
		}
		float fresnel = 0.03 + 0.97 * pow(1.0 - clamp(dot(normal, VIEW), 0.0, 1.0), 5.0);
		vec3 bounce = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, normal), 0.0)).xyz;
		EMISSION = sky_reflection(bounce) * fresnel * mix(0.12 * wet * flatness, 0.9, pool);
	}
	NORMAL_MAP_DEPTH = depth;
	ALBEDO = color;
	ROUGHNESS = gloss;
	SPECULAR = mix(0.3, 0.5, wet);
}
