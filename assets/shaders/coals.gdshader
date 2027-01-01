shader_type spatial;
// Угли в горне: тёмная корка и зола сверху, жар снизу и в щелях, по нему пробегают волны от мехов.
// UV.x — номер куска, -UV.y — высота точки на нём (знак меняет запись в GLB; tools/models_forge.py, forge_coals).

#include "world.gdshaderinc"

uniform vec4 heat_color : source_color = vec4(1.0, 0.3, 0.05, 1.0);
uniform float energy = 0.7;
// 0 — угли тлеют, 1 — мехи раздули жар.
uniform float heat = 0.0;

varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	vec2 p = place.xz;
	float id = UV.x;
	float top = -UV.y;
	float grain = texture(world_noise, p * 3.1 + place.y * 2.3 + id * 7.0).b;
	float fine = texture(world_noise, p * 8.0 + place.y * 5.0 + id * 3.0).b;
	// Жар гуляет по груде, каждый кусок тлеет ещё и по-своему.
	float breath = texture(world_noise, p * 0.55 + vec2(TIME * 0.05, TIME * 0.031)).r;
	float pulse = 0.5 + 0.5 * sin(TIME * (0.5 + id) + id * 40.0);
	float alive = 0.02 + 0.85 * pow(fract(id * 7.31), 1.5) + 0.08 * pulse + (breath - 0.5) * 0.8 + heat * 0.38;
	// К краям очага угли остыли.
	float middle = smoothstep(0.58, 0.3, abs(p.x)) * smoothstep(0.39, 0.16, abs(p.y));
	alive *= mix(0.3, 1.0, middle);
	// Корка ползёт сверху вниз: чем живее кусок, тем её меньше.
	float crust = smoothstep(-0.14, 0.2, top + (grain - 0.5) * 0.45 - alive * 0.72);
	float crack = smoothstep(0.5, 0.4, fine) * 0.35 * alive * crust;
	float hot = clamp((1.0 - crust) * (0.42 + 0.6 * alive) + crack, 0.0, 1.3);
	float ash = smoothstep(0.55, 0.95, top) * smoothstep(0.42, 0.6, grain) * smoothstep(0.35, 0.8, fract(id * 3.7));
	ALBEDO = mix(vec3(0.03, 0.026, 0.025) * (0.6 + grain), vec3(0.2, 0.185, 0.175), ash * 0.6);
	ROUGHNESS = mix(0.62, 1.0, ash);
	SPECULAR = 0.35;
	// Остывающее темнее и краснее, самое горячее желтеет.
	vec3 glow = heat_color.rgb * mix(vec3(0.55, 0.2, 0.15), vec3(1.15, 1.08, 1.1), smoothstep(0.1, 1.05, hot));
	EMISSION = glow * energy * hot * 4.2;
}
