#include "world.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.07, 0.17, 0.2, 1.0);
// Волнение: 0 — почти гладь, 1 — кипит от раскалённого металла.
uniform float agitation = 0.0;
uniform float gloss = 0.05;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 water_normal(vec3 flat_normal, mat4 view, float time) {
	vec2 a = texture(world_noise, world.xz * 0.45 + time * vec2(0.021, 0.013)).rg - 0.5;
	vec2 b = texture(world_noise, world.zx * 0.9 - time * vec2(0.034, 0.02)).gr - 0.5;
	vec2 slope = (a + b) * mix(0.16, 0.9, agitation);
	slope += (texture(world_noise, world.xz * 2.6 + time * vec2(0.4, -0.3)).rg - 0.5) * agitation;
	float rain = wetness * outside(world);
	if (rain > 0.01) {
		slope += rain_ripples(world.xz * 1.6, time) * 0.3 * rain;
	}
	return normalize(flat_normal + (view * vec4(slope.x, 0.0, slope.y, 0.0)).xyz);
}

vec3 water_reflection(vec3 normal, vec3 view, mat4 inv_view) {
	vec3 bounce = (inv_view * vec4(reflect(-view, normal), 0.0)).xyz;
	// Под крышей вместо неба отражаются тёплые стены.
	vec3 room = mix(vec3(0.05, 0.03, 0.02), vec3(0.2, 0.12, 0.07), clamp(bounce.y, 0.0, 1.0));
	return mix(room, sky_reflection(bounce), outside(world));
}
