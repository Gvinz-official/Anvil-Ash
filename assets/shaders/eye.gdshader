shader_type spatial;
// Глаз: влажный блеск поверх матового белка.

uniform vec4 albedo : source_color = vec4(1.0);

void fragment() {
	ALBEDO = albedo.rgb * COLOR.rgb;
	ROUGHNESS = 0.16;
	SPECULAR = 0.4;
}
