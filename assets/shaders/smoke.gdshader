shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Клуб дыма или пара: тает рваными краями, сверху его красит небо, снизу — огонь.

#include "particle.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec4 tint : source_color = vec4(0.2, 0.19, 0.2, 0.5);
// Отсвет огня у основания.
uniform float ember = 0.0;
uniform float softness = 0.5;

void vertex() {
	MODELVIEW_MATRIX = face_camera(VIEW_MATRIX, MODEL_MATRIX, INV_VIEW_MATRIX);
	age = INSTANCE_CUSTOM.y;
	seed = instance_seed(INSTANCE_ID);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float turn = seed * TAU + TIME * (seed - 0.5) * 0.35;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	float puff = texture(world_noise, q * 0.14 + seed * 7.0).r * 0.65
			+ texture(world_noise, q * 0.33 + seed * 3.0 + TIME * 0.02).b * 0.35;
	float body = 1.0 - length(p);
	float density = smoothstep(0.06, 0.78, body + (puff - 0.5) * 1.25 - age * 0.22);
	density *= smoothstep(0.0, 0.22, age) * (1.0 - smoothstep(0.55, 1.0, age));

	vec3 air = mix(sky_horizon.rgb, sky_top.rgb, 0.4) + sun_tint.rgb * 0.45;
	float light = 0.55 + 0.45 * smoothstep(0.6, -0.7, p.y + (puff - 0.5));
	vec3 color = tint.rgb * air * light * 1.5;
	color += vec3(1.0, 0.3, 0.06) * ember * pow(max(1.0 - age * 1.8, 0.0), 2.0) * (0.4 + puff);
	ALBEDO = color;

	float raw = texture(depth_texture, SCREEN_UV).r;
	// В режиме Compatibility глубина лежит в -1..1.
	raw = OUTPUT_IS_SRGB ? raw * 2.0 - 1.0 : raw;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float gap = VERTEX.z - hit.z / hit.w;
	ALPHA = density * tint.a * COLOR.a * clamp(gap / softness, 0.0, 1.0);
}
