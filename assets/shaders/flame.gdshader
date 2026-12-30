shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Язык пламени: шум ползёт вверх и рвёт края, жаркая сердцевина светится сильнее.

#include "particle.gdshaderinc"

uniform float brightness = 1.15;

void vertex() {
	MODELVIEW_MATRIX = face_camera(VIEW_MATRIX, MODEL_MATRIX, INV_VIEW_MATRIX);
	age = INSTANCE_CUSTOM.y;
	seed = instance_seed(INSTANCE_ID);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float drift = TIME * 0.55 + seed * 9.0;
	float wave = texture(world_noise, vec2(p.x * 0.12 + seed, p.y * 0.18 - drift * 0.4)).r - 0.5;
	p.x += wave * p.y * 1.5;
	float tear = texture(world_noise, vec2(p.x * 0.3 + seed * 5.0, p.y * 0.26 - drift)).r;
	// Капля: широкая внизу, острая сверху.
	float width = 0.86 * sqrt(max(p.y + 0.02, 0.0) * 2.2) * pow(max(1.0 - p.y, 0.0), 0.8) + 0.001;
	float body = 1.0 - abs(p.x) / width;
	float heat = body * 0.95 + (tear - 0.5) * 1.5 - p.y * 0.25 - smoothstep(0.45, 1.0, age) * 0.9;
	vec3 color = mix(vec3(0.85, 0.09, 0.01), vec3(1.0, 0.42, 0.05), smoothstep(0.05, 0.4, heat));
	color = mix(color, vec3(1.0, 0.86, 0.45), smoothstep(0.4, 0.95, heat));
	ALBEDO = color * brightness * mix(0.7, 1.25, smoothstep(0.2, 0.9, heat));
	// Край тает постепенно; частица разгорается и гаснет без скачка.
	ALPHA = smoothstep(0.0, 0.7, heat) * 0.8 * smoothstep(0.0, 0.32, p.y) * smoothstep(0.0, 0.18, age + 0.02) * smoothstep(1.0, 0.7, age);
}
