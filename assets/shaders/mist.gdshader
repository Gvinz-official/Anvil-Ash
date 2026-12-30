shader_type fog;
// Стелющийся туман: клочья плывут по ветру и редеют с высотой. В нём видны лучи солнца и фонарей.

#include "world.gdshaderinc"

// Сколько тумана сейчас: своё у каждого AtmospherePreset.
global uniform float mist;

uniform float density = 0.12;
uniform float falloff = 0.9;
// 1 — пыль и дым в помещении: есть всегда и заполняет объём ровнее.
uniform float indoors = 0.0;

void fog() {
	vec2 drift = TIME * vec2(0.008, 0.003) * (1.0 + wind_strength) * (1.0 - 0.7 * indoors);
	vec2 place = WORLD_POSITION.xz * mix(0.035, 0.12, indoors) - drift;
	float clots = textureLod(world_noise, place, 0.0).r * 0.6
			+ textureLod(world_noise, place * 2.7 + WORLD_POSITION.y * 0.07, 0.0).g * 0.4;
	vec3 edge = smoothstep(vec3(0.0), vec3(0.12), UVW) * smoothstep(vec3(1.0), vec3(0.88), UVW);
	float open_air = outside(WORLD_POSITION);
	float low = mix(exp(-max(WORLD_POSITION.y, 0.0) * falloff) * edge.x * edge.z * edge.y, 1.0, indoors);
	float amount = mix(mist * open_air, 1.0 - open_air, indoors);
	DENSITY = density * amount * low * mix(smoothstep(0.3, 0.72, clots), 0.6 + 0.8 * clots, indoors);
	ALBEDO = mix(vec3(0.85, 0.9, 1.0), vec3(1.0, 0.93, 0.84), indoors);
}
