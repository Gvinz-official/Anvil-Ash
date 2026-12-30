shader_type spatial;
// Угли в горне: тёмная корка, жар в щелях, по нему пробегают волны от мехов.

#include "world.gdshaderinc"

uniform vec4 heat_color : source_color = vec4(1.0, 0.3, 0.05, 1.0);
uniform float energy = 0.7;

varying vec3 place;

void vertex() {
	place = VERTEX;
	// Верх короба — груда кусков угля.
	float lump = textureLod(world_noise, VERTEX.xz * 0.95, 0.0).b;
	VERTEX.y += (lump - 0.4) * 0.09 * step(0.0, VERTEX.y);
}

void fragment() {
	vec2 p = place.xz;
	float lump = texture(world_noise, p * 0.95).b;
	float small = texture(world_noise, p * 2.6 + 0.3).b;
	float breath = texture(world_noise, p * 0.35 + vec2(TIME * 0.05, TIME * 0.031)).r;
	float crack = smoothstep(0.66, 0.42, lump) + 0.35 * smoothstep(0.55, 0.35, small);
	float hot = clamp(crack * 0.75 + (breath - 0.35) * 0.9, 0.06, 1.35);
	// К краям очага жар слабеет.
	hot *= smoothstep(0.56, 0.36, abs(p.x)) * smoothstep(0.36, 0.2, abs(p.y)) * 0.75 + 0.25;
	ALBEDO = vec3(0.045, 0.035, 0.03) * (0.6 + lump);
	NORMAL = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	ROUGHNESS = 1.0;
	EMISSION = heat_color.rgb * energy * hot * 5.0 * mix(1.0, 1.9, smoothstep(0.8, 1.3, hot));
}
