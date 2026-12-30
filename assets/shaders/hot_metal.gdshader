shader_type spatial;
// Раскалённый металл: свечение слабее на склонах и под окалиной, поэтому
// форма читается и при ярком жаре, когда обычный свет уже не виден.

uniform vec3 albedo : source_color = vec3(0.4);
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;

varying vec3 local_position;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(
		mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	local_position = VERTEX;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 normal = normalize(world_normal);
	float slope = max(dot(normal, normalize(vec3(-0.45, 0.8, 0.4))), 0.0);
	float crust = smoothstep(0.52, 0.86, noise(local_position.xz * 75.0 + local_position.y * 40.0));
	float heat = mix(0.16, 1.0, slope * slope) * (1.0 - 0.35 * crust);
	// Холодный металл: следы шлифовки вдоль, пятна окалины, светлая заточенная кромка.
	float brush = noise(local_position.xz * vec2(18.0, 420.0));
	float patina = noise(local_position.xz * 42.0 + 7.0) * 0.6 + noise(local_position.xz * 130.0) * 0.4;
	float keen = COLOR.r;
	ALBEDO = albedo * mix(0.72 + 0.4 * patina, 1.0 + 0.25 * brush, 0.35 + 0.65 * keen) * (1.0 + 0.55 * keen);
	METALLIC = 0.75;
	ALBEDO *= 1.35;
	ROUGHNESS = mix(0.5 + 0.25 * patina, 0.28 + 0.15 * brush, keen);
	EMISSION = emission * emission_energy * heat * 1.6;
}
