shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Дрожащий воздух над огнём.

#include "world.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float strength = 0.5;

void vertex() {
	// Поворачивается к камере только вокруг вертикали.
	vec3 toward = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	toward = normalize(vec3(toward.x, 0.0, toward.z) + 0.0001);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), toward);
	vec3 at = MODEL_MATRIX[3].xyz + right * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 shake = texture(world_noise, vec2(UV.x * 0.3, UV.y * 0.22 + TIME * 0.17)).rg
			+ texture(world_noise, vec2(UV.x * 0.55 + 0.4, UV.y * 0.4 + TIME * 0.29)).gr - 1.0;
	float mask = smoothstep(0.5, 0.15, abs(UV.x - 0.5)) * smoothstep(0.0, 0.45, UV.y) * smoothstep(1.0, 0.8, UV.y);
	ALBEDO = textureLod(screen, SCREEN_UV + shake * mask * strength * 0.014, 0.0).rgb;
	ALPHA = mask;
}
