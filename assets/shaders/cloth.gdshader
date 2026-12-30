shader_type spatial;
// Ткань: нити вблизи, ворс на краях силуэта, свет насквозь и ветер.
// Прозрачность вершины говорит, насколько ткань свободна: 1 — закреплена, 0 — вьётся.

#include "world.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float bump_scale = 1.0;
uniform float tiles = 9.0;
uniform float roughness = 0.95;

varying vec3 world;
varying float loose;

void vertex() {
	loose = 1.0 - COLOR.a;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (loose > 0.004) {
		float open = outside(world);
		float force = loose * loose * (0.25 + 0.75 * open) * (0.35 + wind_strength);
		float push = gust(world.xz * 3.0, TIME) + 0.4;
		float wave = sin(TIME * 3.1 + world.x * 3.7 + world.y * 2.6 + world.z * 3.1) + 0.45 * sin(TIME * 5.3 - world.y * 7.0 + world.x * 5.0);
		vec3 side = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		side *= sign(side.x * 0.8 + side.z * 0.6 + 0.0001);
		vec3 shift = side * force * (0.045 * wave + 0.09 * push);
		shift.y += force * 0.02 * push;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(shift, 0.0)).xyz;
		world += shift;
	}
}

void fragment() {
	vec2 uv = UV * tiles;
	// Издалека нити сливаются, чтобы не рябило.
	float near = smoothstep(7.0, 1.2, length(VERTEX));
	vec3 thread = mix(vec3(0.6), texture(tone, uv).rgb, 0.45 + 0.55 * near);
	float worn = texture(world_noise, UV * 0.55).r;
	float stain = texture(world_noise, UV * 0.3 + 0.31).g;
	vec3 color = albedo.rgb * COLOR.rgb * thread;
	// Выгоревшие и засаленные места.
	color = mix(color, vec3(dot(color, vec3(0.33))) * 1.15, smoothstep(0.4, 0.9, worn) * 0.1);
	color *= mix(1.04, 0.84, smoothstep(0.35, 0.85, stain));
	color *= sun_through_clouds(world);
	float wet = wetness * outside(world);
	color *= mix(1.0, 0.62, wet);
	ALBEDO = color;
	NORMAL_MAP = texture(bump, uv).rgb;
	NORMAL_MAP_DEPTH = bump_scale * near;
	ROUGHNESS = mix(roughness, 0.6, wet);
	SPECULAR = 0.25;
	// Ворс ловит свет по краю.
	RIM = 0.38 * (1.0 - wet);
	RIM_TINT = 0.75;
	BACKLIGHT = color * (0.12 + 0.5 * smoothstep(0.02, 0.3, loose));
}
