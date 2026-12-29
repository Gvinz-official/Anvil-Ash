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
	float crust = smoothstep(0.62, 0.8, noise(local_position.xz * 75.0 + local_position.y * 40.0));
	float heat = mix(0.22, 1.0, slope * slope) * (1.0 - 0.35 * crust);
	ALBEDO = albedo;
	METALLIC = 0.3;
	ROUGHNESS = 0.65;
	EMISSION = emission * emission_energy * heat;
}
